import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../core/art.dart';
import '../core/backend.dart';
import '../core/config.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/prefs.dart';
import '../core/repo.dart';
import '../core/services.dart' show fmtPhone;
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'garage_history_profile.dart' show roleEmoji;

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

/// Demo welcome: dark hero, bike art, huge YOLDAŞ / MOTO.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return Scaffold(
      backgroundColor: YmColors.welcomeBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Align(
                alignment: Alignment.centerRight,
                child: LangSwitch(
                    color: Color(0xFF7A838E),
                    activeColor: YmColors.welcomeText)),
            Expanded(
              child: LayoutBuilder(
                builder: (ctx, c) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: c.maxWidth,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: SvgPicture.string(
                                bikeSvg('sport', '#F2B33A', dark: '#7A838E')),
                          ),
                          const SizedBox(height: 18),
                          Text.rich(
                            const TextSpan(children: [
                              TextSpan(text: 'YOLDAŞ\n'),
                              TextSpan(
                                  text: 'MOTO',
                                  style:
                                      TextStyle(color: YmColors.amberBright)),
                            ]),
                            style: context.text.displayLarge
                                ?.copyWith(color: YmColors.welcomeText),
                          ),
                          const SizedBox(height: 18),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Text(l.t('welcomeTag'),
                                style: const TextStyle(
                                    fontSize: 17,
                                    height: 1.45,
                                    color: YmColors.welcomeMuted)),
                          ),
                        ]),
                  ),
                ),
              ),
            ),
            YmBtn(l.t('register'),
                kind: YmBtnKind.accent,
                block: true,
                onTap: () => context.push('/signup')),
            const SizedBox(height: 16),
            YmBtn(l.t('login'),
                kind: YmBtnKind.light,
                block: true,
                onTap: () => context.push('/login')),
          ]),
        ),
      ),
    );
  }
}

