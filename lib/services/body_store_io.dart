import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'body_store_base.dart';

/// One file per body under the app's cache directory. Files are read only on
/// demand (unlike SharedPreferences, which is loaded whole at startup) and the
/// OS may reclaim them under storage pressure.
class FileBodyStore implements BodyStore {
  Future<Directory>? _dir;

  Future<Directory> _directory() {
    return _dir ??= () async {
      final base = await getApplicationCacheDirectory();
      final dir = Directory('${base.path}/tmdb_cache');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    }();
  }

  Future<File> _file(String key) async {
    final dir = await _directory();
    // Keys contain slashes and colons; hash them into a flat filename.
    final name = md5.convert(utf8.encode(key)).toString();
    return File('${dir.path}/$name');
  }

  @override
  Future<StoredBody?> read(String key) async {
    final file = await _file(key);
    if (!await file.exists()) return null;
    final body = await file.readAsString();
    if (body.isEmpty) return null;
    return StoredBody(body, await file.lastModified());
  }

  @override
  Future<void> write(String key, String body) async {
    final file = await _file(key);
    // Write next to it and rename, so an app killed mid-write never leaves a
    // truncated body behind.
    final tmp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    await tmp.writeAsString(body, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<void> delete(String key) async {
    final file = await _file(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    final dir = await _directory();
    _dir = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

BodyStore createBodyStore() => FileBodyStore();
