import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import '../core/backend.dart';
import '../core/geo.dart';
import '../core/l10n.dart';
import '../core/map_view.dart';
import '../core/notify.dart';
import '../core/services.dart';
import '../core/social.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

// ───────────────────────── Friends ─────────────────────────

final friendsProvider = FutureProvider.autoDispose<List<Friend>>((ref) => SocialRepo.friends());

class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l = ref.read(l10nProvider);
    final v = await ymPrompt(context,
        title: l.t('socAddFriend'), hint: l.t('socUsernameHint'), confirm: l.t('socSendRequest'), cancel: l.t('cancel'));
    if (v == null || v.trim().isEmpty) return;
    try {
      final r = await SocialRepo.request(v);
      if (!context.mounted) return;
      ymToast(context, l.t('socReq_$r'));
      ref.invalidate(friendsProvider);
      if (r == 'accepted') ref.read(socialProvider.notifier).setHasFriends(true);
    } catch (e) {
      if (context.mounted) ymToast(context, l.t(errorCode(e)));
    }
  }

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (context.mounted) ymToast(context, ref.read(l10nProvider).t(errorCode(e)));
    }
    ref.invalidate(friendsProvider);
    unawaited(ref.read(socialProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(friendsProvider);
    final social = ref.watch(socialProvider);
    final live = {for (final f in ref.watch(friendsLiveProvider).valueOrNull ?? const <LiveRider>[]) f.id: f};
    final me = ref.watch(profileUsernameProvider);
    final all = async.valueOrNull ?? const <Friend>[];
    final incoming = all.where((f) => f.state == FriendState.incoming).toList();
    final friends = all.where((f) => f.state == FriendState.friend).toList();
    final outgoing = all.where((f) => f.state == FriendState.outgoing).toList();

    return YmScaffold(
      title: l.t('socFriends'),
      actions: [IconButton(icon: const Icon(Icons.person_add_alt_1_rounded), tooltip: l.t('socAddFriend'), onPressed: () => _add(context, ref))],
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(friendsProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl),
          children: [
            Text(l.t('socFriendsInfo'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
            YmSection(footer: l.t(social.sharing ? 'socSharingOnSub' : 'socSharingOffSub'), children: [
              YmSwitchRow(
                icon: social.sharing ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                title: l.t('socSharing'),
                value: social.sharing,
                onChanged: (v) => _act(context, ref, () => ref.read(socialProvider.notifier).setSharing(v)),
              ),
            ]),
            if (me.isNotEmpty)
              YmSection(children: [
                YmRow(
                  icon: Icons.alternate_email_rounded,
                  title: l.f('socMyUsername', {'u': me}),
                  subtitle: l.t('socMyUsernameSub'),
                  trailing: const Icon(Icons.ios_share_rounded),
                  onTap: () => Share.share(l.f('socInviteText', {'u': me})),
                ),
              ]),
            if (async.isLoading && !async.hasValue) const Padding(padding: EdgeInsets.all(32), child: Center(child: YmSpinner())),
            if (incoming.isNotEmpty)
              YmSection(title: l.t('socIncoming'), children: [
                for (final f in incoming)
                  YmRow(
                    leading: _Avatar(f.name, url: f.photoUrl),
                    title: f.name,
                    subtitle: f.username != null ? '@${f.username}' : null,
                    onTap: () => context.push('/u/${f.id}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: l.t('socDecline'),
                        icon: Icon(Icons.close_rounded, color: p.muted),
                        onPressed: () => _act(context, ref, () => SocialRepo.respond(f.id, false)),
                      ),
                      YmBtn(l.t('socAccept'), small: true, kind: YmBtnKind.accent,
                          onTap: () => _act(context, ref, () => SocialRepo.respond(f.id, true))),
                    ]),
                  ),
              ]),
            if (friends.isEmpty && async.hasValue)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: YmEmpty(l.t('socNoFriends'), subtitle: l.t('socNoFriendsSub'), icon: Icons.group_outlined,
                    actionLabel: l.t('socAddFriend'), onAction: () => _add(context, ref)),
              ),
            if (friends.isNotEmpty)
              YmSection(title: l.t('socFriends'), children: [
                for (final f in friends)
                  YmRow(
                    leading: _Avatar(f.name, url: f.photoUrl, online: live[f.id] != null && !live[f.id]!.stale),
                    title: f.name,
                    subtitle: switch (live[f.id]) {
                      null => l.t('socHidden'),
                      final r when r.stale => l.f('socSeen', {'ago': l.ago(r.updatedAt!)}),
                      final r => r.speedKmh >= 5 ? l.f('socRiding', {'kmh': r.speedKmh.round().toString()}) : l.t('socOnline'),
                    },
                    onTap: () => _friendSheet(context, ref, f, live[f.id]),
                  ),
              ]),
            if (outgoing.isNotEmpty)
              YmSection(title: l.t('socOutgoing'), children: [
                for (final f in outgoing)
                  YmRow(
                    leading: _Avatar(f.name, url: f.photoUrl),
                    title: f.name,
                    subtitle: l.t('socWaiting'),
                    trailing: TextButton(
                      onPressed: () => _act(context, ref, () => SocialRepo.remove(f.id)),
                      child: Text(l.t('socCancelReq')),
                    ),
                  ),
              ]),
          ],
        ),
      ),
    );
  }

  Future<void> _friendSheet(BuildContext context, WidgetRef ref, Friend f, LiveRider? r) async {
    final l = ref.read(l10nProvider);
    final remove = await showYmSheet<bool>(
      context,
      Builder(
        builder: (ctx) => YmSheetBody(children: [
          Row(children: [
            _Avatar(f.name, url: f.photoUrl, size: 52, online: r != null && !r.stale),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.name, style: ctx.text.headlineSmall),
                if (f.username != null) Text('@${f.username}', style: TextStyle(color: ctx.ym.muted)),
              ]),
            ),
          ]),
          if (r?.point != null)
            SizedBox(
              height: 200,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: YmMap(
                  center: r!.point!,
                  zoom: 15,
                  interactive: false,
                  markers: [_riderMarker(ctx, r, null)],
                ),
              ),
            ),
          YmBtn(l.t('pfOpen'), kind: YmBtnKind.accent, block: true, icon: Icons.person_rounded, onTap: () {
            Navigator.of(ctx).pop();
            context.push('/u/${f.id}');
          }),
          if (r?.point != null)
            YmBtn(l.t('socRoute'), kind: YmBtnKind.ink, block: true, icon: Icons.directions_rounded,
                onTap: () => openNav(r!.point!)),
          YmBtn(l.t('socRemove'), kind: YmBtnKind.ghost, block: true, onTap: () => Navigator.of(ctx).pop(true)),
        ]),
      ),
    );
    if (remove != true || !context.mounted) return;
    final ok = await ymConfirm(context,
        title: l.f('socRemoveQ', {'name': f.name}), confirm: l.t('socRemove'), cancel: l.t('cancel'), destructive: true);
    if (ok && context.mounted) await _act(context, ref, () => SocialRepo.remove(f.id));
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final String? url;
  final double size;
  final bool online;
  const _Avatar(this.name, {this.url, this.size = 44, this.online = false});
  @override
  Widget build(BuildContext context) => Stack(children: [
        CircleAvatar(
          radius: size / 2,
          backgroundColor: context.ym.accent.withValues(alpha: .2),
          foregroundImage: url == null ? null : CachedNetworkImageProvider(url!, maxWidth: (size * 3).round()),
          child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * .4, color: context.ym.ink)),
        ),
        if (online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * .3,
              height: size * .3,
              decoration: BoxDecoration(color: context.ym.ok, shape: BoxShape.circle, border: Border.all(color: context.ym.surface, width: 2)),
            ),
          ),
      ]);
}

