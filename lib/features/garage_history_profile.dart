import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/backend.dart';
import '../core/engine.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/notify.dart';
import '../core/geo.dart';
import '../core/photos.dart';
import '../core/pickers.dart';
import '../core/prefs.dart';
import '../core/push.dart';
import '../core/realtime.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'billing.dart' show PageTopCard, SubscriptionTile, openPlaySubscriptions;
import 'chat.dart' show openChat;
import 'directory_tow.dart' show showMasterForm, showMasterSheet, showTowForm, showTowSheet;
import 'forum.dart' show MyForumPostsCard;
import 'social.dart' show SocialSection;
import 'social_login.dart' show isSocialAccount;

/// Version from the app bundle (pubspec version + build).
final appVersionProvider = FutureProvider<String>((_) async {
  final i = await PackageInfo.fromPlatform();
  return '${i.version} (${i.buildNumber})';
});

const roleEmoji = {UserRole.rider: '🏍️', UserRole.mechanic: '🔧', UserRole.tow: '🚛', UserRole.admin: '🛡'};

/// Demo `renderMe()`: identity card, role card, radius, crash detection,
/// role switch, logout — plus garage / listings / history / settings.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final s = ref.watch(settingsProvider);
    final sn = ref.read(settingsProvider.notifier);
    final sess = ref.watch(sessionProvider);
    final name = ref.watch(profileNameProvider);
    final phone = ref.watch(profilePhoneProvider);
    final photo = ref.watch(profilePhotoProvider);
    final contacts = ref.watch(emergencyContactsProvider);

    return YmPage(
      title: l.t('myProfile'),
      children: [
        // ── Identity ──
        YmCard(children: [
          Row(children: [
            GestureDetector(
              onTap: hasSupabase ? () => _changePhoto(context, ref) : null,
              child: photo != null
                  ? YmAvatar(name, radius: 26, url: photo)
                  : YmLeadingIcon.emoji(roleEmoji[sess.role]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name.isEmpty ? l.t('yourName') : name, style: context.text.titleLarge),
                Text(
                    [
                      if (ref.watch(profileUsernameProvider).isNotEmpty) '@${ref.watch(profileUsernameProvider)}',
                      if (phone.isNotEmpty) fmtPhone(phone),
                    ].join(' · '),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(fontSize: 13, color: p.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(height: 6),
                _RolePill('${roleEmoji[sess.role]} ${l.t('role_${sess.role.name}_t')}'),
              ]),
            ),
          ]),
        ]),

        // ── Quick tiles ──
        GridView.count(
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: .95,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            for (final (icon, key, route) in [
              (Icons.two_wheeler_rounded, 'garage', '/garage'),
              (Icons.sell_rounded, 'myListings', '/my-listings'),
              (Icons.chat_bubble_rounded, 'messages', '/chats'),
              (Icons.notifications_rounded, 'notifs', '/notifs'),
            ])
              YmBigTile(square: true, icon: icon, label: l.t(key), selected: false, onTap: () => context.push(route)),
          ],
        ),

        // ── Role card ──
        switch (sess.role) {
          UserRole.mechanic => const _MasterCard(),
          UserRole.tow => const _TowCard(),
          _ => const _RiderCard(),
        },

        // ── Forum ──
        const MyForumPostsCard(),

        // ── Radius ──
        YmLbl(l.t('notifRadius')),
        YmSegmented<double>(
          value: s.sosRadiusKm,
          options: [for (final r in sosRadii) (r, '${r.toStringAsFixed(0)} ${unitLabel('km')}')],
          onChanged: (r) {
            sn.setRadius(r);
            ref.read(sosFeedProvider.notifier).load();
          },
        ),

        // ── Crash detection ──
        YmLbl(l.t('crashDetection')),
        YmCard(children: [
          Text(l.t('crashCardText'), style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
          Row(children: [
            Expanded(child: Text(l.t('crashOnLbl'), style: const TextStyle(fontWeight: FontWeight.w600))),
            Switch(value: s.crashOn, onChanged: sn.toggleCrash),
          ]),
          if (s.crashOn && contacts.isEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              decoration: BoxDecoration(
                color: p.sos.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.sos.withValues(alpha: .5)),
              ),
              child: Row(children: [
                Icon(Icons.warning_amber_rounded, color: p.sos, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.t('noContactsTitle'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(l.t('noContactsBody'), style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35)),
                  ]),
                ),
                const SizedBox(width: 8),
                YmBtn(l.t('addContact'), small: true, kind: YmBtnKind.sos, onTap: () => context.push('/contacts')),
              ]),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: YmBtn(l.t('startCrashTest'), kind: YmBtnKind.sos, onTap: () => context.push('/crash?test=1')),
          ),
        ]),

        // ── Friends, group ride, live link ──
        const SocialSection(),

        // ── More ──
        YmSection(title: l.t('moreSettings'), children: [
          YmRow(
              icon: Icons.local_shipping_outlined,
              title: l.t('flProfileRow'),
              subtitle: l.t('flProfileSub'),
              onTap: () => context.push('/fleet')),
          YmRow(icon: Icons.history_rounded, title: l.t('activity'), onTap: () => context.push('/activity')),
          YmRow(icon: Icons.block_rounded, title: l.t('blockedUsers'), onTap: () => context.push('/blocked')),
          YmRow(
            icon: Icons.contact_phone_outlined,
            title: l.t('emergencyContacts'),
            value: contacts.isEmpty ? l.t('none') : '${contacts.length}',
            onTap: () => context.push('/contacts'),
          ),
          YmRow(
            icon: Icons.translate_rounded,
            title: l.t('language'),
            value: L10n.langNames[s.lang],
            onTap: () => _pick<String>(context, l, l.t('language'), [for (final lg in L10n.langs) (lg, L10n.langNames[lg]!)], s.lang, sn.setLang),
          ),
          YmRow(
            icon: Icons.contrast_rounded,
            title: l.t('theme'),
            value: l.t('theme_${s.themeMode.name}'),
            onTap: () => _pick<ThemeMode>(context, l, l.t('theme'),
                [(ThemeMode.system, l.t('theme_system')), (ThemeMode.light, l.t('theme_light')), (ThemeMode.dark, l.t('theme_dark'))], s.themeMode, sn.setTheme),
          ),
          if (hasSupabase)
            if (!isSocialAccount) YmRow(icon: Icons.lock_outline_rounded, title: l.t('changePassword'), onTap: () => showYmSheet(context, const _PasswordSheet())),
          YmRow(
              icon: Icons.support_agent_rounded,
              title: l.t('support'),
              subtitle: l.t('supportSub'),
              onTap: () => openChat(context, ref, 'support', title: l.t('support'))),
          YmRow(icon: Icons.description_outlined, title: l.t('terms'), onTap: () => context.push('/terms')),
          if (sess.isAdmin) YmRow(icon: Icons.admin_panel_settings_outlined, title: l.t('adminPanel'), onTap: () => context.push('/admin')),
        ]),

        YmBtn(l.t('switchRole'), kind: YmBtnKind.ghost, block: true, onTap: () => showYmSheet(context, const _RoleSheet())),
        YmBtn(l.t('logout'), kind: YmBtnKind.ghost, block: true, onTap: () => _logout(context, ref)),
        Center(
          child: TextButton(
            onPressed: () => _deleteAccount(context, ref),
            child: Text(l.t('deleteAccount'), style: TextStyle(color: p.sos, fontSize: 13)),
          ),
        ),
        Center(child: Text('YoldashMoto ${ref.watch(appVersionProvider).valueOrNull ?? ''}', style: TextStyle(fontSize: 12, color: p.muted))),
      ],
    );
  }

  Future<void> _changePhoto(BuildContext context, WidgetRef ref) async {
    final urls = await pickAndUpload(context, ref.read(l10nProvider), 'avatars', max: 1);
    if (urls.isEmpty) return;
    ref.read(profilePhotoProvider.notifier).state = urls.first;
    await Backend.updateProfile({'photo_url': urls.first});
  }

  void _pick<T>(BuildContext context, L10n l, String title, List<(T, String)> options, T value, ValueChanged<T> onPick) {
    showYmSheet(
      context,
      YmSheetBody(children: [
        Text(title, style: context.text.headlineSmall),
        for (final o in options)
          YmOpt(
            title: o.$2,
            selected: o.$1 == value,
            onTap: () {
              onPick(o.$1);
              Navigator.pop(context);
            },
          ),
      ]),
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final l = ref.read(l10nProvider);
    final ok = await ymConfirm(context, title: l.t('logoutQ'), confirm: l.t('logout'), cancel: l.t('cancel'));
    if (!ok) return;
    await endSession(ref);
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final l = ref.read(l10nProvider);
    // Deleting the account does not stop a Google Play subscription.
    final renewing = <Subscription>[];
    for (final kind in const ['mechanic', 'tow']) {
      try {
        final s = await Repo.mySubscription(kind);
        if (s.live && s.autoRenew && s.productId != null) renewing.add(s);
      } catch (_) {}
    }
    if (!context.mounted) return;
    if (renewing.isNotEmpty) {
      final manage = await ymConfirm(context,
          title: l.t('deleteSubQ'), body: l.t('deleteSubBody'), confirm: l.t('deleteSubManage'), cancel: l.t('deleteSubContinue'));
      if (manage) {
        await openPlaySubscriptions(renewing.first.productId!);
        return;
      }
      if (!context.mounted) return;
    }
    final ok = await ymConfirm(context,
        title: l.t('deleteAccountQ'), body: l.t('deleteAccountBody'), confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
    if (!ok) return;
    final erased = await Backend.deleteAccount();
    if (!erased && hasSupabase && myUid != null) {
      await Backend.report('account_deletion', myUid!, 'User requested account deletion');
    }
    if (context.mounted) ymToast(context, l.t(erased ? 'accountDeleted' : 'deletionRequested'));
    await endSession(ref);
  }
}

Future<void> endSession(WidgetRef ref) async {
  final mp = ref.read(myMechProvider).valueOrNull;
  if (mp != null && ref.read(mechOnlineProvider)) await Repo.setMechanicOnline(mp.id, false);
  await ref.read(liveSyncProvider).stop();
  await unregisterPushToken();
  await Backend.signOut();
  ref.read(mySosProvider.notifier).state = null;
  ref.read(myOrderProvider.notifier).state = null;
  ref.read(activeJobProvider.notifier).state = null;
  ref.read(mechOnlineProvider.notifier).state = false;
  ref.read(notifProvider.notifier).clear();
  ref.read(profileNameProvider.notifier).state = '';
  ref.read(profilePhoneProvider.notifier).state = '';
  ref.read(profilePhotoProvider.notifier).state = null;
  ref.read(respondedSosProvider.notifier).state = {};
  ref.read(offlineQueueProvider.notifier).clear();
  await Prefs.remove(Prefs.name);
  await Prefs.remove(Prefs.phone);
  await Prefs.remove(Prefs.username);
  ref.read(profileUsernameProvider.notifier).state = '';
  await Prefs.remove(Prefs.responded);
  // The next account on this device must not inherit these.
  ref.read(favoritesProvider.notifier).state = {};
  ref.read(selectedBikeProvider.notifier).state = null;
  // Crash alerts must never reach the previous account's family.
  ref.read(emergencyContactsProvider.notifier).state = const [];
  await Prefs.remove(Prefs.favs);
  await Prefs.remove(Prefs.bike);
  await Prefs.remove(Prefs.contacts);
  ref.invalidate(liveSyncProvider);
  ref.read(sessionProvider.notifier).logout();
}

class _RolePill extends StatelessWidget {
  final String text;
  const _RolePill(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: context.ym.accent, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.ym.onAccent)),
      );
}

