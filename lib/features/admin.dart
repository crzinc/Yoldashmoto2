import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/backend.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'chat.dart' show ChatList, supportInboxProvider;
import 'garage_history_profile.dart' show endSession;
import 'marketplace.dart' show fmtPrice;

/// Admin panel (§10 MVP): dashboard, verification queue, users,
/// listings moderation, complaints, settings. Every write is enforced by
/// RLS (`is_admin()`) and logged to admin_logs.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});
  @override
  ConsumerState<AdminScreen> createState() => _AdminState();
}

class _AdminState extends ConsumerState<AdminScreen> {
  String tab = 'dash';

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final tabs = ['dash', 'support', 'pages', 'users', 'listings', 'complaints', 'settings'];
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('adminPanel')),
        // Opened from the admin entrance there is nothing to pop back to.
        leading: context.canPop() ? null : IconButton(icon: const Icon(Icons.map_outlined), tooltip: l.t('toApp'), onPressed: () => context.go('/map')),
        actions: [
          IconButton(icon: const Icon(Icons.logout_rounded), tooltip: l.t('logout'), onPressed: () async {
            final ok = await ymConfirm(context, title: l.t('logoutQ'), confirm: l.t('logout'), cancel: l.t('cancel'));
            if (ok) await endSession(ref);
          }),
        ],
      ),
      body: Column(children: [
        YmChipBar(chips: [
          for (final t in tabs) YmChip(label: l.t('adm_$t'), selected: tab == t, onTap: () => setState(() => tab = t)),
        ]),
        const SizedBox(height: YmSpace.sm),
        Expanded(
          child: switch (tab) {
            'support' => RefreshIndicator(
                onRefresh: () async => ref.invalidate(supportInboxProvider),
                child: ChatList(provider: supportInboxProvider, empty: l.t('noSupportChats'), support: true),
              ),
            'pages' => const _Pages(),
            'users' => const _Users(),
            'listings' => const _Listings(),
            'complaints' => const _Complaints(),
            'settings' => const _Settings(),
            _ => const _Dashboard(),
          },
        ),
      ]),
    );
  }
}

/// FutureBuilder with refresh + standard states.
class _Loader<T> extends ConsumerStatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  const _Loader({super.key, required this.load, required this.builder});
  @override
  ConsumerState<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends ConsumerState<_Loader<T>> {
  late Future<T> f = widget.load();
  void reload() => setState(() => f = widget.load());
  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return FutureBuilder<T>(
      future: f,
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: YmSpinner());
        if (snap.hasError) {
          return Center(child: YmEmpty(l.t('errLoad'), subtitle: isMissingRpc(snap.error!) ? l.t('errSchema') : null, icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: reload));
        }
        return RefreshIndicator(onRefresh: () async => reload(), child: widget.builder(ctx, snap.data as T, reload));
      },
    );
  }
}

EdgeInsets get _pad => const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xxl);

class _Dashboard extends ConsumerWidget {
  const _Dashboard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return _Loader<Map<String, int>>(
      load: Repo.adminStats,
      builder: (ctx, s, _) => ListView(padding: _pad, children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: YmSpace.md,
          crossAxisSpacing: YmSpace.md,
          childAspectRatio: 1.6,
          children: [
            for (final k in ['users', 'sos24', 'orders24', 'online', 'paying', 'trial', 'payIssue', 'vip', 'sales30', 'refunds30', 'complaints'])
              Container(
                padding: const EdgeInsets.all(YmSpace.lg),
                decoration: BoxDecoration(color: context.ym.raised, borderRadius: BorderRadius.circular(YmRadii.lg)),
                child: YmStat('${s[k] ?? 0}', l.t('stat_$k'),
                    color: (k == 'payIssue' || k == 'refunds30' || k == 'complaints') && (s[k] ?? 0) > 0 ? YmColors.accent : null),
              ),
          ],
        ),
      ]),
    );
  }
}

