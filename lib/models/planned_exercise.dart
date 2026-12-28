import 'dart:convert';

import '../core/constants/muscle_groups.dart';

/// One exercise in a pre-planned workout: how many sets, a rep range (never
/// a fixed rep count), and an optional target weight.
class PlannedExercise {
  const PlannedExercise({
    required this.name,
    this.sets = 3,
    this.repLow = 8,
    this.repHigh = 12,
    this.weight,
  });

  final String name;
  final int sets;
  final int repLow;
  final int repHigh;

  /// Optional target weight; null means "no target".
  final double? weight;

  /// Returns a copy with the given fields changed. [weight] can only be set
  /// to a value here; use [withoutWeight] to clear it.
  PlannedExercise copyWith({
    int? sets,
    int? repLow,
    int? repHigh,
    double? weight,
  }) => PlannedExercise(
    name: name,
    sets: sets ?? this.sets,
    repLow: repLow ?? this.repLow,
    repHigh: repHigh ?? this.repHigh,
    weight: weight ?? this.weight,
  );

  PlannedExercise withoutWeight() =>
      PlannedExercise(name: name, sets: sets, repLow: repLow, repHigh: repHigh);

  /// "3 × 8–12", or "3 × 10" when the range is a single number, e.g. for
  /// the Log page's plan line (the weight is added by the caller, who knows
  /// the exercise's unit).
  String get setsAndReps =>
      '$sets × ${repLow == repHigh ? '$repLow' : '$repLow–$repHigh'}';

  Map<String, dynamic> toJson() => {
    'name': name,
    'sets': sets,
    'repLow': repLow,
    'repHigh': repHigh,
    if (weight != null) 'weight': weight,
  };

  static PlannedExercise? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    if (name is! String || name.isEmpty) return null;
    final sets = (json['sets'] as num?)?.toInt() ?? 3;
    var low = (json['repLow'] as num?)?.toInt() ?? 8;
    var high = (json['repHigh'] as num?)?.toInt() ?? 12;
    if (low > high) {
      final t = low;
      low = high;
      high = t;
    }
    return PlannedExercise(
      name: name,
      sets: sets < 1 ? 1 : sets,
      repLow: low < 1 ? 1 : low,
      repHigh: high < 1 ? 1 : high,
      weight: (json['weight'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlannedExercise &&
      other.name == name &&
      other.sets == sets &&
      other.repLow == repLow &&
      other.repHigh == repHigh &&
      other.weight == weight;

  @override
  int get hashCode => Object.hash(name, sets, repLow, repHigh, weight);
}

/// Which done exercise fills which plan slot (slot -> done name).
///
/// First, an exercise fills the slot with its own name. Then every exercise
/// left over fills the first still-open slot with the same muscle group, in
/// plan order, so swapping the planned lat pulldown for a lat pulldown
/// machine still counts as that slot. [groupOf] gives an exercise's muscle
/// group; without it only exact names match.
Map<PlannedExercise, String> matchPlanSlots(
  List<PlannedExercise> plan,
  Iterable<String> done, {
  MuscleGroup? Function(String name)? groupOf,
}) {
  final doneNames = done.toSet().toList();
  final filled = <PlannedExercise, String>{};
  final used = <String>{};
  for (final name in doneNames) {
    for (final slot in plan) {
      if (slot.name == name && !filled.containsKey(slot)) {
        filled[slot] = name;
        used.add(name);
        break;
      }
    }
  }
  if (groupOf == null) return filled;
  for (final name in doneNames) {
    if (used.contains(name)) continue;
    final group = groupOf(name);
    if (group == null) continue;
    for (final slot in plan) {
      if (filled.containsKey(slot)) continue;
      if (groupOf(slot.name) == group) {
        filled[slot] = name;
        used.add(name);
        break;
      }
    }
  }
  return filled;
}

/// The first plan slot still open and still a known exercise (one deleted
/// since planning is skipped), or null when every slot is filled. A slot is
/// filled by ticking its exercise or a swap for it ([matchPlanSlots]) —
/// with or without data.
PlannedExercise? nextPlannedExercise(
  List<PlannedExercise> plan,
  Iterable<String> ticked, {
  Set<String>? knownNames,
  MuscleGroup? Function(String name)? groupOf,
}) {
  final filled = matchPlanSlots(plan, ticked, groupOf: groupOf);
  for (final p in plan) {
    if (filled.containsKey(p)) continue;
    if (knownNames != null && !knownNames.contains(p.name)) continue;
    return p;
  }
  return null;
}

/// Plans per workout-day id, stored as one JSON string in settings.
Map<String, List<PlannedExercise>> decodeWorkoutPlans(String? raw) {
  if (raw == null || raw.isEmpty) return const {};
  try {
    final json = jsonDecode(raw);
    if (json is! Map) return const {};
    final result = <String, List<PlannedExercise>>{};
    for (final entry in json.entries) {
      final list = entry.value;
      if (entry.key is! String || list is! List) continue;
      final plan = [for (final item in list) ?PlannedExercise.fromJson(item)];
      if (plan.isNotEmpty) result[entry.key as String] = plan;
    }
    return result;
  } catch (_) {
    return const {};
  }
}

String encodeWorkoutPlans(Map<String, List<PlannedExercise>> plans) =>
    jsonEncode({
      for (final e in plans.entries)
        if (e.value.isNotEmpty) e.key: [for (final p in e.value) p.toJson()],
    });
