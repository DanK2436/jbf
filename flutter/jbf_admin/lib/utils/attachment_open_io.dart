import 'dart:io';
import 'dart:typed_data';
import 'package:url_launcher/url_launcher.dart';

Future<bool> openAttachmentBytes({
  required List<int> bytes,
  required String filename,
  required String mime,
}) async {
  try {
    final safe = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final file = File('${Directory.systemTemp.path}/jbf_$safe');
    await file.writeAsBytes(Uint8List.fromList(bytes), flush: true);
    return await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