/// Friend / ride member on the map: initial in a yellow disc, grey when the
/// position is old.
class FriendPin extends StatelessWidget {
  final String name;
  final bool stale, warn;
  const FriendPin({super.key, required this.name, this.stale = false, this.warn = false});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: stale ? p.muted : p.accent,
        shape: BoxShape.circle,
        border: Border.all(color: warn ? p.sos : p.ink, width: warn ? 3 : 2),
      ),
      alignment: Alignment.center,
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: stale ? p.surface : p.onAccent)),
    );
  }
}

/// Friends' pins for the main map.
List<YmMarker> friendMarkers(BuildContext context, List<LiveRider> riders, void Function(LiveRider) onTap) =>
    [for (final r in riders) if (r.point != null) _riderMarker(context, r, () => onTap(r))];

YmMarker _riderMarker(BuildContext context, LiveRider r, VoidCallback? onTap, {bool warn = false}) {
  final p = context.ym;
  return YmMarker(
    id: 'f:${r.id}',
    point: r.point!,
    look: 'friend:${r.name}:${r.stale}:$warn',
    pin: FriendPin(name: r.name, stale: r.stale, warn: warn),
    photo: r.photoUrl,
    photoPin: (i) => PhotoPin(image: i, ring: warn ? p.sos : (r.stale ? p.muted : p.accent), dim: r.stale),
    size: const Size(46, 46),
    z: 2,
    onTap: onTap,
  );
}