/// Demo `.editrow` list inside a card.
class _EditRows extends StatelessWidget {
  final List<(String, String?)> rows;
  const _EditRows(this.rows);
  @override
  Widget build(BuildContext context) {
    final r = rows.where((e) => e.$2 != null && e.$2!.isNotEmpty).toList();
    return Column(children: [
      for (var i = 0; i < r.length; i++)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: context.ym.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r[i].$1, style: TextStyle(fontSize: 12, color: context.muted, fontWeight: FontWeight.w600)),
            Text(r[i].$2!, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        ),
    ]);
  }
}

Widget _cardHead(BuildContext context, String title, String edit, VoidCallback onEdit) => Row(children: [
      Expanded(child: Text(title, style: context.text.titleLarge)),
      YmBtn(edit, small: true, kind: YmBtnKind.ghost, onTap: onEdit),
    ]);

class _RiderCard extends ConsumerWidget {
  const _RiderCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final bikes = ref.watch(bikesProvider).valueOrNull ?? const <Bike>[];
    final sel = ref.watch(selectedBikeProvider);
    final bike = bikes.where((b) => b.id == sel).firstOrNull ?? bikes.firstOrNull;
    return YmCard(children: [
      _cardHead(context, l.t('myData'), l.t('change'), () => showYmSheet(context, const _RiderEditSheet())),
      _EditRows([
        // Name, login and phone are on the card above; only what is not.
        if (ref.watch(profilePhoneProvider).isEmpty) (l.t('phone'), l.t('noPhone')),
        (l.t('bikeLbl'), bike?.title ?? '—'),
        (l.t('howRide'), l.t('riding_${ref.watch(profileRidingProvider)}')),
      ]),
    ]);
  }
}

