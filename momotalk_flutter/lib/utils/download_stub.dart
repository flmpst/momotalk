import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;

Future<String> saveFile(Uint8List bytes, String filename) async {
  String dir;
  if (Platform.isWindows) {
    final home = Platform.environment['USERPROFILE'] ?? '.';
    dir = p.join(home, 'Downloads');
  } else {
    final home = Platform.environment['HOME'] ?? '.';
    dir = p.join(home, 'Downloads');
  }
  await Directory(dir).create(recursive: true);
  final path = p.join(dir, filename);
  await File(path).writeAsBytes(bytes);
  return path;
}