String _seen(L10n l, LiveRider r) => r.stale
    ? (r.updatedAt == null ? l.t('rideNoSignal') : l.f('socSeen', {'ago': l.ago(r.updatedAt!)}))
    : r.speedKmh >= 5
        ? l.f('socRiding', {'kmh': r.speedKmh.round().toString()})
        : l.t('socOnline');

/// A rider tapped on the map: who it is, their page, the way there.
Future<void> showRiderSheet(BuildContext context, WidgetRef ref, LiveRider r) {
  final l = ref.read(l10nProvider);
  return showYmSheet(
    context,
    Builder(
      builder: (ctx) => YmSheetBody(children: [
        Row(children: [
          _Avatar(r.name, url: r.photoUrl, size: 60, online: !r.stale),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, style: ctx.text.headlineSmall),
              Text([if (r.username != null) '@${r.username}', _seen(l, r)].join(' · '), style: TextStyle(color: ctx.ym.muted)),
            ]),
          ),
        ]),
        YmBtn(l.t('pfOpen'), kind: YmBtnKind.accent, block: true, icon: Icons.person_rounded, onTap: () {
          Navigator.of(ctx).pop();
          context.push('/u/${r.id}');
        }),
        if (r.point != null)
          YmBtn(l.t('socRoute'), kind: YmBtnKind.ghost, block: true, icon: Icons.directions_rounded, onTap: () => openNav(r.point!)),
      ]),
    ),
  );
}

// ───────────────────────── Group ride ─────────────────────────

/// A member counts as fallen behind 2 km from me, or silent for 3 minutes.
const _behindKm = 2.0;

