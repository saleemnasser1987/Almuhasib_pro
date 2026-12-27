import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../core/database/app_database.dart';

/// نسخ واستعادة ملف قاعدة البيانات كاملاً.
class BackupService {
  static Future<String> _dbPath() async =>
      p.join(await getDatabasesPath(), AppDatabase.fileName);

  /// ينشئ نسخة من القاعدة ويعيد مسارها.
  static Future<String> createBackup() async {
    final source = await _dbPath();
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
    final target = p.join(await getDatabasesPath(), 'almuhasib_$stamp.db');
    await AppDatabase.instance.database; // يضمن وجود الملف
    await AppDatabase.instance.close(); // يضمن اكتمال الكتابة قبل النسخ
    try {
      await File(source).copy(target);
    } finally {
      await AppDatabase.instance.database;
    }
    return target;
  }

  /// يرفض أي ملف ليس نسخة سليمة من هذا التطبيق.
  static Future<void> validate(String path) async {
    Database? db;
    try {
      db = await openDatabase(path, readOnly: true, singleInstance: false);
      final version = await db.getVersion();
      final check = await db.rawQuery('PRAGMA integrity_check');
      final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name IN ('products','sales','purchases')");
      if (version < 1 ||
          version > AppDatabase.schemaVersion ||
          check.first.values.first != 'ok' ||
          tables.length != 3) {
        throw StateError('invalid');
      }
    } catch (_) {
      throw StateError('الملف ليس نسخة احتياطية صالحة أو أنه من إصدار أحدث');
    } finally {
      await db?.close();
    }
  }

  /// يستبدل القاعدة الحالية، ويرجع إليها إذا فشلت الاستعادة.
  static Future<void> restore(String path) async {
    await validate(path);
    final target = await _dbPath();
    final safety = '$target.before_restore';
    await AppDatabase.instance.close();
    final hadDatabase = await File(target).exists();
    if (hadDatabase) await File(target).copy(safety);
    try {
      await _removeSidecars(target);
      await File(path).copy(target);
      await AppDatabase.instance.database; // يشغّل الترقيات إن لزم
    } catch (_) {
      await AppDatabase.instance.close();
      await _removeSidecars(target);
      if (hadDatabase) await File(safety).copy(target);
      await AppDatabase.instance.database;
      rethrow;
    }
  }

  static Future<void> _removeSidecars(String target) async {
    for (final suffix in ['-wal', '-shm', '-journal']) {
      final file = File('$target$suffix');
      if (await file.exists()) await file.delete();
    }
  }
}
