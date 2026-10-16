import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'geo.dart';
import 'map_view.dart';
import 'photos.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

// ───────────────────────── Password ─────────────────────────

/// Password input with a show/hide toggle.
class YmPasswordField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController ctrl;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onSubmitted;
  const YmPasswordField({super.key, required this.label, this.hint, required this.ctrl, this.autofill, this.onSubmitted});
  @override
  State<YmPasswordField> createState() => _YmPasswordFieldState();
}

class _YmPasswordFieldState extends State<YmPasswordField> {
  bool hidden = true;
  @override
  Widget build(BuildContext context) => YmField(
        label: widget.label,
        hint: widget.hint ?? '••••••',
        ctrl: widget.ctrl,
        obscure: hidden,
        keyboard: TextInputType.visiblePassword,
        autofill: widget.autofill,
        onSubmitted: widget.onSubmitted,
        suffix: IconButton(
          icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: context.muted),
          onPressed: () => setState(() => hidden = !hidden),
        ),
      );
}

Future<void> ymAlert(BuildContext context, {required String title, required String body, required String ok}) =>
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(ok))],
      ),
    );

// ───────────────────────── Location ─────────────────────────

/// "Where is it?" field: mini map with the chosen pin, tap to pick on a
/// full-screen map. Used for workshop address and tow base.
class YmLocationField extends ConsumerWidget {
  final String label;
  final LatLng? value;
  final ValueChanged<LatLng> onChanged;
  const YmLocationField({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final v = value;
    Future<void> pick() async {
      final r = await pickLocation(context, initial: v);
      if (r != null) onChanged(r);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      YmLbl(label),
      const SizedBox(height: 6),
      GestureDetector(
        onTap: pick,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.soft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: v == null ? p.line : p.accent, width: v == null ? 1 : 2),
          ),
          child: v == null
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
                  child: Row(children: [
                    Icon(Icons.add_location_alt_outlined, color: p.accent),
                    const SizedBox(width: 10),
                    Expanded(child: Text(l.t('pickOnMap'), style: const TextStyle(fontWeight: FontWeight.w600))),
                    Icon(Icons.chevron_right_rounded, color: p.muted),
                  ]),
                )
              : SizedBox(
                  height: 130,
                  child: Stack(children: [
                    IgnorePointer(
                      child: YmMap(
                        key: ValueKey(v),
                        center: v,
                        zoom: 15,
                        interactive: false,
                        layers: [MarkerLayer(markers: [Marker(point: v, width: 40, height: 40, alignment: Alignment.topCenter, child: const DestPin())])],
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: YmBtn(l.t('changePlace'), small: true, kind: YmBtnKind.ink, onTap: pick),
                    ),
                  ]),
                ),
        ),
      ),
    ]);
  }
}

/// Full-screen map: pan under a fixed pin, confirm. Null = cancelled.
Future<LatLng?> pickLocation(BuildContext context, {LatLng? initial}) =>
    Navigator.of(context).push<LatLng>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _LocationPickerPage(initial: initial)));

class _LocationPickerPage extends ConsumerStatefulWidget {
  final LatLng? initial;
  const _LocationPickerPage({this.initial});
  @override
  ConsumerState<_LocationPickerPage> createState() => _LocationPickerState();
}

class _LocationPickerState extends ConsumerState<_LocationPickerPage> {
  final ctl = MapController();
  late LatLng center = widget.initial ?? ref.read(locationProvider) ?? bakuCenter;
  bool moved = false;