class _MasterCard extends ConsumerWidget {
  const _MasterCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final mp = ref.watch(myMechProvider).valueOrNull;
    if (mp == null) {
      return YmCta(text: l.t('joinCta'), button: l.t('joinAsMaster'), onTap: () => showMasterForm(context));
    }
    final public = (ref.watch(mechanicsProvider).valueOrNull ?? const <MechanicInfo>[]).where((m) => m.id == mp.id).firstOrNull;
    return YmCard(children: [
      _cardHead(context, l.t('myMasterPage'), l.t('change'), () => showMasterForm(context)),
      if (mp.status == 'suspended' || mp.status == 'rejected')
        YmNotice(mp.statusReason ?? l.t('billSuspended'), tone: YmTone.danger)
      else ...[
        const SubscriptionTile(kind: 'mechanic'),
        if (mp.approved) PageTopCard(pageId: mp.id, topUntil: mp.topUntil),
      ],
      _EditRows([
        (l.t('garageName'), mp.displayName),
        (l.t('phone'), fmtPhone(mp.phone)),
        (l.t('area'), mp.area),
        (l.t('hours'), mp.hours),
        (l.t('note'), mp.note),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        YmTag(l.t('kindTag_${mp.kind}')),
        for (final e in servedEngines(mp.services)) YmTag(l.t('eng_$e')),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        YmBtn(l.t('editProfile'), small: true, kind: YmBtnKind.accent, onTap: () => showMasterForm(context)),
        if (public != null) YmBtn(l.t('viewMyPage'), small: true, kind: YmBtnKind.ghost, onTap: () => showMasterSheet(context, public)),
        if (mp.approved) YmBtn(l.t('workCtaBtn'), small: true, kind: YmBtnKind.ghost, onTap: () => context.push('/work')),
        if (mp.approved) YmBtn(l.t('myParts'), small: true, kind: YmBtnKind.ghost, onTap: () => context.push('/my-parts')),
      ]),
    ]);
  }
}