/// Mechanic / tow pages. They open by themselves with a Google Play
/// subscription; admins only suspend (and restore) after the fact.
class _Pages extends ConsumerWidget {
  const _Pages();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return _Loader<List<Map<String, dynamic>>>(
      load: Repo.adminPages,
      builder: (ctx, pages, reload) {
        if (pages.isEmpty) return ListView(children: [YmEmpty(l.t('noPages'), icon: Icons.storefront_outlined)]);
        Widget row(Map<String, dynamic> e) {
          final sub = e['sub'] as Map<String, dynamic>?;
          final until = DateTime.tryParse('${sub?['paid_until'] ?? ''}')?.toLocal();
          final suspended = e['suspended'] == true;
          return YmRow(
            leading: YmLeadingIcon(e['kind'] == 'mechanic' ? Icons.build_outlined : Icons.local_shipping_outlined, size: 40),
            title: '${e['name'] ?? '—'}',
            subtitle: [
              fmtPhone(e['phone'] as String?),
              sub == null ? l.t('noSub') : l.t(sub['trial'] == true && sub['status'] == 'active' ? 'billSt_trial' : 'billSt_${sub['status']}'),
              if (until != null) l.day(until),
              if (sub?['test'] == true) 'test',
              if (e['top'] == true) 'TOP',
            ].where((x) => x.isNotEmpty).join(' · '),
            trailing: suspended ? YmBadge(l.t('blocked'), tone: YmTone.danger) : null,
            onTap: () async {
              final ok = await ymConfirm(ctx,
                  title: suspended ? l.t('restorePage') : l.t('suspendPage'),
                  body: '${e['name'] ?? ''}',
                  confirm: suspended ? l.t('restorePage') : l.t('suspendPage'),
                  cancel: l.t('cancel'),
                  destructive: !suspended);
              if (!ok) return;
              await Repo.setPageSuspended(e['kind'] as String, e['id'] as String, e['owner'] as String, !suspended);
              HapticFeedback.mediumImpact();
              reload();
            },
          );
        }

        final mechs = pages.where((e) => e['kind'] == 'mechanic').toList();
        final tows = pages.where((e) => e['kind'] == 'tow').toList();
        return ListView(padding: _pad, children: [
          if (mechs.isNotEmpty) YmSection(title: l.t('mechanics'), children: [for (final e in mechs) row(e)]),
          if (tows.isNotEmpty) YmSection(title: l.t('tow'), children: [for (final e in tows) row(e)]),
        ]);
      },
    );
  }
}

class _Users extends ConsumerStatefulWidget {
  const _Users();
  @override
  ConsumerState<_Users> createState() => _UsersState();
}

class _UsersState extends ConsumerState<_Users> {
  String q = '';
  Key k = UniqueKey();
  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(YmSpace.page, 0, YmSpace.page, YmSpace.sm),
        child: TextField(
          decoration: InputDecoration(hintText: l.t('searchUsers'), prefixIcon: const Icon(Icons.search_rounded, size: 20)),
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => setState(() {
            q = v;
            k = UniqueKey();
          }),
        ),
      ),
      Expanded(
        child: _Loader<List<AppUser>>(
          key: k,
          load: () => Repo.users(q),
          builder: (ctx, users, reload) => users.isEmpty
              ? ListView(children: [YmEmpty(l.t('nothingFound'), icon: Icons.person_search_outlined)])
              : ListView(padding: _pad, children: [
                  YmSection(children: [
                    for (final u in users)
                      YmRow(
                        leading: YmAvatar(u.name, radius: 18),
                        title: u.name,
                        subtitle: [
                          if (u.username.isNotEmpty) '@${u.username}',
                          if (u.phone.isNotEmpty) fmtPhone(u.phone),
                          l.t('role_${u.role}'),
                          if (u.isAdmin) l.t('admin'),
                        ].join(' · '),
                        trailing: u.blocked ? YmBadge(l.t('blocked'), tone: YmTone.danger) : null,
                        onTap: u.isAdmin ? null : () => _userActions(ctx, l, u, reload),
                      ),
                  ]),
                ]),
        ),
      ),
    ]);
  }

  void _userActions(BuildContext context, L10n l, AppUser u, VoidCallback reload) {
    showYmSheet(
      context,
      YmSheetBody(children: [
        Text(u.name, style: context.text.headlineSmall),
        if (u.username.isNotEmpty) Text('@${u.username}', style: TextStyle(color: context.muted)),
        YmBtn(l.t('resetPasswordAdm'), block: true, kind: YmBtnKind.ghost, onTap: () async {
          Navigator.pop(context);
          // 8 chars from an unambiguous alphabet; shown once to the admin.
          const abc = 'abcdefghjkmnpqrstuvwxyz23456789';
          final rnd = Random.secure();
          final temp = List.generate(8, (_) => abc[rnd.nextInt(abc.length)]).join();
          final ok = await Backend.adminResetPassword(u.id, temp);
          if (!context.mounted) return;
          if (!ok) return ymToast(context, l.t('errGeneric'));
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(l.t('resetPasswordAdm')),
              content: SelectableText(l.f('tempPasswordSet', {'p': temp})),
              actions: [
                TextButton(
                  onPressed: () => Clipboard.setData(ClipboardData(text: temp)),
                  child: Text(l.t('copy')),
                ),
                TextButton(onPressed: () => Navigator.pop(c), child: Text(l.t('ok'))),
              ],
            ),
          );
        }),
        YmBtn(u.blocked ? l.t('unblock') : l.t('block'), block: true, kind: u.blocked ? YmBtnKind.ghost : YmBtnKind.sos, onTap: () async {
          Navigator.pop(context);
          final ok = await ymConfirm(context,
              title: u.blocked ? l.t('unblock') : l.t('block'),
              body: u.name,
              confirm: u.blocked ? l.t('unblock') : l.t('block'),
              cancel: l.t('cancel'),
              destructive: !u.blocked);
          if (!ok) return;
          await Repo.setBlocked(u.id, !u.blocked);
          reload();
        }),
      ]),
    );
  }
}

