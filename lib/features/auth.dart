import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../core/backend.dart';
import '../core/engine.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/pickers.dart';
import '../core/prefs.dart';
import '../core/repo.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'garage_history_profile.dart' show roleEmoji;
import 'electro_garage.dart' show egImg, egLogoLight;
import 'social_login.dart';

/// AZ · RU · EN switcher.
class LangSwitch extends ConsumerWidget {
  final Color? color;
  final Color? activeColor;
  const LangSwitch({super.key, this.color, this.activeColor});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(settingsProvider).lang;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final lg in L10n.langs)
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => ref.read(settingsProvider.notifier).setLang(lg),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Text(lg.toUpperCase(),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: lang == lg ? FontWeight.w800 : FontWeight.w500,
                    color: lang == lg
                        ? (activeColor ?? context.ym.ink)
                        : (color ?? context.muted))),
          ),
        ),
    ]);
  }
}

/// Riding photos from electrogarage.az behind the welcome screen
/// (file, horizontal focus so the bike stays in a phone-width crop).
const welcomeSlides = <(String, double)>[
  ('tcmax-perf.webp', .1),
  ('tssh-banner.webp', 0),
  ('tsx-ride.webp', -.1),
  ('tcw-banner.webp', 0),
  ('tc-banner.webp', 0),
  ('tsx-banner.webp', 0),
];

/// Cross-fading slideshow with a slow zoom; a new photo every 5 s
/// (a still photo when the system asks to reduce motion).
class _WelcomeSlides extends StatefulWidget {
  const _WelcomeSlides();
  @override
  State<_WelcomeSlides> createState() => _WelcomeSlidesState();
}

class _WelcomeSlidesState extends State<_WelcomeSlides> {
  static const _every = Duration(seconds: 5);
  int i = 0;
  Timer? timer;
  bool cached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Reduce motion" on: keep the first photo still.
    if (MediaQuery.of(context).disableAnimations) {
      timer?.cancel();
      timer = null;
    } else {
      timer ??= Timer.periodic(_every, (_) => setState(() => i = (i + 1) % welcomeSlides.length));
    }
    if (cached) return;
    cached = true;
    for (final (f, _) in welcomeSlides.skip(1)) {
      precacheImage(AssetImage(egImg(f)), context);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    final (file, x) = welcomeSlides[i];
    final photo = Image.asset(egImg(file), fit: BoxFit.cover, alignment: Alignment(x, 0), gaplessPlayback: true);
    return Stack(fit: StackFit.expand, children: [
      ClipRect(
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: still ? 0 : 1200),
          layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, if (cur != null) cur]),
          child: still
              ? KeyedSubtree(key: ValueKey(i), child: photo)
              : TweenAnimationBuilder<double>(
                  key: ValueKey(i),
                  tween: Tween(begin: 1, end: 1.08),
                  duration: _every + const Duration(milliseconds: 1200),
                  builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                  child: photo,
                ),
        ),
      ),
      // Fade into the page background.
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .3, .8, 1],
            colors: [Color(0x80000000), Color(0x00000000), Color(0xC015181C), YmColors.welcomeBg],
          ),
        ),
      ),
      // Which photo is showing.
      Positioned(
        right: 20,
        bottom: 14,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var k = 0; k < welcomeSlides.length; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.only(left: 5),
              width: k == i ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: k == i ? context.ym.accent : Colors.white38,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ]),
      ),
    ]);
  }
}