class _TowCard extends ConsumerWidget {
  const _TowCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final t = ref.watch(myTowProvider).valueOrNull;
    if (t == null) {
      return YmCta(text: l.t('towCtaNew'), button: l.t('openPage'), onTap: () => showTowForm(context));
    }
    return YmCard(children: [
      _cardHead(context, l.t('myTowPage'), l.t('change'), () => showTowForm(context)),
      if (t.suspended)
        YmNotice(l.t('billSuspended'), tone: YmTone.danger)
      else ...[
        const SubscriptionTile(kind: 'tow'),
        if (t.verified) PageTopCard(pageId: t.id, topUntil: t.topUntil),
      ],
      _EditRows([
        (l.t('nameCompany'), t.name),
        (l.t('phone'), fmtPhone(t.phone)),
        (l.t('truck'), t.truckType == null ? null : l.t('truck_${t.truckType}')),
        (l.t('area'), t.area),
        (l.t('hours'), t.hours),
      ]),
      Text(l.t('prices'), style: TextStyle(fontSize: 12, color: context.muted, fontWeight: FontWeight.w600)),
      t.priceLines.isEmpty
          ? Text(l.t('noPricesYet'), style: TextStyle(fontSize: 13, color: context.muted))
          : Wrap(spacing: 8, runSpacing: 8, children: [for (final x in t.priceLines) YmTag(x)]),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.t('freeSwitch'), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(l.t('freeSwitchSub'), style: TextStyle(fontSize: 13, color: context.muted)),
          ]),
        ),
        Switch(
          value: t.availableNow,
          onChanged: (v) async {
            await Repo.setTowAvailable(t.id, v);
            ref.invalidate(myTowProvider);
            ref.invalidate(towProvider);
            if (context.mounted) ymToast(context, l.t(v ? 'towBannerFree' : 'towBannerBusy'));
          },
        ),
      ]),
      Align(alignment: Alignment.centerLeft, child: YmBtn(l.t('viewMyPage'), small: true, kind: YmBtnKind.ghost, onTap: () => showTowSheet(context, t))),
    ]);
  }
}

/// Demo `riderEdit()`.
class _RiderEditSheet extends ConsumerStatefulWidget {
  const _RiderEditSheet();
  @override
  ConsumerState<_RiderEditSheet> createState() => _RiderEditState();
}

