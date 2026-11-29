// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

Future<bool> openAttachmentBytes({
  required List<int> bytes,
  required String filename,
  required String mime,
}) async {
  try {
    final blob = html.Blob([Uint8List.fromList(bytes)], mime.isNotEmpty ? mime : 'application/octet-stream');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
    Future.delayed(const Duration(seconds: 30), () => html.Url.revokeObjectUrl(url));
    return true;
  } catch (_) {
    return false;
  }
}
