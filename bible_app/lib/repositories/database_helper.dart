import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'db_bytes_io.dart' if (dart.library.html) 'db_bytes_web.dart';

/// Manages all SQLite DB connections.
/// On first use, copies bundled assets to the app's documents directory
/// (sqflite needs a file path, not raw bytes on mobile/desktop).
/// On web, writes asset bytes to the virtual OPFS filesystem via sqflite_common_ffi_web.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  final Map<String, Database> _cache = {};

  Future<String> _dbDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'bible_db'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  /// Copies an asset to the documents directory if not already there (native only).
  ///
  /// The destination file name embeds a content hash of the bundled asset, so
  /// ANY content change — even one that keeps the exact same file size — is
  /// picked up and the refreshed DB is re-copied (app updates ship updated
  /// DBs instead of silently keeping a stale copy). The hash is FNV-1a 32-bit:
  /// 25ish assets make collisions negligible, and a wrong reuse would only
  /// ever mean reading an unchanged DB anyway.
  /// Returns the absolute file path.
  Future<String> ensureAsset(String assetPath) async {
    final dir = await _dbDir();
    final ByteData data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List();
    final destPath = p.join(dir, _hashedName(p.basename(assetPath), bytes));
    final dest = File(destPath);
    if (dest.existsSync()) {
      return destPath;
    }
    await dest.writeAsBytes(bytes, flush: true);
    return destPath;
  }

  static String _hashedName(String fileName, Uint8List bytes) {
    var h = 0x811c9dc5;
    for (final b in bytes) {
      h ^= b;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return '$fileName.${h.toRadixString(16).padLeft(8, '0')}';
  }

  /// Opens (or returns cached) database at [filePath].
  Future<Database> open(String filePath) async {
    if (_cache.containsKey(filePath) && (_cache[filePath]?.isOpen ?? false)) {
      return _cache[filePath]!;
    }
    final db = await openDatabase(filePath, readOnly: true);
    _cache[filePath] = db;
    return db;
  }

  /// Opens a built-in asset DB.
  /// - Native: copies to docs dir, opens by file path.
  /// - Web: writes to OPFS virtual FS via sqflite_common_ffi_web, then opens.
  Future<Database> openAsset(String assetPath) async {
    if (kIsWeb) {
      return _openAssetWeb(assetPath);
    }
    final path = await ensureAsset(assetPath);
    return open(path);
  }

  /// 웹용 에셋 DB 세대. 내장 DB 내용을 변경해 배포할 때마다 이 값을 올린다.
  /// OPFS에 저장된 옛 DB 파일명과 달라져 자동으로 새 DB가 기록된다.
  static const _kWebAssetDbGeneration = 'v2';

  Future<Database> _openAssetWeb(String assetPath) async {
    final fileName = p.basename(assetPath);
    // sqflite_common_ffi_web uses a virtual FS where any relative path works;
    // getDatabasesPath() is unsupported (null) on web.
    final filePath =
        p.posix.join('bible_db', _kWebAssetDbGeneration, fileName);

    if (_cache.containsKey(filePath) && (_cache[filePath]?.isOpen ?? false)) {
      return _cache[filePath]!;
    }

    if (!await databaseExists(filePath)) {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List();
      await writeDbBytes(filePath, bytes);
    }

    final db = await openDatabase(filePath, readOnly: true);
    _cache[filePath] = db;
    return db;
  }

  /// Opens a user-imported DB at [absolutePath].
  Future<Database> openExternal(String absolutePath) => open(absolutePath);

  Future<void> closeAll() async {
    for (final db in _cache.values) {
      if (db.isOpen) await db.close();
    }
    _cache.clear();
  }
}