class _RiderEditState extends ConsumerState<_RiderEditSheet> {
  late final name = TextEditingController(text: ref.read(profileNameProvider));
  late final phone = TextEditingController(text: localPhone(ref.read(profilePhoneProvider)));
  late final bike = TextEditingController();
  late String riding = ref.read(profileRidingProvider);
  Bike? cur;
  bool saving = false, filled = false;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    bike.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    final n = name.text.trim();
    if (n.length < 2) return ymToast(context, l.t('errName'));
    final ph = phone.text.trim().isEmpty ? null : phone.text;
    if (ph != null && !isValidPhone(ph)) return ymToast(context, l.t('errPhone'));
    final normalized = ph == null ? '' : normalizePhone(ph);
    setState(() => saving = true);
    final ok = await Backend.updateProfile({'name': n, 'riding_type': riding, 'phone': ph == null ? null : normalized});
    if (!mounted) return;
    if (!ok) {
      setState(() => saving = false);
      return ymToast(context, l.t('errGeneric'));
    }
    ref.read(profilePhoneProvider.notifier).state = normalized;
    await Prefs.setStr(Prefs.phone, normalized);
    ref.read(profileNameProvider.notifier).state = n;
    ref.read(profileRidingProvider.notifier).state = riding;
    await Prefs.setStr(Prefs.name, n);
    await Prefs.setStr(Prefs.riding, riding);
    // "Motosiklet" free text ↔ default bike (make = first word).
    final b = bike.text.trim();
    if (b.isNotEmpty && b != cur?.title) {
      final parts = b.split(RegExp(r'\s+'));
      final make = parts.first, model = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      final nb = cur?.withName(make, model) ?? Bike(id: nid(), make: make, model: model, year: DateTime.now().year);
      await Repo.saveBike(nb, isNew: cur == null);
      ref.invalidate(bikesProvider);
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(l.t('dataUpdated'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final bikes = ref.watch(bikesProvider).valueOrNull ?? const <Bike>[];
    if (!filled) {
      filled = true;
      final sel = ref.read(selectedBikeProvider);
      cur = bikes.where((b) => b.id == sel).firstOrNull ?? bikes.firstOrNull;
      bike.text = cur?.title ?? '';
    }
    return YmSheetBody(children: [
      Text(l.t('editMyData'), style: context.text.headlineSmall),
      YmField(label: l.t('fullName'), hint: l.t('fullNameHint'), ctrl: name, maxLength: 40),
      YmPhoneField(label: l.t('phoneOptional'), ctrl: phone),
      Text(l.t('phoneWhy'), style: TextStyle(fontSize: 12.5, color: context.muted)),
      YmField(label: l.t('bikeLbl'), hint: l.t('bikeHint'), ctrl: bike, maxLength: 40),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('howRide')),
        const SizedBox(height: 6),
        YmSegmented<String>(
          value: riding,
          onChanged: (v) => setState(() => riding = v),
          options: [for (final r in ['personal', 'courier', 'both']) (r, l.t('riding_$r'))],
        ),
      ]),
      YmBtn(l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: () => Navigator.pop(context)),
    ]);
  }
}

class _PasswordSheet extends ConsumerStatefulWidget {
  const _PasswordSheet();
  @override
  ConsumerState<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends ConsumerState<_PasswordSheet> {
  final pass = TextEditingController();
  final again = TextEditingController();
  bool saving = false;

  @override
  void dispose() {
    pass.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    if (pass.text.length < 8) return ymToast(context, l.t('errWeakPassword'));
    if (pass.text != again.text) return ymToast(context, l.t('errPasswordsDiffer'));
    setState(() => saving = true);
    try {
      await Backend.changePassword(pass.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(l.t('passwordChanged'))));
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      Text(l.t('changePassword'), style: context.text.headlineSmall),
      YmPasswordField(label: l.t('newPassword'), hint: l.t('passwordMin'), ctrl: pass, autofill: const [AutofillHints.newPassword]),
      YmPasswordField(label: l.t('repeatPassword'), ctrl: again, onSubmitted: (_) => _save()),
      YmBtn(l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
    ]);
  }
}

/// Demo `roleSheet()`.
class _RoleSheet extends ConsumerStatefulWidget {
  const _RoleSheet();
  @override
  ConsumerState<_RoleSheet> createState() => _RoleSheetState();
}

class _RoleSheetState extends ConsumerState<_RoleSheet> {
  late UserRole pick = ref.read(sessionProvider).role;

