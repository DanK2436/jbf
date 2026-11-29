import 'attachment_open_stub.dart'
    if (dart.library.html) 'attachment_open_web.dart'
    if (dart.library.io) 'attachment_open_io.dart' as impl;

Future<bool> openAttachmentBytes({
  required List<int> bytes,
  required String filename,
  required String mime,
}) {
  return impl.openAttachmentBytes(
    bytes: bytes,
    filename: filename,
    mime: mime,
  );
}