  Future<void> _myLocation() async {
    final pos = await currentPos();
    final here = pos != null ? LatLng(pos.latitude, pos.longitude) : ref.read(locationProvider);
    if (here == null) {
      if (mounted) ymToast(context, ref.read(l10nProvider).t('locationOff'));
      return;
    }
    ctl.move(here, 17);
    setState(() {
      center = here;
      moved = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    // GPS arrived after opening and the user hasn't panned yet: follow it.
    ref.listen<LatLng?>(locationProvider, (_, next) {
      if (next != null && !moved && widget.initial == null) {
        ctl.move(next, 16);
        setState(() => center = next);
      }
    });
    return Scaffold(
      appBar: AppBar(title: Text(l.t('pickOnMap'))),
      body: Stack(alignment: Alignment.center, children: [
        Listener(
          onPointerDown: (_) => moved = true,
          child: YmMap(
            controller: ctl,
            center: center,
            zoom: widget.initial != null ? 17 : 15,
            onTap: (_, p) {
              ctl.move(p, ctl.camera.zoom);
              setState(() => center = p);
            },
          ),
        ),
        const IgnorePointer(child: Padding(padding: EdgeInsets.only(bottom: 40), child: DestPin())),
        Positioned(
          right: 16,
          bottom: 100,
          child: YmMapButton(glyph: '◎', tooltip: l.t('useMyLocation'), onTap: _myLocation),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: 12,
          child: YmNotice(l.t('dragMapHint'), tone: YmTone.neutral),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: () => Navigator.pop(context, ctl.camera.center),
            child: Text(l.t('confirmPlace')),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Photos ─────────────────────────

/// Horizontal strip of uploaded photos: add (camera / gallery), remove,
/// tap to view full screen. The first photo is the cover.
class YmPhotoStrip extends ConsumerStatefulWidget {
  final String bucket;
  final List<String> photos;
  final ValueChanged<List<String>> onChanged;
  final int max;
  const YmPhotoStrip({super.key, required this.bucket, required this.photos, required this.onChanged, this.max = 8});
  @override
  ConsumerState<YmPhotoStrip> createState() => _YmPhotoStripState();
}

class _YmPhotoStripState extends ConsumerState<YmPhotoStrip> {
  bool uploading = false;

  Future<void> _add() async {
    setState(() => uploading = true);
    final urls = await pickAndUpload(context, ref.read(l10nProvider), widget.bucket, max: widget.max - widget.photos.length);
    if (!mounted) return;
    setState(() => uploading = false);
    if (urls.isNotEmpty) widget.onChanged([...widget.photos, ...urls]);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final photos = widget.photos;
    return SizedBox(
      height: 84,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (var i = 0; i < photos.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Stack(children: [
              GestureDetector(
                onTap: () => showPhotoViewer(context, photos, initial: i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(photos[i], width: 84, height: 84, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(width: 84, height: 84, color: p.soft, child: const Icon(Icons.broken_image_outlined))),
                ),
              ),
              if (i == 0)
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: YmStatusPill(l.t('coverPhoto')),
                ),
              Positioned(
                right: 2,
                top: 2,
                child: GestureDetector(
                  onTap: () => widget.onChanged([...photos]..removeAt(i)),
                  child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 13, color: Colors.white)),
                ),
              ),
            ]),
          ),
        if (photos.length < widget.max)
          GestureDetector(
            onTap: uploading ? null : _add,
            child: Container(
              width: photos.isEmpty ? 200 : 84,
              height: 84,
              decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.line)),
              alignment: Alignment.center,
              child: uploading
                  ? const YmSpinner()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.add_a_photo_outlined, color: p.muted),
                      if (photos.isEmpty) ...[
                        const SizedBox(height: 4),
                        Text(l.t('addPhotos'), style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                      ],
                    ]),
            ),
          ),
      ]),
    );
  }
}

/// Full-screen swipeable photo viewer with pinch-zoom.
Future<void> showPhotoViewer(BuildContext context, List<String> urls, {int initial = 0}) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _PhotoViewer(urls: urls, initial: initial)));

class _PhotoViewer extends StatefulWidget {
  final List<String> urls;
  final int initial;
  const _PhotoViewer({required this.urls, required this.initial});
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final ctl = PageController(initialPage: widget.initial);
  late int page = widget.initial;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('${page + 1} / ${widget.urls.length}'),
        ),
        body: PageView.builder(
          controller: ctl,
          itemCount: widget.urls.length,
          onPageChanged: (i) => setState(() => page = i),
          itemBuilder: (_, i) => InteractiveViewer(
            maxScale: 4,
            child: Center(
              child: Image.network(widget.urls[i], fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) => progress == null ? child : const YmSpinner(color: Colors.white),
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48)),
            ),
          ),
        ),
      );
}

/// Page dots for a photo carousel.
class YmPageDots extends StatelessWidget {
  final int count, index;
  const YmPageDots({super.key, required this.count, required this.index});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 16 : 7,
            height: 7,
            decoration: BoxDecoration(color: i == index ? Colors.white : Colors.white60, borderRadius: BorderRadius.circular(4)),
          ),
      ]);
}