  Future<void> _confirm() async {
    final l = ref.read(l10nProvider);
    final cur = ref.read(sessionProvider).role;
    if (pick == cur) return Navigator.pop(context);
    ref.read(sessionProvider.notifier).setRole(pick);
    if (cur == UserRole.mechanic && ref.read(mechOnlineProvider)) {
      final mp = ref.read(myMechProvider).valueOrNull;
      if (mp != null) await Repo.setMechanicOnline(mp.id, false);
      ref.read(mechOnlineProvider.notifier).state = false;
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(l.f('yourRole', {'r': l.t('role_${pick.name}_t')}))));
    final ctx = nav.context;
    if (!ctx.mounted) return;
    if (pick == UserRole.mechanic && ref.read(myMechProvider).valueOrNull == null) showMasterForm(ctx);
    if (pick == UserRole.tow && ref.read(myTowProvider).valueOrNull == null) showTowForm(ctx);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      Text(l.t('switchRole'), style: context.text.headlineSmall),
      Text(l.t('roleChangeSub'), style: TextStyle(fontSize: 13, color: context.muted)),
      for (final r in [UserRole.rider, UserRole.mechanic, UserRole.tow])
        YmRoleCard(
          emoji: roleEmoji[r]!,
          title: l.t('role_${r.name}_t'),
          subtitle: l.t('role_${r.name}_d'),
          selected: pick == r,
          onTap: () => setState(() => pick = r),
        ),
      YmBtn(l.t('confirm'), kind: YmBtnKind.accent, block: true, onTap: _confirm),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: () => Navigator.pop(context)),
    ]);
  }
}

// ───────────────────────── Emergency contacts ─────────────────────────

class ContactsScreen extends ConsumerWidget {
  const ContactsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final contacts = ref.watch(emergencyContactsProvider);
    Future<void> setList(List<String> v) async {
      ref.read(emergencyContactsProvider.notifier).state = v;
      await Prefs.setList(Prefs.contacts, v);
      // Server copy: an SOS or crash alert reaches these contacts in the app.
      await Backend.saveEmergencyContacts(v);
    }

    return YmScaffold(
      title: l.t('emergencyContacts'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl),
        children: [
          Text(l.t('contactsInfo'), style: context.text.bodyMedium?.copyWith(color: context.muted)),
          if (contacts.isNotEmpty)
            YmSection(children: [
              for (final c in contacts)
                YmRow(
                  icon: Icons.person_outline_rounded,
                  title: fmtPhone(c),
                  trailing: IconButton(
                    icon: Icon(Icons.remove_circle_outline_rounded, color: context.muted),
                    onPressed: () => setList(contacts.where((e) => e != c).toList()),
                  ),
                ),
            ]),
          if (contacts.length < 3)
            YmSection(children: [
              YmRow(
                icon: Icons.add_rounded,
                title: l.t('addContact'),
                onTap: () async {
                  final v = await ymPrompt(context, title: l.t('addContact'), hint: '+994 50 000 00 00', confirm: l.t('add'), cancel: l.t('cancel'), keyboard: TextInputType.phone);
                  if (v == null) return;
                  if (!isValidPhone(v)) {
                    if (context.mounted) ymToast(context, l.t('errPhone'));
                    return;
                  }
                  final p = normalizePhone(v);
                  if (!contacts.contains(p)) await setList([...contacts, p]);
                },
              ),
            ]),
          if (contacts.isNotEmpty)
            YmSection(footer: l.t('contactsInviteHint'), children: [
              YmRow(
                icon: Icons.ios_share_rounded,
                title: l.t('contactsInvite'),
                onTap: () => Share.share(l.t('contactsInviteText')),
              ),
            ]),
          YmSection(children: [
            YmRow(icon: Icons.call_outlined, title: l.t('emergency112'), destructive: true, onTap: () => callPhone('112')),
            YmRow(icon: Icons.local_hospital_outlined, title: l.t('callAmbulance'), destructive: true, onTap: () => callPhone('103')),
          ]),
        ],
      ),
    );
  }
}

// ───────────────────────── Garage ─────────────────────────

