import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../core/art.dart';
import '../core/backend.dart';
import '../core/config.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/photos.dart';
import '../core/pickers.dart';
import '../core/prefs.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/social.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'chat.dart' show ReportBlockMenu, confirmBlockUser;
import 'garage_history_profile.dart' show endSession, roleEmoji, showBikeSheet, showMyDataSheet;
import 'marketplace.dart' show fmtPrice, isMyListing, listingColor, listingKind, showListingForm, showListingSheet;
import 'moto_picker.dart';
import 'parts.dart' show PartSheet, addPart, partIcon;

// ───────────────────────── Shared pieces ─────────────────────────

/// Photo, counters, name and bio: the top of a person's page.
class ProfileHead extends StatelessWidget {
  final String name;
  final String? username, photoUrl, bio, extra;
  final UserRole role;
  final List<(String, String, VoidCallback?)> stats;
  final VoidCallback? onPhoto;
  final List<Widget> actions;
  const ProfileHead({
    super.key,
    required this.name,
    this.username,
    this.photoUrl,
    this.bio,
    this.extra,
    required this.role,
    required this.stats,
    this.onPhoto,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Semantics(
          button: true,
          child: GestureDetector(
            onTap: onPhoto ?? (photoUrl == null ? null : () => showPhotoViewer(context, [photoUrl!])),
            child: Stack(children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.accent, width: 2.5)),
                child: YmAvatar(name, radius: 40, url: photoUrl),
              ),
              if (onPhoto != null)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle, border: Border.all(color: p.bg, width: 2)),
                    child: Icon(photoUrl == null ? Icons.add_rounded : Icons.photo_camera_rounded, size: 15, color: p.onAccent),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        for (final (value, label, onTap) in stats)
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  Text(value, style: ymDisplay(context, 22)),
                  const SizedBox(height: 2),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
                ]),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Text(name, style: context.text.titleLarge),
      Text(
        [if (username?.isNotEmpty == true) '@$username', '${roleEmoji[role]} ${L10nScope.of(context, 'role_${role.name}_t')}'].join(' · '),
        style: TextStyle(fontSize: 13.5, color: p.muted, fontWeight: FontWeight.w600),
      ),
      if (extra?.isNotEmpty == true) Text(extra!, style: TextStyle(fontSize: 13, color: p.muted)),
      if (bio?.isNotEmpty == true) Padding(padding: const EdgeInsets.only(top: 6), child: Text(bio!, style: const TextStyle(height: 1.35))),
      if (actions.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: actions[i]),
            ],
          ]),
        ),
    ]);
  }
}

/// Translations for widgets that are not consumers.
class L10nScope {
  static String of(BuildContext context, String key) =>
      ProviderScope.containerOf(context, listen: false).read(l10nProvider).t(key);
}

/// Motorcycles as round photos with the name under them.
class BikeCircles extends StatelessWidget {
  final List<Bike> bikes;
  final void Function(Bike) onTap;
  final VoidCallback? onAdd;
  final String addLabel;
  const BikeCircles({super.key, required this.bikes, required this.onTap, this.onAdd, this.addLabel = ''});

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    Widget item(Widget inner, String label, VoidCallback onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 84,
            child: Column(children: [
              Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.line, width: 2)),
                child: ClipOval(child: ColoredBox(color: p.soft, child: inner)),
              ),
              const SizedBox(height: 5),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    return SizedBox(
      height: 96,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final b in bikes)
          item(
            b.photoUrl == null
                ? Center(child: Icon(Icons.two_wheeler_rounded, size: 30, color: p.muted))
                : YmNetImage(b.photoUrl!, fit: BoxFit.cover, width: 63, height: 63),
            b.title,
            () => onTap(b),
          ),
        if (onAdd != null) item(Center(child: Icon(Icons.add_rounded, size: 28, color: p.ink)), addLabel, onAdd!),
      ]),
    );
  }
}

class GridTileData {
  final String? url, label, pill;
  final Widget? fallback;
  final bool dim, many;
  final VoidCallback onTap;
  const GridTileData({this.url, this.label, this.pill, this.fallback, this.dim = false, this.many = false, required this.onTap});
}