class _Listings extends ConsumerWidget {
  const _Listings();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return _Loader<List<Listing>>(
      load: Repo.adminListings,
      builder: (ctx, list, reload) => ListView(padding: _pad, children: [
        YmSection(children: [
          for (final e in list)
            YmRow(
              title: e.title,
              subtitle: [if (e.blocked) l.t('listingRemoved'), fmtPrice(e.priceAzn), e.city, if (e.vip) 'VIP → ${l.day(e.vipUntil!)}', if (e.inspected) l.t('inspected')].join(' · '),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (v) async {
                  if (v == 'delete' &&
                      !await ymConfirm(ctx,
                          title: l.t('deleteListingQ'), body: e.title, confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true)) {
                    return;
                  }
                  final err = await switch (v) {
                    'remove' => Repo.moderateListing(e.id, blocked: !e.blocked),
                    'vip' => Repo.moderateListing(e.id, vip: !e.vip),
                    'delete' => Repo.adminDeleteListing(e.id),
                    _ => Repo.moderateListing(e.id, inspected: !e.inspected),
                  };
                  if (!ctx.mounted) return;
                  ymToast(ctx, err == null ? l.t('saved') : '${l.t('errGeneric')}\n$err');
                  ref.invalidate(listingsProvider);
                  reload();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'insp', child: Text(e.inspected ? l.t('unmarkInspected') : l.t('markInspected'))),
                  PopupMenuItem(value: 'vip', child: Text(e.vip ? l.t('unmarkVip') : l.t('markVip'))),
                  PopupMenuItem(
                    value: 'remove',
                    child: e.blocked
                        ? Text(l.t('restoreListing'))
                        : Text(l.t('removeListing'), style: const TextStyle(color: YmColors.sos)),
                  ),
                  PopupMenuItem(value: 'delete', child: Text(l.t('deleteForever'), style: const TextStyle(color: YmColors.sos))),
                ],
              ),
            ),
        ]),
      ]),
    );
  }
}

