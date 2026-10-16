import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'api.dart';

/// Lets the user pick or take a photo, uploads it (Cloudinary or the server's local storage)
/// and returns its URL, or null if the user cancelled.
Future<String?> pickAndUploadImage({required ImageSource source, String folder = 'misc', double maxSize = 1080}) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: maxSize,
    maxHeight: maxSize,
    imageQuality: 82,
    preferredCameraDevice: CameraDevice.front,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final path = file.path.toLowerCase();
  final mime =
      file.mimeType ??
      (path.endsWith('.png')
          ? 'image/png'
          : path.endsWith('.webp')
          ? 'image/webp'
          : 'image/jpeg');
  final r = await Api.instance.post('/uploads', {'data': 'data:$mime;base64,${base64Encode(bytes)}', 'folder': folder});
  return r['url'] as String?;
}