class RideScreen extends ConsumerStatefulWidget {
  const RideScreen({super.key});
  @override
  ConsumerState<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends ConsumerState<RideScreen> {
  final ctl = YmMapController();
  bool busy = false, _fitted = false;
  final _warned = <String>{};

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(socialProvider.notifier).refresh());
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
      await ref.read(socialProvider.notifier).refresh();
      ref.read(socialProvider.notifier).pingNow();
      ref.invalidate(rideLiveProvider);
    } catch (e) {
      if (mounted) ymToast(context, ref.read(l10nProvider).t(errorCode(e)));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _create() async {
    final l = ref.read(l10nProvider);
    final name = await ymPrompt(context, title: l.t('rideNew'), hint: l.t('rideNameHint'), confirm: l.t('rideStart'), cancel: l.t('cancel'));
    if (name == null || name.trim().isEmpty) return;
    await _run(() => SocialRepo.createRide(name.trim()));
  }

  Future<void> _join() async {
    final l = ref.read(l10nProvider);
    final code = await ymPrompt(context, title: l.t('rideJoin'), hint: 'A1B2C3', confirm: l.t('rideJoinBtn'), cancel: l.t('cancel'));
    if (code == null || code.trim().isEmpty) return;
    await _run(() async {
      if (!await SocialRepo.joinRide(code)) throw StateError('rideNotFound');
    });
  }

  Future<void> _leave(Ride r) async {
    final l = ref.read(l10nProvider);
    final mine = r.owner == myUid;
    final ok = await ymConfirm(context,
        title: l.t(mine ? 'rideEndQ' : 'rideLeaveQ'), confirm: l.t(mine ? 'rideEnd' : 'rideLeave'), cancel: l.t('cancel'), destructive: true);
    if (!ok) return;
    await _run(SocialRepo.leaveRide);
    _warned.clear();
  }

  /// One local alert per member who falls behind; cleared when they catch up.
  void _checkBehind(List<LiveRider> members, LatLng? me) {
    final l = ref.read(l10nProvider);
    for (final m in members) {
      if (m.id == myUid) continue;
      final behind = m.stale || (me != null && m.point != null && kmBetween(me, m.point!) > _behindKm);
      if (behind && _warned.add(m.id)) {
        unawaited(loudPush(ref, l.f('rideBehindTitle', {'name': m.name}), l.t(m.stale ? 'rideSilentBody' : 'rideBehindBody'), route: '/ride'));
      } else if (!behind) {
        _warned.remove(m.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final ride = ref.watch(socialProvider.select((s) => s.ride));
    final me = ref.watch(locationProvider);

    if (ride == null) {
      return YmScaffold(
        title: l.t('rideTitle'),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.lg, YmSpace.page, YmSpace.xl),
          children: [
            const YmLeadingIcon.emoji('🏍️'),
            const SizedBox(height: 12),
            Text(l.t('rideIntroTitle'), style: context.text.headlineSmall),
            const SizedBox(height: 6),
            Text(l.t('rideIntro'), style: TextStyle(color: p.muted, height: 1.4)),
            const SizedBox(height: 24),
            YmBtn(l.t('rideNew'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: busy ? null : _create),
            const SizedBox(height: 10),
            YmBtn(l.t('rideJoin'), kind: YmBtnKind.ghost, block: true, onTap: busy ? null : _join),
          ],
        ),
      );
    }

    final members = ref.watch(rideLiveProvider).valueOrNull ?? const <LiveRider>[];
    ref.listen<AsyncValue<List<LiveRider>>>(rideLiveProvider, (_, next) {
      final list = next.valueOrNull;
      if (list == null) return;
      _checkBehind(list, ref.read(locationProvider));
      if (!_fitted) {
        final pts = [for (final m in list) ?m.point];
        if (pts.isNotEmpty) {
          _fitted = true;
          ctl.move(pts.first, 13);
        }
      }
    });
    final others = members.where((m) => m.id != myUid).toList();

    return YmScaffold(
      title: ride.name,
      body: Column(children: [
        Expanded(
          flex: 5,
          child: YmMap(
            controller: ctl,
            center: me ?? bakuCenter,
            zoom: 13,
            markers: [
              for (final m in others)
                if (m.point != null)
                  _riderMarker(context, m, () => showRiderSheet(context, ref, m), warn: _warned.contains(m.id)),
              if (me != null) YmMarker(id: 'me', point: me, look: 'me', pin: const MePuck(), size: const Size(44, 44), z: 5),
            ],
          ),
        ),
        Expanded(
          flex: 4,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.md, YmSpace.page, YmSpace.xl),
            children: [
              YmCard(children: [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.t('rideCode'), style: TextStyle(color: p.muted, fontSize: 12.5)),
                      Text(ride.code, style: context.text.headlineMedium?.copyWith(letterSpacing: 4, fontWeight: FontWeight.w900)),
                    ]),
                  ),
                  IconButton(
                    tooltip: l.t('copy'),
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: ride.code));
                      ymToast(context, l.t('copied'));
                    },
                  ),
                  YmBtn(l.t('rideInvite'), small: true, kind: YmBtnKind.accent, icon: Icons.ios_share_rounded,
                      onTap: () => Share.share(l.f('rideInviteText', {'name': ride.name, 'code': ride.code}))),
                ]),
              ]),
              YmSection(title: l.n('rideMembers', members.length), children: [
                if (others.isEmpty) YmRow(icon: Icons.hourglass_empty_rounded, title: l.t('rideNobody')),
                for (final m in others)
                  YmRow(
                    leading: m.photoUrl == null
                        ? FriendPin(name: m.name, stale: m.stale, warn: _warned.contains(m.id))
                        : _Avatar(m.name, url: m.photoUrl, online: !m.stale),
                    title: m.name,
                    subtitle: [
                      if (m.point != null && me != null) fmtKm(kmBetween(me, m.point!)),
                      if (m.stale) m.updatedAt == null ? l.t('rideNoSignal') : l.f('socSeen', {'ago': l.ago(m.updatedAt!)}),
                      if (!m.stale && m.speedKmh >= 5) '${m.speedKmh.round()} km/h',
                      if (_warned.contains(m.id)) l.t('rideBehind'),
                    ].join(' · '),
                    onTap: m.point == null ? null : () => ctl.move(m.point!, 16),
                  ),
              ]),
              YmBtn(l.t(ride.owner == myUid ? 'rideEnd' : 'rideLeave'), kind: YmBtnKind.ghost, block: true, busy: busy,
                  onTap: busy ? null : () => _leave(ride)),
            ],
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── Live-location link ─────────────────────────

