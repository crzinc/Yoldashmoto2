import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;
import 'package:url_launcher/url_launcher.dart' show closeInAppWebView;
import '../core/backend.dart';
import '../core/config.dart';
import '../core/router.dart' show rootNavKey;
import '../core/store.dart';
import '../core/telemetry.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'auth.dart' show applyProfile;

/// The browser returns here after Google (Info.plist, AndroidManifest.xml and
/// Supabase → Auth → Redirect URLs carry the same address).
const socialRedirect = 'app.yoldashmoto://login-callback';

/// Which buttons to offer. App Store rule 4.8: an iPhone app with Google
/// sign-in must offer Apple's too, so on iOS it is both or Apple alone.
({bool google, bool apple}) socialButtons(Map<String, dynamic>? external, TargetPlatform platform) {
  final google = external?['google'] == true;
  final apple = external?['apple'] == true;
  return switch (platform) {
    TargetPlatform.iOS => (google: google && apple, apple: apple),
    TargetPlatform.android => (google: google, apple: false),
    _ => (google: false, apple: false),
  };
}

/// Providers switched on in Supabase Auth; none while offline or in the demo.
final socialProvidersProvider = FutureProvider<({bool google, bool apple})>((ref) async {
  const none = (google: false, apple: false);
  if (!hasSupabase || kIsWeb || AppConfig.supabaseUrl.isEmpty) return none;
  try {
    final r = await http.get(Uri.parse('${AppConfig.supabaseUrl}/auth/v1/settings'),
        headers: {'apikey': AppConfig.supabaseAnonKey}).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw StateError('settings ${r.statusCode}');
    return socialButtons((jsonDecode(r.body) as Map)['external'] as Map<String, dynamic>?, defaultTargetPlatform);
  } catch (_) {
    // Asked again the next time a sign-in screen opens.
    ref.invalidateSelf();
    return none;
  }
});

/// Google / Apple accounts have a real e-mail and no YoldashMoto password.
bool isSocialEmail(String? email) =>
    email != null && email.isNotEmpty && !RegExp(r'@(users|phone)\.yoldashmoto\.app$', caseSensitive: false).hasMatch(email);

bool get isSocialAccount => hasSupabase && isSocialEmail(sb.auth.currentUser?.email);

/// How this session was opened, from the access token: a username account
/// with a linked Google signs in without a password but keeps its own e-mail.
bool isSocialSession(String? jwt) {
  try {
    final part = jwt!.split('.')[1];
    final amr = (jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(part)))) as Map)['amr'] as List;
    return amr.isNotEmpty && amr.every((m) => (m is Map ? m['method'] : m) != 'password');
  } catch (_) {
    return false;
  }
}

/// E-mail of the linked Google account ('' when Google gives none), null = not linked.
final linkedGoogleProvider = FutureProvider.autoDispose<String?>((ref) async {
  if (!hasSupabase || myUid == null) return null;
  for (final i in await sb.auth.getUserIdentities()) {
    if (i.provider == 'google') return (i.identityData?['email'] as String?) ?? '';
  }
  return null;
});

bool _linking = false;

/// Joins Google to the account that is signed in now.
Future<void> _linkGoogle() async {
  _linking = true;
  final ok = await sb.auth.linkIdentity(
    OAuthProvider.google,
    redirectTo: socialRedirect,
    authScreenLaunchMode: LaunchMode.inAppBrowserView,
    queryParams: {'prompt': 'select_account'},
  );
  if (!ok) throw StateError('browser');
}

Future<void> _closeSheet() async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return;
  try {
    await closeInAppWebView();
  } catch (_) {}
}

final socialBusyProvider = StateProvider<bool>((_) => false);

/// Apple tells the name only once, at the first sign-in.
String? _appleName;

Future<void> _google() async {
  final ok = await sb.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: socialRedirect,
    // A sheet inside the app: App Review refuses a jump to Safari.
    authScreenLaunchMode: LaunchMode.inAppBrowserView,
    queryParams: {'prompt': 'select_account'},
  );
  if (!ok) throw StateError('browser');
}

