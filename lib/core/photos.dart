import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'backend.dart';
import 'l10n.dart';
import 'telemetry.dart';
import 'theme.dart';
import 'widgets.dart';

/// Asks camera or gallery, picks up to [max] photos (downscaled to JPEG)
/// and uploads them to Storage. Returns the public URLs (empty on cancel).
/// Failures are shown to the user instead of silently dropped.
Future<List<String>> pickAndUpload(BuildContext context, L10n l, String bucket, {int max = 3}) async {
  if (max <= 0) return const [];
  if (!hasSupabase) {
    ymToast(context, l.t('demoBadge'));
    return const [];
  }
  final source = kIsWeb ? ImageSource.gallery : await _askSource(context, l);
  if (source == null) return const [];
  final picker = ImagePicker();
  List<XFile> files;
  try {
    if (source == ImageSource.camera || max == 1) {
      final f = await picker.pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
      files = [if (f != null) f];
    } else {
      files = await picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 82, limit: max);
    }
  } catch (e, st) {
    // Usually a denied camera / photos permission.
    reportError(e, st, 'pickImage');
    if (context.mounted) ymToast(context, l.t('photoPermission'));
    return const [];
  }
  final out = <String>[];
  var failed = 0;
  for (final f in files.take(max)) {
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        failed++;
        continue;
      }
      final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : 'jpg';
      final safeExt = const {'jpg', 'jpeg', 'png', 'webp', 'heic'}.contains(ext) ? ext : 'jpg';
      final url = await Backend.uploadPhoto(bucket, '${nid()}.$safeExt', bytes);
      if (url != null) out.add(url);
    } catch (e, st) {
      failed++;
      reportError(e, st, 'uploadPhoto');
    }
  }
  if (failed > 0 && context.mounted) ymToast(context, l.f('photoUploadFailed', {'n': '$failed'}));
  return out;
}

Future<ImageSource?> _askSource(BuildContext context, L10n l) => showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: Icon(Icons.photo_camera_outlined, color: c.ym.ink),
            title: Text(l.t('takePhoto')),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: Icon(Icons.photo_library_outlined, color: c.ym.ink),
            title: Text(l.t('fromGallery')),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ]),
      ),
    );