Future<void> showLiveLinkSheet(BuildContext context) => showYmSheet(context, const _LiveLinkSheet());

class _LiveLinkSheet extends ConsumerStatefulWidget {
  const _LiveLinkSheet();
  @override
  ConsumerState<_LiveLinkSheet> createState() => _LiveLinkState();
}

class _LiveLinkState extends ConsumerState<_LiveLinkSheet> {
  int hours = 2;
  bool busy = false;

  Future<void> _start() async {
    final l = ref.read(l10nProvider);
    setState(() => busy = true);
    try {
      final link = await SocialRepo.createLink(hours);
      ref.read(socialProvider.notifier)
        ..setLink(link)
        ..pingNow();
      if (mounted) setState(() => busy = false);
      // The link is live even if the share sheet fails; "send again" is there.
      unawaited(Share.share(l.f('liveLinkText', {'url': link.url})).catchError((_) => const ShareResult('', ShareResultStatus.unavailable)));
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    }
    if (mounted && busy) setState(() => busy = false);
  }

  Future<void> _stop() async {
    setState(() => busy = true);
    try {
      await SocialRepo.stopLink();
      ref.read(socialProvider.notifier).setLink(null);
    } catch (_) {}
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final link = ref.watch(socialProvider.select((s) => s.link));
    final on = link?.active ?? false;
    return YmSheetBody(children: [
      Text(l.t('liveLinkTitle'), style: context.text.headlineSmall),
      Text(l.t('liveLinkInfo'), style: TextStyle(color: p.muted, height: 1.4)),
      if (on) ...[
        YmNotice(l.f('liveLinkActive', {'time': TimeOfDay.fromDateTime(link!.expiresAt).format(context)}), tone: YmTone.success, icon: Icons.sensors_rounded),
        YmBtn(l.t('liveLinkShare'), kind: YmBtnKind.accent, block: true, icon: Icons.ios_share_rounded,
            onTap: () => Share.share(l.f('liveLinkText', {'url': link.url}))),
        YmBtn(l.t('liveLinkStop'), kind: YmBtnKind.ghost, block: true, busy: busy, onTap: busy ? null : _stop),
      ] else ...[
        YmLbl(l.t('liveLinkHow')),
        YmSegmented<int>(
          value: hours,
          onChanged: (v) => setState(() => hours = v),
          options: [for (final h in const [1, 2, 8, 24]) (h, l.n('hoursN', h))],
        ),
        YmBtn(l.t('liveLinkStart'), kind: YmBtnKind.accent, block: true, busy: busy, icon: Icons.sensors_rounded,
            onTap: busy ? null : _start),
      ],
    ]);
  }
}

/// "Friends & rides" row group for the profile.
class SocialSection extends ConsumerWidget {
  const SocialSection({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final s = ref.watch(socialProvider);
    return YmSection(title: l.t('socSection'), children: [
      YmRow(icon: Icons.group_rounded, title: l.t('socFriends'), value: s.sharing ? null : l.t('socGhost'), onTap: () => context.push('/friends')),
      YmRow(icon: Icons.route_rounded, title: l.t('rideTitle'), value: s.ride?.name, onTap: () => context.push('/ride')),
      YmRow(
        icon: Icons.sensors_rounded,
        title: l.t('liveLinkTitle'),
        value: (s.link?.active ?? false) ? l.t('liveLinkOn') : null,
        onTap: () => showLiveLinkSheet(context),
      ),
    ]);
  }
}
