import 'package:sqflite/sqflite.dart';

import '../../models/workout_day_def.dart';
import 'app_database.dart';
import 'workout_day_mappers.dart';

class WorkoutDayDao {
  WorkoutDayDao(this._db);

  final AppDatabase _db;

  Future<List<WorkoutDayDef>> getAll() async {
    final rows = await _db.db.query(
      'workout_day_defs',
      where: 'deleted_at IS NULL',
      orderBy: 'sort_order ASC',
    );
    return rows.map(workoutDayDefFromRow).toList();
  }

  Future<void> upsert(WorkoutDayDef day) async {
    await _db.db.insert(
      'workout_day_defs',
      workoutDayDefToRow(day),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertAll(List<WorkoutDayDef> days) async {
    final batch = _db.db.batch();
    for (final day in days) {
      batch.insert(
        'workout_day_defs',
        workoutDayDefToRow(day),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Folds the sheet's `WorkoutDays` rows into the local table. A day
  /// deleted on this phone stays deleted, a day with an edit not yet pushed
  /// ([skipIds]) keeps its local label/muscles, and every day keeps the
  /// display order it already has here (new ones go to the end) — the sheet
  /// has no order column.
  Future<void> mergeFromSheet(
    List<WorkoutDayDef> days, {
    Set<String> skipIds = const {},
  }) async {
    final rows = await _db.db.query('workout_day_defs');
    final existing = {for (final r in rows) r['id'] as String: r};
    var next = 0;
    for (final r in rows) {
      final o = r['sort_order'] as int? ?? 0;
      if (o >= next) next = o + 1;
    }
    final batch = _db.db.batch();
    for (final day in days) {
      final old = existing[day.id];
      if (old != null && old['deleted_at'] != null) continue;
      if (old != null && skipIds.contains(day.id)) {
        batch.update(
          'workout_day_defs',
          {'sheet_row_index': day.sheetRowIndex},
          where: 'id = ?',
          whereArgs: [day.id],
        );
        continue;
      }
      final order = old == null ? next++ : (old['sort_order'] as int? ?? 0);
      batch.insert(
        'workout_day_defs',
        workoutDayDefToRow(
          WorkoutDayDef(
            id: day.id,
            label: day.label,
            muscleGroups: day.muscleGroups,
            legacyDay: day.legacyDay,
            sheetRowIndex: day.sheetRowIndex,
            sortOrder: order,
          ),
        ),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// Ids of days that came from the sheet (have a sheet row) and aren't
  /// deleted — the ones a sheet-side delete should remove here too.
  Future<List<String>> syncedIds() async {
    final rows = await _db.db.query(
      'workout_day_defs',
      columns: ['id'],
      where: 'deleted_at IS NULL AND sheet_row_index IS NOT NULL',
    );
    return [for (final r in rows) r['id'] as String];
  }

  /// Puts the days in [ids] first, in that order; any others follow in
  /// their current order.
  Future<void> applyOrder(List<String> ids) async {
    final current = await getAll();
    final rank = {for (var i = 0; i < ids.length; i++) ids[i]: i};
    final sorted = [...current]
      ..sort((a, b) {
        final ra = rank[a.id] ?? (ids.length + a.sortOrder);
        final rb = rank[b.id] ?? (ids.length + b.sortOrder);
        return ra.compareTo(rb);
      });
    await reorder(sorted);
  }

  /// Persists a new display order: `newOrder[i]`'s `sort_order` becomes `i`.
  Future<void> reorder(List<WorkoutDayDef> newOrder) async {
    final batch = _db.db.batch();
    for (var i = 0; i < newOrder.length; i++) {
      batch.update(
        'workout_day_defs',
        {'sort_order': i},
        where: 'id = ?',
        whereArgs: [newOrder[i].id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> softDelete(String id) async {
    await _db.db.update(
      'workout_day_defs',
      {'deleted_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