/// Three square photos per row, the price on the photo.
class SquareGrid extends StatelessWidget {
  final List<GridTileData> tiles;
  const SquareGrid(this.tiles, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 3,
      crossAxisSpacing: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        for (final t in tiles)
          Semantics(
            button: true,
            label: t.label,
            child: GestureDetector(
              onTap: t.onTap,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: ColoredBox(
                  color: p.soft,
                  child: Stack(fit: StackFit.expand, children: [
                    Opacity(
                      opacity: t.dim ? .45 : 1,
                      child: t.url == null
                          ? Center(child: t.fallback)
                          : YmNetImage(t.url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: t.fallback ?? const Icon(Icons.broken_image_outlined))),
                    ),
                    if (t.label != null) Positioned(left: 0, right: 0, bottom: 0, child: PhotoCaption(t.label!, size: 14)),
                    if (t.pill != null) Positioned(left: 5, top: 5, child: YmStatusPill(t.pill!, kind: YmPillKind.busy)),
                    if (t.many) const Positioned(right: 5, top: 5, child: Icon(Icons.collections_rounded, size: 16, color: Colors.white, shadows: [Shadow(blurRadius: 4)])),
                  ]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

GridTileData _addTile(BuildContext context, String label, VoidCallback onTap) => GridTileData(
      onTap: onTap,
      fallback: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.add_rounded, size: 30, color: context.ym.ink),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.ym.ink)),
        ),
      ]),
    );

GridTileData _listingTile(BuildContext context, Listing e) => GridTileData(
      url: e.photos.firstOrNull,
      label: fmtPrice(e.priceAzn),
      pill: e.vip ? 'VIP' : null,
      many: e.photos.length > 1,
      fallback: BikeArt(kind: listingKind(e), color: listingColor(e)),
      onTap: () => showListingSheet(context, e.id),
    );

GridTileData _partTile(BuildContext context, L10n l, Part e) => GridTileData(
      url: e.photos.firstOrNull,
      label: fmtPrice(e.priceAzn),
      pill: e.blocked ? l.t('partHidden') : (e.inStock ? null : l.t('partSold')),
      dim: !e.inStock,
      many: e.photos.length > 1,
      fallback: Icon(partIcon(e.category), size: 34, color: context.ym.muted),
      onTap: () => showYmSheet(context, PartSheet(e: e)),
    );

