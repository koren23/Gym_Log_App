import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'db_factory.dart';
import 'schema.dart';

/// Opens (once) and holds the app's local sqflite database — the source of
/// truth as of v3.0.0. Google Sheets is a connected, optional backup; see
/// `sheet_push_service.dart`/`sheet_import_service.dart`.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static Future<AppDatabase>? _opening;

  /// Which database file [open] uses — one per account (see
  /// `AccountsService`). Set before the first [open] and by [switchTo].
  static String fileName = 'gym_tracker.db';

  /// Closes the open database (if any) and makes the next [open] use
  /// [newFileName]. Used when switching accounts.
  static Future<void> switchTo(String newFileName) async {
    final opening = _opening;
    _opening = null;
    fileName = newFileName;
    if (opening != null) {
      try {
        await (await opening).db.close();
      } catch (_) {
        // Already closed — nothing to do.
      }
    }
  }

  /// Safe to call repeatedly — returns the same instance once opened.
  static Future<AppDatabase> open() {
    return _opening ??= _openNew();
  }

  static Future<AppDatabase> _openNew() async {
    final factory = resolveDatabaseFactory();
    String path;
    if (kIsWeb) {
      path = fileName;
    } else {
      final dir = await factory.getDatabasesPath();
      path = p.join(dir, fileName);
    }

    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: kSchemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          for (final statement in kSchemaStatements) {
            await db.execute(statement);
          }
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          for (var version = oldVersion + 1; version <= newVersion; version++) {
            for (final statement in kSchemaUpgrades[version] ?? const []) {
              await db.execute(statement);
            }
          }
        },
      ),
    );
    return AppDatabase._(db);
  }
}