/// Demo welcome: dark hero, bike art, huge YOLDAŞ / MOTO.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: YmColors.welcomeBg,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // ── Photo with brand bar; fades into the background ──
        Expanded(
          child: Stack(fit: StackFit.expand, children: [
            const _WelcomeSlides(),
            Positioned(
              left: 20,
              right: 12,
              top: top + 14,
              child: Row(children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      const TextSpan(children: [
                        TextSpan(text: 'YOLDAŞ '),
                        TextSpan(text: 'MOTO', style: TextStyle(color: YmColors.amberBright)),
                      ]),
                      style: ymDisplay(context, 22, color: YmColors.welcomeText).copyWith(letterSpacing: 2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const LangSwitch(color: Color(0xFFC9CED6), activeColor: YmColors.welcomeText),
              ]),
            ),
          ]),
        ),
        // ── Text, features, actions ──
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Two lines, each shrunk to fit (Montserrat is wide).
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${l.t('welcomeBig1')}\n'),
                    TextSpan(text: l.t('welcomeBig2'), style: const TextStyle(color: YmColors.amberBright)),
                  ]),
                  softWrap: false,
                  style: ymDisplay(context, 38, color: YmColors.welcomeText, w: FontWeight.w900).copyWith(height: 1.02),
                ),
              ),
              const SizedBox(height: 12),
              Text(l.t('welcomeSub'), style: const TextStyle(fontSize: 16, height: 1.4, color: YmColors.welcomeMuted)),
              const SizedBox(height: 16),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, f) in [(Icons.sos_rounded, l.t('featSos')), (Icons.build_rounded, l.t('featHelp')), (Icons.bolt_rounded, 'Electro Garage')].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B1F25),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF2A3038)),
                      ),
                      child: Column(children: [
                        Icon(f.$1, size: 22, color: YmColors.amberBright),
                        const SizedBox(height: 3),
                        Text(f.$2,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFFD7DBE0))),
                      ]),
                    ),
                  ),
                ],
              ]),
              ),
              const SizedBox(height: 18),
              YmBtn(l.t('register'), kind: YmBtnKind.accent, block: true, onTap: () => context.push('/signup')),
              const SizedBox(height: 12),
              YmBtn(l.t('login'), kind: YmBtnKind.light, block: true, onTap: () => context.push('/login')),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SvgPicture.asset(egLogoLight, height: 18, semanticsLabel: 'Electro Garage'),
                const SizedBox(width: 8),
                Flexible(child: Text(l.t('egProject'), style: const TextStyle(fontSize: 13, color: YmColors.welcomeMuted))),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Shared post-auth bootstrap: profile → providers + prefs + session.
Future<void> applyProfile(WidgetRef ref,
    {required Map<String, dynamic>? row,
    String? phone,
    String? name,
    UserRole fallbackRole = UserRole.rider,
    String? riding}) async {
  final n = (row?['name'] as String?)?.trim();
  final finalName = (n != null && n.isNotEmpty) ? n : (name ?? '');
  final ph = (row?['phone'] as String?) ?? phone ?? '';
  ref.read(profileNameProvider.notifier).state = finalName;
  ref.read(profilePhoneProvider.notifier).state = ph;
  ref.read(profileUsernameProvider.notifier).state =
      (row?['username'] as String?) ?? '';
  ref.read(profilePhotoProvider.notifier).state = row?['photo_url'] as String?;
  ref.read(profileBioProvider.notifier).state = (row?['bio'] as String?) ?? '';
  ref.read(profileGalleryProvider.notifier).state = (row?['photos'] as List?)?.cast<String>() ?? const [];
  final r = (row?['riding_type'] as String?) ?? riding ?? 'personal';
  ref.read(profileRidingProvider.notifier).state = r;
  await Prefs.setStr(Prefs.name, finalName);
  await Prefs.setStr(Prefs.phone, ph);
  await Prefs.setStr(Prefs.username, (row?['username'] as String?) ?? '');
  await Prefs.setStr(Prefs.riding, r);
  // Emergency contacts belong to the account (server copy), not the device.
  if (row != null) {
    final contacts = (row['emergency_contacts'] as List?)?.cast<String>() ?? const <String>[];
    ref.read(emergencyContactsProvider.notifier).state = contacts;
    await Prefs.setList(Prefs.contacts, contacts);
  }
  ref.read(settingsProvider.notifier).applyServer(
        radius: (row?['sos_radius_km'] as num?)?.toDouble(),
        visible: row?['visible_on_map'] as bool?,
        crash: row?['crash_on'] as bool?,
      );
  final role = row == null ? fallbackRole : roleFrom(row['role'] as String?);
  ref
      .read(sessionProvider.notifier)
      .login(role, admin: (row?['is_admin'] as bool?) ?? false, setup: row?['needs_setup'] == true);
}

/// Light page with "← Geri" text button (demo `.auth .in`).
class _AuthPage extends StatelessWidget {
  final VoidCallback onBack;
  final List<Widget> children;
  const _AuthPage({required this.onBack, required this.children});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (ctx, c) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 36),
                child: IntrinsicHeight(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            style: TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                minimumSize: Size.zero,
                                foregroundColor: context.muted),
                            onPressed: onBack,
                            child: Builder(
                                builder: (c) => Consumer(
                                    builder: (_, ref, __) => Text(
                                        ref.watch(l10nProvider).t('back'),
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600)))),
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < children.length; i++) ...[
                          if (i > 0) const SizedBox(height: 16),
                          children[i]
                        ],
                      ]),
                ),
              ),
            ),
          ),
        ),
      );
}

