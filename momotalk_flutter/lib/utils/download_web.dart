import 'dart:html';
import 'dart:typed_data';

Future<String> saveFile(Uint8List bytes, String filename) async {
  final blob = Blob([bytes]);
  final url = Url.createObjectUrlFromBlob(blob);
  final anchor = AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..style.display = 'none';
  document.body!.append(anchor);
  anchor.click();
  anchor.remove();
  Url.revokeObjectUrl(url);
  return filename;
}
