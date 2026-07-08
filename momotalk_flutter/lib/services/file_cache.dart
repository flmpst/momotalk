import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

class FileCache {
  static FileCache? _instance;
  late final String _cacheDir;

  FileCache._();

  static Future<FileCache> getInstance() async {
    if (_instance != null) return _instance!;
    _instance = FileCache._();
    final tmpDir = Directory.systemTemp;
    _instance!._cacheDir = p.join(tmpDir.path, 'momotalk_file_cache');
    await Directory(_instance!._cacheDir).create(recursive: true);
    return _instance!;
  }

  String _cacheKey(String url) {
    final bytes = utf8.encode(url);
    final digest = sha256ToString(bytes);
    return digest;
  }

  String _filePath(String url) {
    final ext = p.extension(Uri.parse(url).path);
    return p.join(_cacheDir, '${_cacheKey(url)}$ext');
  }

  bool isCached(String url) {
    return File(_filePath(url)).existsSync();
  }

  File? getCached(String url) {
    final f = File(_filePath(url));
    if (f.existsSync()) return f;
    return null;
  }

  Future<String> download(String url, {String? serverUrl}) async {
    final fullUrl = url.startsWith('http') ? url : '$serverUrl$url';
    final path = _filePath(url);
    final file = File(path);
    if (file.existsSync() && file.lengthSync() > 0) return path;

    final response = await http.get(Uri.parse(fullUrl));
    if (response.statusCode == 200) {
      await file.writeAsBytes(response.bodyBytes);
      return path;
    }
    throw Exception('download failed: ${response.statusCode}');
  }
}

String sha256ToString(List<int> bytes) {
  // Simple FNV-1a hash as a hex string (avoid crypto dependency)
  int hash = 0x811c9dc5;
  for (final byte in bytes) {
    hash ^= byte;
    hash *= 0x01000193;
    hash &= 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