Future<void> _apple() async {
  final nonce = sb.auth.generateRawNonce();
  final c = await SignInWithApple.getAppleIDCredential(
    scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
    nonce: sha256.convert(utf8.encode(nonce)).toString(),
  );
  final token = c.identityToken;
  if (token == null) throw StateError('no identity token');
  final n = [c.givenName, c.familyName].whereType<String>().join(' ').trim();
  _appleName = n.isEmpty ? null : n;
  await sb.auth.signInWithIdToken(provider: OAuthProvider.apple, idToken: token, nonce: nonce);
}

/// Before an account made with Apple is deleted, Apple confirms once more and
/// gives the code the server needs to withdraw the app's access.
/// `cancelled`: the sheet was closed; any other problem never blocks deletion.
Future<({String? code, bool cancelled})> appleDeletionCode() async {
  const none = (code: null, cancelled: false);
  if (!hasSupabase || kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return none;
  try {
    final ids = await sb.auth.getUserIdentities();
    if (!ids.any((i) => i.provider == 'apple')) return none;
    final c = await SignInWithApple.getAppleIDCredential(scopes: const []);
    return (code: c.authorizationCode, cancelled: false);
  } on SignInWithAppleAuthorizationException catch (e) {
    return (code: null, cancelled: e.code == AuthorizationErrorCode.canceled);
  } catch (e, st) {
    reportError(e, st, 'appleDeletionCode');
    return none;
  }
}

/// Called on every `signedIn` event. Google comes back through a link, maybe
/// after Android restarted the app, so it cannot be awaited by the button.
Future<void> finishSocialSignIn(WidgetRef ref) async {
  if (_linking && ref.read(sessionProvider).loggedIn) {
    _linking = false;
    await _closeSheet();
    ref.invalidate(linkedGoogleProvider);
    _toast(ref.read(l10nProvider).t('googleLinked'));
    return;
  }
  if (!(isSocialAccount || isSocialSession(sb.auth.currentSession?.accessToken)) ||
      ref.read(sessionProvider).loggedIn ||
      ref.read(socialBusyProvider)) {
    return;
  }
  ref.read(socialBusyProvider.notifier).state = true;
  final l = ref.read(l10nProvider);
  try {
    await _closeSheet();
    final user = sb.auth.currentUser!;
    final name = _appleName;
    _appleName = null;
    final row = await Backend.ensureProfileRow(userId: user.id, name: name ?? '');
    if (row == null || row['blocked'] == true) {
      await Backend.signOut();
      _toast(l.t(row == null ? 'errGeneric' : 'errBlocked'));
      return;
    }
    if (name != null && name.length >= 2 && await Backend.updateProfile({'name': name})) row['name'] = name;
    // New here: the nickname and the motorcycle are asked first (/setup).
    final isNew = row['needs_setup'] == true;
    await applyProfile(ref, row: row);
    if (!isNew) _toast(l.f('welcomeName', {'name': ref.read(profileNameProvider)}));
    final ctx = rootNavKey.currentContext;
    if (ctx != null && ctx.mounted) ctx.go(isNew ? '/setup' : '/map');
  } catch (e, st) {
    reportError(e, st, 'finishSocialSignIn');
    _toast(l.t('errGeneric'));
  } finally {
    ref.read(socialBusyProvider.notifier).state = false;
  }
}

/// The sign-in page came back with an error (or was cancelled there).
void socialSignInFailed(WidgetRef ref, Object e) {
  if (e is! AuthException) return;
  final l = ref.read(l10nProvider);
  if (_linking) {
    _linking = false;
    unawaited(_closeSheet());
    _toast(l.t(linkErrorKey(e)));
    return;
  }
  if (!ref.read(sessionProvider).loggedIn) _toast(l.t('socialFailed'));
}

/// This Google account already opens another YoldashMoto account, or other.
String linkErrorKey(Object e) {
  final s = e.toString().toLowerCase();
  return s.contains('identity_already_exists') || s.contains('already linked') ? 'googleTaken' : 'googleLinkFailed';
}

/// Profile → "Link Google": sign in with one tap next time. Shows the linked
/// address afterwards; hidden while Google sign-in is off.
class GoogleLinkRow extends ConsumerWidget {
  const GoogleLinkRow({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(socialProvidersProvider).valueOrNull?.google != true) return const SizedBox.shrink();
    final linked = ref.watch(linkedGoogleProvider);
    if (!linked.hasValue) return const SizedBox.shrink();
    final l = ref.watch(l10nProvider);
    final mail = linked.value;
    return YmRow(
      leading: SizedBox(width: 40, height: 40, child: Center(child: SvgPicture.string(_googleLogo, width: 22, height: 22))),
      title: l.t(mail == null ? 'googleLink' : 'googleLinkedRow'),
      subtitle: mail == null ? l.t('googleLinkSub') : (mail.isEmpty ? null : mail),
      trailing: mail == null ? null : Icon(Icons.check_circle_rounded, color: context.ym.ok),
      onTap: mail != null
          ? null
          : () async {
              try {
                await _linkGoogle();
              } catch (e, st) {
                _linking = false;
                reportError(e, st, 'linkGoogle');
                if (context.mounted) ymToast(context, l.t(linkErrorKey(e)));
              }
            },
    );
  }
}

void _toast(String msg) {
  final ctx = rootNavKey.currentContext;
  if (ctx != null && ctx.mounted) ymToast(ctx, msg);
}

/// "Continue with Google / Apple"; takes no space until one is available.
class SocialButtons extends ConsumerWidget {
  const SocialButtons({super.key});

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() f) async {
    try {
      await f();
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code != AuthorizationErrorCode.canceled && context.mounted) ymToast(context, ref.read(l10nProvider).t('socialFailed'));
    } catch (e, st) {
      reportError(e, st, 'socialSignIn');
      if (context.mounted) ymToast(context, ref.read(l10nProvider).t('socialFailed'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(socialProvidersProvider).valueOrNull;
    if (on == null || (!on.google && !on.apple)) return const SizedBox.shrink();
    final l = ref.watch(l10nProvider);
    final busy = ref.watch(socialBusyProvider);
    final muted = context.muted;
    final light = Theme.of(context).brightness == Brightness.dark;
    final line = Expanded(child: Divider(height: 1, color: context.ym.line));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          line,
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(l.t('orWord'), style: TextStyle(fontSize: 13, color: muted))),
          line,
        ]),
      ),
      if (on.apple) ...[
        _Btn(
          label: l.t('appleBtn'),
          bg: light ? Colors.white : Colors.black,
          fg: light ? Colors.black : Colors.white,
          logo: Icon(Icons.apple, size: 24, color: light ? Colors.black : Colors.white),
          onTap: busy ? null : () => _run(context, ref, _apple),
        ),
        if (on.google) const SizedBox(height: 10),
      ],
      if (on.google)
        _Btn(
          label: l.t('googleBtn'),
          bg: Colors.white,
          fg: const Color(0xFF1F1F1F),
          border: const Color(0xFF747775),
          logo: SvgPicture.string(_googleLogo, width: 20, height: 20),
          onTap: busy ? null : () => _run(context, ref, _google),
        ),
      const SizedBox(height: 8),
      GestureDetector(
        onTap: () => context.push('/terms'),
        child: Text(l.t('socialTerms'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.35, color: muted)),
      ),
    ]);
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final Color bg, fg;
  final Color? border;
  final Widget logo;
  final VoidCallback? onTap;
  const _Btn({required this.label, required this.bg, required this.fg, required this.logo, this.border, this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: border == null ? BorderSide.none : BorderSide(color: border!)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  logo,
                  const SizedBox(width: 10),
                  Flexible(child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: fg))),
                ]),
              ),
            ),
          ),
        ),
      );
}

const _googleLogo = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
    '<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>'
    '<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>'
    '<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>'
    '<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>'
    '</svg>';