class GarageScreen extends ConsumerWidget {
  const GarageScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(bikesProvider);
    final sel = ref.watch(selectedBikeProvider);
    final bikes = async.valueOrNull ?? const <Bike>[];
    return YmScaffold(
      title: l.t('garage'),
      actions: [IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => showYmSheet(context, const _BikeSheet()))],
      body: async.isLoading && !async.hasValue
          ? const Center(child: YmSpinner())
          : bikes.isEmpty
              ? Center(
                  child: YmEmpty(l.t('noBikes'), subtitle: l.t('noBikesSub'), icon: Icons.two_wheeler_outlined,
                      actionLabel: l.t('addBike'), onAction: () => showYmSheet(context, const _BikeSheet())))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl),
                  children: [
                    YmSection(
                      footer: l.t('defaultBikeHint'),
                      children: [
                        for (final b in bikes)
                          YmRow(
                            leading: const YmLeadingIcon(Icons.two_wheeler_outlined, size: 44),
                            title: b.title,
                            subtitle: [b.subtitle, for (final r in b.reminders) bikeReminderText(l, r)].join('\n'),
                            onTap: () => showYmSheet(context, _BikeSheet(bike: b)),
                            trailing: IconButton(
                              tooltip: l.t('default'),
                              icon: Icon((sel ?? bikes.first.id) == b.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
                              onPressed: () {
                                ref.read(selectedBikeProvider.notifier).state = b.id;
                                Prefs.setStr(Prefs.bike, b.id);
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
    );
  }
}

class _BikeSheet extends ConsumerStatefulWidget {
  final Bike? bike;
  const _BikeSheet({this.bike});
  @override
  ConsumerState<_BikeSheet> createState() => _BikeSheetState();
}

class _BikeSheetState extends ConsumerState<_BikeSheet> {
  late final make = TextEditingController(text: widget.bike?.make ?? '');
  late final model = TextEditingController(text: widget.bike?.model ?? '');
  late final year = TextEditingController(text: widget.bike?.year.toString() ?? '');
  late final cc = TextEditingController(text: widget.bike?.cc?.toString() ?? '');
  late final plate = TextEditingController(text: widget.bike?.plate ?? '');
  late final color = TextEditingController(text: widget.bike?.color ?? '');
  late final odo = TextEditingController(text: widget.bike?.odometerKm?.toString() ?? '');
  late final oilEvery = TextEditingController(text: widget.bike?.oilEveryKm?.toString() ?? '');
  late final oilLast = TextEditingController(text: widget.bike?.oilLastKm?.toString() ?? '');
  late DateTime? insurance = widget.bike?.insuranceUntil, inspection = widget.bike?.inspectionUntil;
  bool saving = false;

  Future<DateTime?> _pickDate(DateTime? cur) {
    final now = DateTime.now();
    return showDatePicker(
        context: context, initialDate: cur ?? now, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 6));
  }

  @override
  void dispose() {
    for (final c in [make, model, year, cc, plate, color, odo, oilEvery, oilLast]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    final y = int.tryParse(year.text);
    if (make.text.trim().isEmpty || model.text.trim().isEmpty || y == null || y < 1950 || y > DateTime.now().year + 1) {
      ymToast(context, l.t('errBikeForm'));
      return;
    }
    setState(() => saving = true);
    final b = Bike(
      id: widget.bike?.id ?? nid(),
      make: make.text.trim(),
      model: model.text.trim(),
      year: y,
      cc: int.tryParse(cc.text),
      plate: plate.text.trim().toUpperCase(),
      color: color.text.trim(),
      odometerKm: int.tryParse(odo.text),
      oilEveryKm: int.tryParse(oilEvery.text),
      oilLastKm: int.tryParse(oilLast.text),
      insuranceUntil: insurance,
      inspectionUntil: inspection,
    );
    final ok = await Repo.saveBike(b, isNew: widget.bike == null);
    ref.invalidate(bikesProvider);
    if (!mounted) return;
    Navigator.pop(context);
    if (!ok) ymToast(context, l.t('errGeneric'));
  }

  Future<void> _delete() async {
    final l = ref.read(l10nProvider);
    final ok = await ymConfirm(context, title: l.t('deleteBikeQ'), confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
    if (!ok) return;
    final deleted = await Repo.deleteBike(widget.bike!.id);
    if (!mounted) return;
    if (!deleted) return ymToast(context, l.t('errNetwork'));
    ref.invalidate(bikesProvider);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    Widget two(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: YmSpace.md), Expanded(child: b)]);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(YmSpace.page, 0, YmSpace.page, YmSpace.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.bike == null ? l.t('addBike') : l.t('editBike'), style: context.text.headlineSmall),
          const SizedBox(height: YmSpace.lg),
          two(YmField(label: l.t('make'), hint: 'Honda', ctrl: make), YmField(label: l.t('model'), hint: 'CB125F', ctrl: model)),
          const SizedBox(height: YmSpace.lg),
          two(
            YmField(label: l.t('year'), hint: '2022', ctrl: year, keyboard: TextInputType.number, formatters: digits),
            YmField(label: '${l.t('engine')}, cc', hint: '125', ctrl: cc, keyboard: TextInputType.number, formatters: digits),
          ),
          const SizedBox(height: YmSpace.lg),
          two(YmField(label: l.t('plate'), hint: '10-AB-123', ctrl: plate), YmField(label: l.t('color'), hint: '—', ctrl: color)),
          const SizedBox(height: YmSpace.xl),
          Text(l.t('svcTitle'), style: context.text.titleMedium),
          const SizedBox(height: 4),
          Text(l.t('svcInfo'), style: TextStyle(fontSize: 13, color: context.muted)),
          const SizedBox(height: YmSpace.lg),
          YmField(label: l.t('svcOdo'), hint: '12500', ctrl: odo, keyboard: TextInputType.number, formatters: digits),
          const SizedBox(height: YmSpace.lg),
          two(
            YmField(label: l.t('svcOilEvery'), hint: '3000', ctrl: oilEvery, keyboard: TextInputType.number, formatters: digits),
            YmField(label: l.t('svcOilLast'), hint: '11000', ctrl: oilLast, keyboard: TextInputType.number, formatters: digits),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.oil_barrel_outlined, size: 18),
              label: Text(l.t('svcOilToday')),
              onPressed: () => setState(() => oilLast.text = odo.text),
            ),
          ),
          YmSection(children: [
            YmRow(
              icon: Icons.shield_outlined,
              title: l.t('svcInsurance'),
              value: insurance == null ? l.t('svcPickDate') : '${l.day(insurance!)} ${insurance!.year}',
              onTap: () async {
                final d = await _pickDate(insurance);
                if (d != null) setState(() => insurance = d);
              },
            ),
            YmRow(
              icon: Icons.fact_check_outlined,
              title: l.t('svcInspection'),
              value: inspection == null ? l.t('svcPickDate') : '${l.day(inspection!)} ${inspection!.year}',
              onTap: () async {
                final d = await _pickDate(inspection);
                if (d != null) setState(() => inspection = d);
              },
            ),
          ]),
          const SizedBox(height: YmSpace.xl),
          FilledButton(onPressed: saving ? null : _save, child: saving ? const YmSpinner() : Text(l.t('save'))),
          if (widget.bike != null)
            TextButton(onPressed: _delete, style: TextButton.styleFrom(foregroundColor: YmColors.sos), child: Text(l.t('delete'))),
        ]),
      ),
    );
  }
}