/// Shared post-auth bootstrap: profile → providers + prefs + session.
Future<void> applyProfile(WidgetRef ref,
    {required Map<String, dynamic>? row,
    required String phone,
    String? name,
    UserRole fallbackRole = UserRole.rider,
    String? riding}) async {
  final n = (row?['name'] as String?)?.trim();
  final finalName =
      (n != null && n.isNotEmpty && n != phone) ? n : (name ?? n ?? '');
  ref.read(profileNameProvider.notifier).state = finalName;
  ref.read(profilePhoneProvider.notifier).state = phone;
  ref.read(profilePhotoProvider.notifier).state = row?['photo_url'] as String?;
  final r = (row?['riding_type'] as String?) ?? riding ?? 'personal';
  ref.read(profileRidingProvider.notifier).state = r;
  await Prefs.setStr(Prefs.name, finalName);
  await Prefs.setStr(Prefs.phone, phone);
  await Prefs.setStr(Prefs.riding, r);
  ref.read(settingsProvider.notifier).applyServer(
        radius: (row?['sos_radius_km'] as num?)?.toDouble(),
        visible: row?['visible_on_map'] as bool?,
        crash: row?['crash_on'] as bool?,
      );
  final role = row == null ? fallbackRole : roleFrom(row['role'] as String?);
  ref
      .read(sessionProvider.notifier)
      .login(role, admin: (row?['is_admin'] as bool?) ?? false);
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

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginScreen> {
  final phone = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final l = ref.read(l10nProvider);
    if (!isValidPhone(phone.text)) return ymToast(context, l.t('errPhone'));
    if (password.text.isEmpty) return ymToast(context, l.t('errFillPhonePass'));
    setState(() => busy = true);
    try {
      final p = normalizePhone(phone.text);
      final row = await Backend.signIn(p, password.text);
      if (row?['blocked'] == true) {
        await Backend.signOut();
        if (mounted) ymToast(context, l.t('errBlocked'));
        return;
      }
      await applyProfile(ref,
          row: row, phone: p, name: hasSupabase ? null : l.t('riderLbl'));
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
          YmPhoneField(label: l.t('phoneNumber'), ctrl: phone),
          const SizedBox(height: 16),
          YmField(
              label: l.t('password'),
              hint: '••••••',
              ctrl: password,
              obscure: true,
              autofill: const [AutofillHints.password],
              onSubmitted: (_) => _login()),
        ]),
      ),
      YmBtn(l.t('login'),
          kind: YmBtnKind.accent,
          block: true,
          busy: busy,
          onTap: busy ? null : _login),
      Center(
        child: TextButton(
          onPressed: () => Backend.canResetPassword
              ? context.push('/reset')
              : ymToast(context, l.t('resetUnavailable')),
          child: Text(l.t('forgotPassword'), style: TextStyle(color: context.muted, fontSize: 14)),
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
  final phone = TextEditingController();
  final password = TextEditingController();
  final bike = TextEditingController();
  final garage = TextEditingController();
  final area = TextEditingController();
  final hours = TextEditingController();
  final p1 = TextEditingController();
  final p2 = TextEditingController();
  String riding = 'personal';
  String truck = 'platform';
  final Set<String> services = {};
  bool agree = false, busy = false;

  @override
  void dispose() {
    for (final c in [
      name,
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
    if (name.text.trim().length < 2) {
      err = l.t('errName');
    } else if (!isValidPhone(phone.text)) {
      err = l.t('errPhone');
    } else if (password.text.length < 6) {
      err = l.t('errWeakPassword');
    } else if (role != UserRole.rider && garage.text.trim().isEmpty) {
      err = l.t('errCompany');
    } else if (role == UserRole.mechanic && services.isEmpty) {
      err = l.t('needOneService');
    } else if (role == UserRole.tow &&
        p1.text.trim().isEmpty &&
        p2.text.trim().isEmpty) {
      err = l.t('needOnePrice');
    } else if (!agree) {
      err = l.t('errTerms');
    }
    if (err != null) return ymToast(context, err);
    setState(() => busy = true);
    try {
      final ph = normalizePhone(phone.text);
      final n = name.text.trim();
      await Backend.signUp(ph, password.text,
          name: n, role: role!.name, riding: riding, lang: ref.read(settingsProvider).lang);
      Map<String, dynamic>? row;
      if (AppConfig.authOtp && hasSupabase) {
        if (!mounted) return;
        // Phone ownership is proven by the SMS code before the account opens.
        final ok = await showOtpSheet(context,
            phone: ph,
            verify: (code) async => row = await Backend.verifySignup(ph, code),
            resend: () => Backend.resendSignupCode(ph));
        if (!ok) return;
      } else {
        row = await Backend.signIn(ph, password.text);
      }
      switch (role!) {
        case UserRole.mechanic:
          await Repo.saveMechanicProfile(
            kind: 'garage',
            displayName: garage.text.trim(),
            services: [...L10n.serviceIds.where(services.contains)],
            area: area.text.trim(),
            hours: hours.text.trim(),
            phone: ph,
            addr: ref.read(locationProvider),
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
            at: ref.read(locationProvider),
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
      ref.invalidate(bikesProvider);
      if (mounted) {
        ymToast(context, l.f('regDone', {'name': n}));
        context.go(role == UserRole.mechanic
            ? '/masters'
            : role == UserRole.tow
                ? '/tow'
                : '/map');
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
      YmPhoneField(label: l.t('phoneNumber'), ctrl: phone),
      YmField(
          label: l.t('password'),
          hint: l.t('passwordMin'),
          ctrl: password,
          obscure: true,
          autofill: const [AutofillHints.newPassword]),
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
          YmLbl(l.t('services')),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in L10n.serviceIds)
              YmChip(
                  label: l.problemName(s),
                  selected: services.contains(s),
                  onTap: () => setState(() => services.contains(s)
                      ? services.remove(s)
                      : services.add(s))),
          ]),
        ]),
        YmField(
            label: l.t('hours'),
            hint: l.t('hoursHint'),
            ctrl: hours,
            maxLength: 30),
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

// ───────────────────────── SMS code (OTP) ─────────────────────────

/// Asks for the SMS code and runs [verify] until it succeeds.
/// Returns true on success, false if the user closed the sheet.
Future<bool> showOtpSheet(BuildContext context,
    {required String phone,
    required Future<void> Function(String code) verify,
    required Future<void> Function() resend}) async {
  final ok = await showYmSheet<bool>(context, _OtpSheet(phone: phone, verify: verify, resend: resend));
  return ok == true;
}

class _OtpSheet extends ConsumerStatefulWidget {
  final String phone;
  final Future<void> Function(String code) verify;
  final Future<void> Function() resend;
  const _OtpSheet({required this.phone, required this.verify, required this.resend});
  @override
  ConsumerState<_OtpSheet> createState() => _OtpSheetState();
}

class _OtpSheetState extends ConsumerState<_OtpSheet> {
  final code = TextEditingController();
  bool busy = false;
  int wait = 60;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _countdown();
  }

  void _countdown() {
    _t?.cancel();
    setState(() => wait = 60);
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || wait <= 0) return t.cancel();
      setState(() => wait--);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final l = ref.read(l10nProvider);
    if (code.text.trim().length < 6) return ymToast(context, l.t('errOtp'));
    setState(() => busy = true);
    try {
      await widget.verify(code.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resend() async {
    final l = ref.read(l10nProvider);
    try {
      await widget.resend();
      _countdown();
      if (mounted) ymToast(context, l.t('otpResent'));
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      Text(l.t('otpTitle'), style: context.text.headlineSmall),
      Text(l.f('otpSent', {'phone': fmtPhone(widget.phone)}), style: TextStyle(color: context.muted)),
      YmField(
        hint: l.t('otpCode'),
        ctrl: code,
        keyboard: TextInputType.number,
        autofocus: true,
        maxLength: 6,
        autofill: const [AutofillHints.oneTimeCode],
        formatters: [FilteringTextInputFormatter.digitsOnly],
        onSubmitted: (_) => _verify(),
      ),
      YmBtn(l.t('verify'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: busy ? null : _verify),
      Center(
        child: TextButton(
          onPressed: wait > 0 ? null : _resend,
          child: Text(wait > 0 ? l.f('otpResendIn', {'s': '$wait'}) : l.t('otpResend')),
        ),
      ),
    ]);
  }
}

/// Password reset by SMS code (OTP mode only).
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});
  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetState();
}

class _ResetState extends ConsumerState<ResetPasswordScreen> {
  final phone = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l = ref.read(l10nProvider);
    if (!isValidPhone(phone.text)) return ymToast(context, l.t('errPhone'));
    if (password.text.length < 6) return ymToast(context, l.t('errWeakPassword'));
    setState(() => busy = true);
    final p = normalizePhone(phone.text);
    try {
      await Backend.requestPasswordReset(p);
      if (!mounted) return;
      Map<String, dynamic>? row;
      final ok = await showOtpSheet(context,
          phone: p,
          verify: (code) async => row = await Backend.confirmPasswordReset(p, code, password.text),
          resend: () => Backend.requestPasswordReset(p));
      if (!ok || !mounted) return;
      if (row?['blocked'] == true) {
        await Backend.signOut();
        if (mounted) ymToast(context, l.t('errBlocked'));
        return;
      }
      await applyProfile(ref, row: row, phone: p);
      if (mounted) {
        ymToast(context, l.t('resetDone'));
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
      YmH1(l.t('resetTitle')),
      Text(l.t('resetSub'), style: TextStyle(color: context.muted, fontSize: 15)),
      YmPhoneField(label: l.t('phoneNumber'), ctrl: phone),
      YmField(
          label: l.t('newPassword'),
          hint: l.t('passwordMin'),
          ctrl: password,
          obscure: true,
          autofill: const [AutofillHints.newPassword],
          onSubmitted: (_) => _submit()),
      YmBtn(l.t('sendCode'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: busy ? null : _submit),
      const Spacer(),
    ]);
  }
}