void _back(BuildContext context) =>
    context.canPop() ? context.pop() : context.go('/welcome');

/// One entrance for everyone: accounts with is_admin also get the admin
/// panel (map button + profile row).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginScreen> {
  final login = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    login.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final l = ref.read(l10nProvider);
    if (login.text.trim().isEmpty || password.text.isEmpty) {
      return ymToast(context, l.t('errFillLoginPass'));
    }
    setState(() => busy = true);
    try {
      final row = await Backend.signIn(login.text, password.text);
      if (row?['blocked'] == true) {
        await Backend.signOut();
        if (mounted) ymToast(context, l.t('errBlocked'));
        return;
      }
      await applyProfile(ref,
          row: row, name: hasSupabase ? null : l.t('riderLbl'));
      if (mounted) {
        ymToast(context,
            l.f('welcomeName', {'name': ref.read(profileNameProvider)}));
        context.go('/map');
      }
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return _AuthPage(onBack: () => _back(context), children: [
      YmH1(l.t('login')),
      Text(l.t('loginSub'),
          style: TextStyle(color: context.muted, fontSize: 15)),
      AutofillGroup(
        child: Column(children: [
          YmField(
              label: l.t('username'),
              hint: l.t('usernameHint'),
              ctrl: login,
              keyboard: TextInputType.visiblePassword,
              action: TextInputAction.next,
              autofill: const [AutofillHints.username]),
          const SizedBox(height: 16),
          YmPasswordField(
              label: l.t('password'),
              ctrl: password,
              autofill: const [AutofillHints.password],
              onSubmitted: (_) => _login()),
        ]),
      ),
      YmBtn(l.t('login'),
          kind: YmBtnKind.accent,
          block: true,
          busy: busy,
          onTap: busy ? null : _login),
      const SocialButtons(),
      Center(
        child: TextButton(
          onPressed: () => ymAlert(context,
              title: l.t('forgotPassword'),
              body: l.t('resetBySupport'),
              ok: l.t('ok')),
          child: Text(l.t('forgotPassword'),
              style: TextStyle(color: context.muted, fontSize: 14)),
        ),
      ),
      if (!hasSupabase) YmNote(l.t('demoMode')),
      const Spacer(),
      Center(
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${l.t('noAccountQ')} ',
              style: TextStyle(fontSize: 13, color: context.muted)),
          GestureDetector(
            onTap: () => context.pushReplacement('/signup'),
            child: Text(l.t('registerLink'),
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline)),
          ),
        ]),
      ),
    ]);
  }
}

/// Demo registration: step 1 role cards, step 2 role-specific form.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});
  @override
  ConsumerState<SignupScreen> createState() => _SignupState();
}

class _SignupState extends ConsumerState<SignupScreen> {
  int step = 1;
  UserRole? role;
  final name = TextEditingController();
  final username = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();
  final bike = TextEditingController();
  LatLng? place;
  final garage = TextEditingController();
  final area = TextEditingController();
  final hours = TextEditingController();
  final p1 = TextEditingController();
  final p2 = TextEditingController();
  String riding = 'personal';
  String truck = 'platform';
  final Set<String> services = {};
  String mechKind = 'garage';
  bool agree = false, busy = false;