/// Photos / listings / parts, switched by icons like on Instagram.
class ProfileTabs extends StatelessWidget {
  final List<(IconData, String, int)> tabs;
  final int value;
  final ValueChanged<int> onChanged;
  const ProfileTabs({super.key, required this.tabs, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Row(children: [
      for (final (i, (icon, label, n)) in tabs.indexed)
        Expanded(
          child: Semantics(
            selected: i == value,
            button: true,
            child: InkWell(
              onTap: () => onChanged(i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == value ? p.ink : p.line, width: i == value ? 2.5 : 1))),
                child: Column(children: [
                  Icon(icon, size: 22, color: i == value ? p.ink : p.muted),
                  const SizedBox(height: 3),
                  Text(n == 0 ? label : '$label · $n',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: i == value ? p.ink : p.muted)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

// ───────────────────────── My page ─────────────────────────

/// Top of the profile tab: header, motorcycles, photo grids.
class MyProfilePage extends ConsumerStatefulWidget {
  const MyProfilePage({super.key});
  @override
  ConsumerState<MyProfilePage> createState() => _MyProfileState();
}

class _MyProfileState extends ConsumerState<MyProfilePage> {
  int? tab;
  bool busy = false;

  Future<void> _avatar() async {
    final urls = await pickAndUpload(context, ref.read(l10nProvider), 'avatars', max: 1);
    if (urls.isEmpty || !mounted) return;
    await _saveAvatar(urls.first);
  }

  Future<void> _saveAvatar(String url) async {
    final ok = await Backend.updateProfile({'photo_url': url});
    if (!mounted) return;
    if (!ok) return ymToast(context, ref.read(l10nProvider).t('errGeneric'));
    ref.read(profilePhotoProvider.notifier).state = url;
  }

  Future<void> _savePhotos(List<String> v) async {
    final ok = await Backend.updateProfile({'photos': v});
    if (!mounted) return;
    if (!ok) return ymToast(context, ref.read(l10nProvider).t('errGeneric'));
    ref.read(profileGalleryProvider.notifier).state = v;
  }

  Future<void> _addPhotos() async {
    if (busy) return;
    busy = true;
    final cur = ref.read(profileGalleryProvider);
    final urls = await pickAndUpload(context, ref.read(l10nProvider), 'avatars', max: maxProfilePhotos - cur.length);
    if (urls.isNotEmpty && mounted) await _savePhotos([...urls, ...cur]);
    busy = false;
  }

  void _photoSheet(String url) {
    final l = ref.read(l10nProvider);
    showYmSheet(
      context,
      Builder(
        builder: (ctx) => YmSheetBody(children: [
          GestureDetector(
            onTap: () => showPhotoViewer(ctx, [url]),
            child: ClipRRect(borderRadius: BorderRadius.circular(16), child: AspectRatio(aspectRatio: 1, child: YmNetImage(url, fit: BoxFit.cover))),
          ),
          YmBtn(l.t('pfUseAsAvatar'), kind: YmBtnKind.ghost, block: true, icon: Icons.account_circle_outlined, onTap: () {
            Navigator.of(ctx).pop();
            unawaited(_saveAvatar(url));
          }),
          YmBtn(l.t('pfDeletePhoto'), kind: YmBtnKind.ghost, block: true, icon: Icons.delete_outline_rounded, onTap: () {
            Navigator.of(ctx).pop();
            unawaited(_savePhotos([...ref.read(profileGalleryProvider)]..remove(url)));
          }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final role = ref.watch(sessionProvider.select((s) => s.role));
    final phone = ref.watch(profilePhoneProvider);
    final name = ref.watch(profileNameProvider);
    final photos = ref.watch(profileGalleryProvider);
    final bikes = ref.watch(bikesProvider).valueOrNull ?? const <Bike>[];
    final listings = [for (final e in ref.watch(listingsProvider).valueOrNull ?? const <Listing>[]) if (isMyListing(ref, e)) e];
    final isMech = role == UserRole.mechanic;
    final parts = isMech ? ref.watch(myPartsProvider).valueOrNull ?? const <Part>[] : const <Part>[];
    final uid = myUid;
    final friends = uid == null ? 0 : ref.watch(publicProfileProvider(uid)).valueOrNull?.friends ?? 0;
    // A mechanic's page opens on what they sell.
    final cur = tab ?? (isMech ? 2 : 0);

    final tiles = switch (cur) {
      1 => [_addTile(context, l.t('addAd'), () => showListingForm(context)), for (final e in listings.take(8)) _listingTile(context, e)],
      2 => [_addTile(context, l.t('partAdd'), () => addPart(context, ref)), for (final e in parts.take(8)) _partTile(context, l, e)],
      _ => [
          if (photos.length < maxProfilePhotos) _addTile(context, l.t('pfAddPhoto'), _addPhotos),
          for (final u in photos) GridTileData(url: u, onTap: () => _photoSheet(u)),
        ],
    };
    final more = cur == 1 ? listings.length > 8 : cur == 2 && parts.length > 8;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ProfileHead(
        name: name.isEmpty ? l.t('yourName') : name,
        username: ref.watch(profileUsernameProvider),
        photoUrl: ref.watch(profilePhotoProvider),
        bio: ref.watch(profileBioProvider),
        extra: phone.isEmpty ? l.t('noPhone') : fmtPhone(phone),
        role: role,
        onPhoto: _avatar,
        stats: [
          ('${listings.length}', l.t('pfListings'), () => setState(() => tab = 1)),
          if (isMech) ('${parts.length}', l.t('pfParts'), () => setState(() => tab = 2)) else ('${bikes.length}', l.t('pfBikes'), () => context.push('/garage')),
          ('$friends', l.t('socFriends'), () => context.push('/friends')),
        ],
        actions: [
          YmBtn(l.t('editProfile'), small: true, block: true, kind: YmBtnKind.ghost, onTap: () => showMyDataSheet(context)),
          if (uid != null)
            YmBtn(l.t('shareLbl'), small: true, block: true, kind: YmBtnKind.ghost, onTap: () => Share.share('$name · YoldashMoto\n${AppConfig.siteUrl}/u/$uid')),
        ],
      ),
      const SizedBox(height: 16),
      BikeCircles(
        bikes: bikes,
        addLabel: l.t('addBike'),
        onTap: (b) => showBikeSheet(context, bike: b),
        onAdd: () => showBikeSheet(context),
      ),
      const SizedBox(height: 8),
      ProfileTabs(
        tabs: [
          (Icons.grid_on_rounded, l.t('photos'), photos.length),
          (Icons.sell_outlined, l.t('pfListings'), listings.length),
          if (isMech) (Icons.handyman_outlined, l.t('pfParts'), parts.length),
        ],
        value: cur,
        onChanged: (i) => setState(() => tab = i),
      ),
      const SizedBox(height: 4),
      SquareGrid(tiles),
      if (cur == 0 && photos.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 10), child: Text(l.t('pfPhotosHint'), style: TextStyle(fontSize: 13, color: context.muted))),
      if (more)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: YmBtn(l.t('pfAll'), kind: YmBtnKind.ghost, block: true, small: true, onTap: () => context.push(cur == 1 ? '/my-listings' : '/my-parts')),
        ),
    ]);
  }
}

// ───────────────────────── Somebody's page ─────────────────────────

class PublicProfileScreen extends ConsumerStatefulWidget {
  final String id;
  const PublicProfileScreen({super.key, required this.id});
  @override
  ConsumerState<PublicProfileScreen> createState() => _PublicProfileState();
}

class _PublicProfileState extends ConsumerState<PublicProfileScreen> {
  int? tab;
  bool busy = false;

  Future<void> _friend(PublicProfile x) async {
    final l = ref.read(l10nProvider);
    setState(() => busy = true);
    try {
      if (x.friendState == 'incoming') {
        await SocialRepo.respond(x.id, true);
      } else {
        final r = await SocialRepo.request(x.username!);
        if (mounted) ymToast(context, l.t('socReq_$r'));
      }
      ref.invalidate(publicProfileProvider(x.id));
      unawaited(ref.read(socialProvider.notifier).refresh());
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(publicProfileProvider(widget.id));
    final x = async.valueOrNull;
    final me = widget.id == myUid;
    if (x == null) {
      return YmScaffold(
        title: l.t('pfTitle'),
        body: Center(
          child: async.isLoading
              ? const YmSpinner()
              : async.hasError
                  ? YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(publicProfileProvider(widget.id)))
                  : YmEmpty(l.t('pfGone'), icon: Icons.person_off_outlined),
        ),
      );
    }
    final listings = [for (final e in ref.watch(listingsProvider).valueOrNull ?? const <Listing>[]) if (e.sellerId == x.id && !e.blocked) e];
    final parts = [
      for (final e in ref.watch(partsProvider).valueOrNull ?? const <Part>[])
        if (x.mechanicId != null && e.mechanicId == x.mechanicId && !e.blocked) e
    ];
    final photos = [...x.photos, for (final b in x.bikes) ?b.photoUrl];
    final cur = tab ?? (parts.isNotEmpty ? 2 : (photos.isEmpty && listings.isNotEmpty ? 1 : 0));
    final tiles = switch (cur) {
      1 => [for (final e in listings) _listingTile(context, e)],
      2 => [for (final e in parts) _partTile(context, l, e)],
      _ => [for (final (i, u) in photos.indexed) GridTileData(url: u, onTap: () => showPhotoViewer(context, photos, initial: i))],
    };
    return YmScaffold(
      title: x.username == null ? x.name : '@${x.username}',
      actions: [
        if (!me)
          ReportBlockMenu(
            onReport: () async {
              final r = await ymPrompt(context, title: l.t('report'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
              if (r == null) return;
              final ok = await Backend.report('user', x.id, r);
              if (context.mounted) ymToast(context, l.t(ok ? 'reportSent' : 'errNetwork'));
            },
            onBlock: () async {
              if (await confirmBlockUser(context, ref, x.id, name: x.name) && context.mounted) Navigator.of(context).maybePop();
            },
          ),
      ],
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(publicProfileProvider(widget.id)),
        child: ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xxl), children: [
          ProfileHead(
            name: x.name,
            username: x.username,
            photoUrl: x.photoUrl,
            bio: x.bio,
            role: roleFrom(x.role),
            stats: [
              ('${listings.length}', l.t('pfListings'), listings.isEmpty ? null : () => setState(() => tab = 1)),
              if (x.mechanicId != null) ('${parts.length}', l.t('pfParts'), () => setState(() => tab = 2)) else ('${x.bikes.length}', l.t('pfBikes'), null),
              ('${x.friends}', l.t('socFriends'), null),
            ],
            actions: [
              if (!me && x.username != null)
                switch (x.friendState) {
                  'friend' => YmBtn('✓ ${l.t('pfFriend')}', small: true, block: true, kind: YmBtnKind.ghost, onTap: () => context.push('/friends')),
                  'outgoing' => YmBtn(l.t('socWaiting'), small: true, block: true, kind: YmBtnKind.ghost, onTap: () => context.push('/friends')),
                  final s => YmBtn(l.t(s == 'incoming' ? 'socAccept' : 'socAddFriend'),
                      small: true, block: true, busy: busy, kind: YmBtnKind.accent, onTap: busy ? null : () => _friend(x)),
                },
              if (x.mechanicId != null) YmBtn(l.t('pfMechPage'), small: true, block: true, onTap: () => context.push('/mechanic/${x.mechanicId}')),
              if (x.mechanicId == null && x.towId != null) YmBtn(l.t('pfTowPage'), small: true, block: true, onTap: () => context.push('/tow/${x.towId}')),
            ],
          ),
          if (x.bikes.isNotEmpty) ...[
            const SizedBox(height: 16),
            BikeCircles(
              bikes: x.bikes,
              onTap: (b) => b.photoUrl == null ? ymToast(context, '${b.title} · ${b.subtitle}') : showPhotoViewer(context, [b.photoUrl!]),
            ),
          ],
          const SizedBox(height: 8),
          ProfileTabs(
            tabs: [
              (Icons.grid_on_rounded, l.t('photos'), photos.length),
              (Icons.sell_outlined, l.t('pfListings'), listings.length),
              if (x.mechanicId != null) (Icons.handyman_outlined, l.t('pfParts'), parts.length),
            ],
            value: cur,
            onChanged: (i) => setState(() => tab = i),
          ),
          const SizedBox(height: 4),
          if (tiles.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 36), child: Center(child: Text(l.t('pfNothing'), style: TextStyle(color: context.muted))))
          else
            SquareGrid(tiles),
        ]),
      ),
    );
  }
}

/// "Posted by" row under a listing or on a mechanic's page. Hidden for
/// guests and when the person is not visible.
class PersonRow extends ConsumerWidget {
  final String? userId;
  const PersonRow(this.userId, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (userId == null || myUid == null) return const SizedBox.shrink();
    final x = ref.watch(publicProfileProvider(userId!)).valueOrNull;
    if (x == null) return const SizedBox.shrink();
    return YmSection(children: [
      YmRow(
        leading: YmAvatar(x.name, radius: 22, url: x.photoUrl),
        title: x.name,
        subtitle: x.username == null ? null : '@${x.username}',
        onTap: () => context.push('/u/${x.id}'),
      ),
    ]);
  }
}

// ───────────────────────── First Google / Apple sign-in ─────────────────────────

/// Nickname, name, motorcycle, phone: asked once, nothing is made up.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});
  @override
  ConsumerState<SetupScreen> createState() => _SetupState();
}

class _SetupState extends ConsumerState<SetupScreen> {
  final nick = TextEditingController(), phone = TextEditingController(), year = TextEditingController();
  final makeText = TextEditingController(), modelText = TextEditingController();
  late final name = TextEditingController(text: ref.read(profileNameProvider));
  UserRole role = UserRole.rider;
  String riding = 'personal';
  MotoBrand? brand;
  String? model;
  bool otherMake = false, otherModel = false, noBike = false, busy = false;
  bool? free; // nickname free?
  Timer? _check;

  @override
  void dispose() {
    _check?.cancel();
    for (final c in [nick, phone, year, makeText, modelText, name]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onNick(String v) {
    _check?.cancel();
    setState(() => free = null);
    if (!isValidUsername(v)) return;
    _check = Timer(const Duration(milliseconds: 450), () async {
      final ok = await Backend.usernameAvailable(v);
      if (mounted && nick.text == v) setState(() => free = ok);
    });
  }

  Future<void> _pickMake() async {
    final r = await pickMotoBrand(context);
    if (r == null || !mounted) return;
    setState(() {
      otherMake = r.other;
      otherModel = false;
      model = null;
      brand = r.other ? null : (ref.read(motoCatalogProvider).valueOrNull ?? const <MotoBrand>[]).where((b) => b.name == r.value).firstOrNull;
    });
  }

  Future<void> _pickModel() async {
    final r = await pickMotoModel(context, brand!);
    if (r == null || !mounted) return;
    setState(() {
      otherModel = r.other;
      model = r.value;
    });
  }

  Future<void> _submit() async {
    final l = ref.read(l10nProvider);
    final n = name.text.trim();
    final rider = role == UserRole.rider;
    final make = otherMake ? makeText.text.trim() : brand?.name ?? '';
    final mdl = otherMake || otherModel ? modelText.text.trim() : model ?? '';
    final y = int.tryParse(year.text);
    final ph = phone.text.trim();
    final err = !isValidUsername(nick.text)
        ? 'errUsername'
        : free == false
            ? 'errUsernameTaken'
            : n.length < 2
                ? 'errName'
                : rider && !noBike && (make.isEmpty || mdl.isEmpty || y == null || y < 1950 || y > DateTime.now().year + 1)
                    ? 'errBikeForm'
                    : (!rider || ph.isNotEmpty) && !isValidPhone(ph)
                        ? (rider ? 'errPhone' : 'errPhoneProvider')
                        : null;
    if (err != null) return ymToast(context, l.t(err));
    if (ph.isEmpty) {
      final skip = await ymConfirm(context,
          title: l.t('noPhoneTitle'), body: l.t('noPhoneBody'), confirm: l.t('continueNoPhone'), cancel: l.t('addNumber'));
      if (!skip || !mounted) return;
    }
    setState(() => busy = true);
    try {
      final u = normalizeUsername(nick.text);
      final normalized = ph.isEmpty ? '' : normalizePhone(ph);
      await Backend.finishSetup(username: u, name: n, phone: normalized, riding: riding);
      if (rider && !noBike) {
        final saved = await Repo.saveBike(Bike(id: nid(), make: make, model: mdl, year: y!), isNew: true);
        ref.invalidate(bikesProvider);
        if (!saved && mounted) ymToast(context, l.t('pfBikeLater'));
      }
      ref.read(profileUsernameProvider.notifier).state = u;
      ref.read(profileNameProvider.notifier).state = n;
      ref.read(profilePhoneProvider.notifier).state = normalized;
      ref.read(profileRidingProvider.notifier).state = riding;
      await Prefs.setStr(Prefs.username, u);
      await Prefs.setStr(Prefs.name, n);
      await Prefs.setStr(Prefs.phone, normalized);
      await Prefs.setStr(Prefs.riding, riding);
      if (!mounted) return;
      final router = GoRouter.of(context);
      final session = ref.read(sessionProvider.notifier);
      if (!rider) session.setRole(role);
      session.setupDone();
      router.go(switch (role) { UserRole.mechanic => '/mechanic/edit', UserRole.tow => '/tow/edit', _ => '/profile' });
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _avatar() async {
    final urls = await pickAndUpload(context, ref.read(l10nProvider), 'avatars', max: 1);
    if (urls.isEmpty || !mounted) return;
    if (await Backend.updateProfile({'photo_url': urls.first}) && mounted) ref.read(profilePhotoProvider.notifier).state = urls.first;
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final photo = ref.watch(profilePhotoProvider);
    ref.watch(motoCatalogProvider); // ready before the picker opens
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.xl, YmSpace.page, YmSpace.xxl), children: [
          YmH1(l.t('setupTitle')),
          const SizedBox(height: 6),
          Text(l.t('setupSub'), style: TextStyle(color: p.muted, fontSize: 15)),
          const SizedBox(height: 20),
          Center(
            child: Semantics(
              button: true,
              label: l.t('pfAddPhoto'),
              child: GestureDetector(
                onTap: _avatar,
                child: photo != null
                    ? YmAvatar(name.text, radius: 44, url: photo)
                    : CircleAvatar(radius: 44, backgroundColor: p.soft, child: Icon(Icons.add_a_photo_outlined, size: 28, color: p.ink)),
              ),
            ),
          ),
          const SizedBox(height: 20),
          YmField(
            label: l.t('nick'),
            hint: l.t('usernameHint'),
            ctrl: nick,
            maxLength: 24,
            keyboard: TextInputType.visiblePassword,
            formatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_.]'))],
            onChanged: _onNick,
          ),
          if (free != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l.t(free! ? 'nickFree' : 'errUsernameTaken'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: free! ? p.ok : p.sos)),
            ),
          const SizedBox(height: 14),
          YmField(label: l.t('fullName'), hint: l.t('fullNameHint'), ctrl: name, maxLength: 40, autofill: const [AutofillHints.name]),
          const SizedBox(height: 18),
          YmLbl(l.t('setupWho')),
          const SizedBox(height: 6),
          YmSegmented<UserRole>(
            value: role,
            onChanged: (v) => setState(() => role = v),
            options: [for (final r in const [UserRole.rider, UserRole.mechanic, UserRole.tow]) (r, l.t('setupRole_${r.name}'))],
          ),
          if (role == UserRole.rider) ...[
            const SizedBox(height: 18),
            if (!noBike) ...[
              MotoPickField(
                  label: l.t('brandLbl'), value: otherMake ? l.t('otherBrand') : brand?.name, placeholder: l.t('pickBrand'), onTap: _pickMake),
              const SizedBox(height: 14),
              if (otherMake) ...[
                YmField(label: l.t('make'), hint: 'Honda', ctrl: makeText, maxLength: 30),
                const SizedBox(height: 14),
              ] else ...[
                MotoPickField(
                    label: l.t('model'), value: otherModel ? l.t('otherModel') : model, placeholder: l.t('pickModel'), onTap: brand == null ? null : _pickModel),
                const SizedBox(height: 14),
              ],
              if (otherMake || otherModel) ...[
                YmField(label: l.t('model'), hint: 'CB125F', ctrl: modelText, maxLength: 40),
                const SizedBox(height: 14),
              ],
              YmField(
                  label: l.t('year'), hint: '2022', ctrl: year, maxLength: 4, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly]),
            ],
            CheckboxListTile(
              value: noBike,
              onChanged: (v) => setState(() => noBike = v ?? false),
              title: Text(l.t('noBikeYet')),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const SizedBox(height: 8),
            YmLbl(l.t('howRide')),
            const SizedBox(height: 6),
            YmSegmented<String>(
              value: riding,
              onChanged: (v) => setState(() => riding = v),
              options: [for (final r in const ['personal', 'courier', 'both']) (r, l.t('riding_$r'))],
            ),
          ],
          const SizedBox(height: 18),
          YmPhoneField(label: l.t(role == UserRole.rider ? 'phoneOptional' : 'phoneForClients'), ctrl: phone),
          if (role == UserRole.rider)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(l.t('phoneWhy'), style: TextStyle(fontSize: 12.5, color: p.muted))),
          const SizedBox(height: 24),
          YmBtn(l.t('setupDone'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: busy ? null : _submit),
          const SizedBox(height: 8),
          Center(child: TextButton(onPressed: busy ? null : () => endSession(ref), child: Text(l.t('logout'), style: TextStyle(color: p.muted)))),
        ]),
      ),
    );
  }
}