/// "⚠️ Oil change in 200 km" and the like.
String bikeReminderText(L10n l, (String, int) r) {
  final (kind, v) = r;
  if (kind == 'oil') return v < 0 ? l.f('svcOilOver', {'n': '${-v}'}) : l.f('svcOilSoon', {'n': '$v'});
  final what = l.t(kind == 'insurance' ? 'svcInsurance' : 'svcInspection');
  if (v < 0) return l.f('svcDateOver', {'what': what});
  return v == 0 ? l.f('svcDateToday', {'what': what}) : l.f('svcDateSoon', {'what': what, 'n': '$v'});
}

/// Once a day: a local notification for each bike that needs service.
Future<void> checkBikeReminders(WidgetRef ref) async {
  final sp = await SharedPreferences.getInstance();
  final today = DateTime.now().toIso8601String().substring(0, 10);
  if (sp.getString('ym.svcChecked') == today) return;
  final bikes = await ref.read(bikesProvider.future).catchError((_) => const <Bike>[]);
  await sp.setString('ym.svcChecked', today);
  final l = ref.read(l10nProvider);
  for (final b in bikes) {
    final r = b.reminders;
    if (r.isEmpty) continue;
    await loudPush(ref, '🔧 ${b.title}', r.map((x) => bikeReminderText(l, x)).join(' · '), route: '/garage');
  }
}

// ───────────────────────── Activity ─────────────────────────

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(activityProvider);
    final items = async.valueOrNull ?? const <ActivityItem>[];
    return YmScaffold(
      title: l.t('activity'),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(activityProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl),
          children: [
            if (async.isLoading && !async.hasValue)
              for (var i = 0; i < 4; i++) const YmSkeleton(height: 64)
            else if (async.hasError && !async.hasValue)
              YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(activityProvider))
            else if (items.isEmpty)
              YmEmpty(l.t('noActivity'), subtitle: l.t('noActivitySub'), icon: Icons.history_rounded)
            else
              YmSection(children: [
                for (final a in items)
                  YmRow(
                    leading: YmLeadingIcon(a.kind == 'sos' ? Icons.sos_outlined : Icons.build_outlined, size: 40,
                        color: a.kind == 'sos' ? YmColors.sos : null),
                    title: a.problems.map(l.problemName).join(', '),
                    subtitle: '${l.date(a.at)} · ${a.kind == 'sos' ? l.t('sosst_${a.status}') : l.t('st_${a.status}')}',
                    value: a.price != null ? '${a.price} ₼' : null,
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}