  @override
  void dispose() {
    for (final c in [
      name,
      username,
      phone,
      password,
      bike,
      garage,
      area,
      hours,
      p1,
      p2
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final l = ref.read(l10nProvider);
    String? err;
    final needPhone = role != UserRole.rider;
    if (name.text.trim().length < 2) {
      err = l.t('errName');
    } else if (!isValidUsername(username.text)) {
      err = l.t('errUsername');
    } else if ((needPhone || phone.text.trim().isNotEmpty) &&
        !isValidPhone(phone.text)) {
      err = l.t(needPhone ? 'errPhoneProvider' : 'errPhone');
    } else if (password.text.length < 8) {
      err = l.t('errWeakPassword');
    } else if (role != UserRole.rider && garage.text.trim().isEmpty) {
      err = l.t('errCompany');
    } else if (role == UserRole.mechanic && services.isEmpty) {
      err = l.t('needOneEngine');
    } else if (role != UserRole.rider && place == null && !(role == UserRole.mechanic && mechKind == 'mobile')) {
      err = l.t('errPickPlace');
    } else if (role == UserRole.tow &&
        p1.text.trim().isEmpty &&
        p2.text.trim().isEmpty) {
      err = l.t('needOnePrice');
    } else if (!agree) {
      err = l.t('errTerms');
    }
    if (err != null) return ymToast(context, err);
    // A rider may skip the phone, but should know helpers then can't call.
    if (!needPhone && phone.text.trim().isEmpty) {
      final skip = await ymConfirm(context,
          title: l.t('noPhoneTitle'),
          body: l.t('noPhoneBody'),
          confirm: l.t('continueNoPhone'),
          cancel: l.t('addNumber'));
      if (!skip || !mounted) return;
    }
    setState(() => busy = true);
    try {
      final ph = phone.text.trim().isEmpty ? null : normalizePhone(phone.text);
      final n = name.text.trim();
      if (!await Backend.usernameAvailable(username.text)) {
        if (mounted) ymToast(context, l.t('errUsernameTaken'));
        return;
      }
      final row = await Backend.signUp(username.text, password.text,
          name: n,
          phone: ph,
          role: role!.name,
          riding: riding,
          lang: ref.read(settingsProvider).lang);
      switch (role!) {
        case UserRole.mechanic:
          await Repo.saveMechanicProfile(
            kind: mechKind,
            displayName: garage.text.trim(),
            services: [...engines.where(services.contains)],
            area: area.text.trim(),
            hours: hours.text.trim(),
            phone: ph,
            addr: mechKind == 'mobile' ? null : place,
          );
        case UserRole.tow:
          await Repo.saveTowProfile(
            name: garage.text.trim(),
            truckType: truck,
            area: area.text.trim(),
            priceLines: [
              if (p1.text.trim().isNotEmpty)
                '${l.t('inCity')}: ${p1.text.trim()}',
              if (p2.text.trim().isNotEmpty)
                '${l.t('outCity')}: ${p2.text.trim()}',
            ],
            hours: '24/7',
            phone: ph,
            at: place,
          );
        default:
          final b = bike.text.trim();
          if (b.isNotEmpty) {
            final parts = b.split(RegExp(r'\s+'));
            await Repo.saveBike(
                Bike(
                    id: nid(),
                    make: parts.first,
                    model: parts.length > 1 ? parts.sublist(1).join(' ') : '',
                    year: DateTime.now().year),
                isNew: true);
          }
      }
      await applyProfile(ref,
          row: row, phone: ph, name: n, fallbackRole: role!, riding: riding);
      if (!hasSupabase) {
        ref.read(profileUsernameProvider.notifier).state =
            normalizeUsername(username.text);
      }
      ref.invalidate(bikesProvider);
      if (mounted) {
        ymToast(context, l.f('regDone', {'name': n}));
        // Mechanics / tow operators fill in their page first; saving it
        // leads to the subscription that makes it public.
        context.go(switch (role) {
          UserRole.mechanic => '/mechanic/edit',
          UserRole.tow => '/tow/edit',
          _ => '/map',
        });
      }
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    if (step == 1) {
      return _AuthPage(onBack: () => _back(context), children: [
        const YmProgress(total: 2, done: 1),
        YmH1(l.t('whoJoin')),
        Text(l.t('laterProfile'),
            style: TextStyle(color: context.muted, fontSize: 15)),
        for (final r in [UserRole.rider, UserRole.mechanic, UserRole.tow])
          YmRoleCard(
            emoji: roleEmoji[r]!,
            title: l.t('role_${r.name}_t'),
            subtitle: l.t('role_${r.name}_d'),
            selected: role == r,
            onTap: () => setState(() => role = r),
          ),
        const SocialButtons(),
        const Spacer(),
        YmBtn(l.t('continue'),
            kind: YmBtnKind.accent,
            block: true,
            onTap: role == null ? null : () => setState(() => step = 2)),
      ]);
    }
    final r = role!;
    return _AuthPage(onBack: () => setState(() => step = 1), children: [
      const YmProgress(total: 2, done: 2),
      Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: context.ym.accent,
              borderRadius: BorderRadius.circular(999)),
          child: Text('${roleEmoji[r]} ${l.t('role_${r.name}_t')}',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: context.ym.onAccent)),
        ),
      ),
      YmH1(l.t('yourData')),
      YmField(
          label: l.t('fullName'),
          hint: l.t('fullNameHint'),
          ctrl: name,
          maxLength: 40,
          autofill: const [AutofillHints.name]),
      YmField(
          label: l.t('username'),
          hint: l.t('usernameHint'),
          ctrl: username,
          maxLength: 24,
          keyboard: TextInputType.visiblePassword,
          formatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_.]'))
          ],
          autofill: const [
            AutofillHints.newUsername
          ]),
      YmPasswordField(
          label: l.t('password'),
          hint: l.t('passwordMin'),
          ctrl: password,
          autofill: const [AutofillHints.newPassword]),
      YmPhoneField(
          label: r == UserRole.rider
              ? l.t('phoneOptional')
              : l.t('phoneForClients'),
          ctrl: phone),
      if (r == UserRole.rider)
        Text(l.t('phoneWhy'),
            style: TextStyle(fontSize: 12.5, color: context.muted)),
      if (r == UserRole.rider) ...[
        YmField(
            label: l.t('bikeLbl'),
            hint: l.t('bikeHint'),
            ctrl: bike,
            maxLength: 40),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(l.t('howRideQ')),
          const SizedBox(height: 6),
          YmSegmented<String>(
            value: riding,
            onChanged: (v) => setState(() => riding = v),
            options: [
              for (final x in ['personal', 'courier', 'both'])
                (x, l.t('riding_$x'))
            ],
          ),
        ]),
      ],
      if (r == UserRole.mechanic) ...[
        YmField(
            label: l.t('garageName'),
            hint: l.t('garageHint'),
            ctrl: garage,
            maxLength: 40),
        YmField(
            label: l.t('area'),
            hint: l.t('areaHintDemo'),
            ctrl: area,
            maxLength: 50),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(l.t('enginesServed')),
          const SizedBox(height: 6),
          EnginePicker(
            multi: true,
            selected: services,
            title: (e) => l.t('engT_$e'),
            subtitle: (e) => l.t('engMechSub_$e'),
            onTap: (e) => setState(() => services.contains(e) ? services.remove(e) : services.add(e)),
          ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(l.t('mechKind')),
          const SizedBox(height: 6),
          YmSegmented<String>(
            value: mechKind,
            onChanged: (v) => setState(() => mechKind = v),
            options: [for (final k in ['garage', 'mobile', 'both']) (k, l.t('kind_$k'))],
          ),
          const SizedBox(height: 6),
          Text(l.t('kindHint_$mechKind'), style: TextStyle(fontSize: 12.5, color: context.muted)),
        ]),
        YmField(
            label: l.t('hours'),
            hint: l.t('hoursHint'),
            ctrl: hours,
            maxLength: 30),
        if (mechKind != 'mobile')
          YmLocationField(
              label: l.t('garagePlace'),
              value: place,
              onChanged: (v) => setState(() => place = v)),
      ],
      if (r == UserRole.tow) ...[
        YmField(
            label: l.t('nameCompany'),
            hint: l.t('towNameHint'),
            ctrl: garage,
            maxLength: 40),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(l.t('truckKind')),
          const SizedBox(height: 6),
          YmSegmented<String>(
            value: truck,
            onChanged: (v) => setState(() => truck = v),
            options: [
              for (final k in ['platform', 'van', 'universal'])
                (k, l.t('truck_$k'))
            ],
          ),
        ]),
        YmField(
            label: l.t('workArea'),
            hint: l.t('workAreaHint'),
            ctrl: area,
            maxLength: 50),
        YmLocationField(
            label: l.t('towBase'),
            value: place,
            onChanged: (v) => setState(() => place = v)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: YmField(
                  label: l.t('inCity'),
                  hint: '25–35 ₼',
                  ctrl: p1,
                  maxLength: 20)),
          const SizedBox(width: 10),
          Expanded(
              child: YmField(
                  label: l.t('outCity'),
                  hint: '1.5 ₼ / km',
                  ctrl: p2,
                  maxLength: 20)),
        ]),
      ],
      GestureDetector(
        onTap: () => setState(() => agree = !agree),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                  value: agree,
                  onChanged: (v) => setState(() => agree = v ?? false))),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(children: [
              Text('${l.t('agreeRules')} ',
                  style: TextStyle(fontSize: 13, color: context.muted)),
              GestureDetector(
                onTap: () => context.push('/terms'),
                child: Text(l.t('readTerms'),
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline)),
              ),
            ]),
          ),
        ]),
      ),
      if (!hasSupabase) YmNote(l.t('demoMode')),
      YmBtn(l.t('finishReg'),
          kind: YmBtnKind.accent,
          block: true,
          busy: busy,
          onTap: busy ? null : _submit),
    ]);
  }
}
