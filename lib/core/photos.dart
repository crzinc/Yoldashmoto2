import 'package:image_picker/image_picker.dart';
import 'backend.dart';

/// Picks up to [max] photos (downscaled) and uploads them to Storage.
/// Returns public URLs; empty in local preview mode or on cancel.
Future<List<String>> pickAndUpload(String bucket, {int max = 3}) async {
  final picker = ImagePicker();
  final files = max == 1
      ? [
          if (await picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1600,
                  imageQuality: 82)
              case final f?)
            f
        ]
      : await picker.pickMultiImage(
          maxWidth: 1600, imageQuality: 82, limit: max);
  final out = <String>[];
  for (final f in files.take(max)) {
    try {
      final bytes = await f.readAsBytes();
      final ext = f.name.contains('.') ? f.name.split('.').last : 'jpg';
      final url = await Backend.uploadPhoto(bucket, '${nid()}.$ext', bytes);
      if (url != null) out.add(url);
    } catch (_) {}
  }
  return out;
}