class _Complaints extends ConsumerWidget {
  const _Complaints();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return _Loader<List<Complaint>>(
      load: Repo.complaints,
      builder: (ctx, list, reload) => list.isEmpty
          ? ListView(children: [YmEmpty(l.t('noComplaints'), icon: Icons.task_alt_rounded)])
          : ListView(padding: _pad, children: [
              YmSection(children: [
                for (final c in list)
                  YmRow(
                    title: c.text,
                    subtitle: '${c.refType} · ${l.ago(c.at)}',
                    // Forum: ref = post id, or "post/reply" for an answer.
                    onTap: c.refType.startsWith('forum_')
                        ? () => context.push('/forum/${c.refId.split('/').first}')
                        : c.refType == 'part'
                            ? () => context.push('/part/${c.refId}')
                            : c.refType == 'user'
                                ? () => context.push('/u/${c.refId}')
                                : null,
                    trailing: TextButton(
                      onPressed: () async {
                        await Repo.resolveComplaint(c.id);
                        reload();
                      },
                      child: Text(l.t('resolve')),
                    ),
                  ),
              ]),
            ]),
    );
  }
}

class _Settings extends ConsumerStatefulWidget {
  const _Settings();
  @override
  ConsumerState<_Settings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<_Settings> {
  final g = TextEditingController();
  final speed = TextEditingController();
  final countdown = TextEditingController();
  final timeout = TextEditingController();
  bool loaded = false, saving = false, free = false, freeBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final crash = await Repo.appSetting('crash');
    final match = await Repo.appSetting('matching');
    final fm = await Repo.appSetting('free_mode');
    if (!mounted) return;
    setState(() {
      free = fm['on'] == true;
      g.text = '${crash['g'] ?? 3.5}';
      speed.text = '${crash['speed_kmh'] ?? 15}';
      countdown.text = '${crash['countdown_sec'] ?? 15}';
      timeout.text = '${match['timeout_sec'] ?? 60}';
      loaded = true;
    });
  }

  @override
  void dispose() {
    for (final c in [g, speed, countdown, timeout]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    setState(() => saving = true);
    final ok1 = await Repo.saveAppSetting('crash', {
      'g': double.tryParse(g.text) ?? 3.5,
      'speed_kmh': double.tryParse(speed.text) ?? 15,
      'countdown_sec': int.tryParse(countdown.text) ?? 15,
      'cooldown_sec': 120,
    });
    final ok2 = await Repo.saveAppSetting('matching', {
      'mode': 'broadcast',
      'timeout_sec': int.tryParse(timeout.text) ?? 60,
      'widen_km': 10,
    });
    if (!mounted) return;
    setState(() => saving = false);
    ymToast(context, ok1 && ok2 ? l.t('saved') : l.t('errGeneric'));
  }

  // Applies at once on the server: pages open / hide for every owner.
  Future<void> _setFree(bool v) async {
    final l = ref.read(l10nProvider);
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.t(v ? 'freeOnQ' : 'freeOffQ')),
        content: Text(l.t(v ? 'freeOnBody' : 'freeOffBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.t('confirm'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => freeBusy = true);
    final ok = await Repo.saveAppSetting('free_mode', {'on': v});
    if (!mounted) return;
    setState(() {
      freeBusy = false;
      if (ok) free = v;
    });
    ref.invalidate(freeModeProvider);
    ymToast(context, ok ? l.t('saved') : l.t('errGeneric'));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    if (!loaded) return const Center(child: YmSpinner());
    final num = [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))];
    return ListView(padding: _pad, children: [
      YmCaption(l.t('freeMode')),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.t('freeModeSwitch')),
        subtitle: Text(l.t(free ? 'freeModeOnSub' : 'freeModeOffSub')),
        value: free,
        onChanged: freeBusy || !hasSupabase ? null : _setFree,
      ),
      YmCaption(l.t('crashDetection')),
      YmField(label: l.t('setG'), hint: '3.5', ctrl: g, keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: num),
      const SizedBox(height: YmSpace.md),
      YmField(label: l.t('setSpeed'), hint: '15', ctrl: speed, keyboard: TextInputType.number, formatters: num),
      const SizedBox(height: YmSpace.md),
      YmField(label: l.t('setCountdown'), hint: '15', ctrl: countdown, keyboard: TextInputType.number, formatters: num),
      YmCaption(l.t('matching')),
      YmField(label: l.t('setTimeout'), hint: '60', ctrl: timeout, keyboard: TextInputType.number, formatters: num),
      const SizedBox(height: YmSpace.xl),
      FilledButton(onPressed: saving || !hasSupabase ? null : _save, child: saving ? const YmSpinner() : Text(l.t('save'))),
    ]);
  }
}
