import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/sheet_layout.dart';
import '../../models/analysis_result.dart';
import '../../models/app_colors.dart';
import '../../models/pending_suggestion.dart';
import '../../models/personal_record.dart';
import '../../models/planned_exercise.dart';
import '../../models/recent_suggestion_record.dart';
import '../sync/shared_state.dart';

/// The Android launcher icon/label is fixed at "Koren's Gym Log" (baked
/// into the app package) — this is just the in-app display name shown on
/// screen, which the user can personalize via Settings.
const String kDefaultAppDisplayName = "Koren's Gym Log";

/// Used only for the Mifflin-St Jeor BMR term (`+5` male, `-161` female) —
/// not a general gender field.
enum BiologicalSex { male, female }

/// Thin wrapper around [SharedPreferences] for the app's small set of local
/// scalar settings. Sheets is the database — this is not a general-purpose
/// local store.
class AppSettingsService {
  AppSettingsService(this._prefs);

  final SharedPreferences _prefs;

  static const _kSpreadsheetId = 'spreadsheet_id';
  static const _kSpreadsheetUrl = 'spreadsheet_url';
  static const _kLastSignedInEmail = 'last_signed_in_email';
  static const _kWebRefreshToken = 'web_refresh_token';
  static const _kWebPendingPkceVerifier = 'web_pending_pkce_verifier';
  static const _kWebPendingPkceState = 'web_pending_pkce_state';
  static const _kDismissedSuggestionSignatures =
      'dismissed_suggestion_signatures_v1';
  static const _kRecentSuggestions = 'recent_suggestions_v1';
  static const _kTemporaryDayIds = 'temporary_day_ids_v1';
  static const _kWorkoutPlans = 'workout_plans_v1';
  static const _kPlanEnabledDayIds = 'plan_enabled_day_ids_v1';
  static const _kXpDecaySince = 'xp_decay_since_v1';
  static const _kLastLeagueName = 'last_league_name_v1';
  static const _kSharedTimes = 'shared_state_times_v1';
  static const _kPendingVisitDeletes = 'pending_visit_deletes_v1';
  static const _kPendingDayDeletes = 'pending_day_deletes_v1';
  static const _kPendingDayUpdates = 'pending_day_updates_v1';
  static const _kPendingWeightDeletes = 'pending_weight_deletes_v1';
  static const _kExerciseTombstones = 'exercise_tombstones_v1';
  static const _kAskedNotificationPermission =
      'asked_notification_permission_v1';
  static const _kPendingSuggestions = 'pending_suggestions_v1';

  /// How long a shown suggestion stays "recent" for cooldown/variety
  /// purposes — see [recordSuggestionShown].
  static const int recentSuggestionCooldownDays = 10;

  /// Oldest records are pruned past this so the pref doesn't grow forever.
  static const int recentSuggestionsCap = 200;
  static const _kAppDisplayName = 'app_display_name';
  static const _kAppBarColor = 'color_app_bar';
  static const _kBackgroundColor = 'color_background';
  static const _kDashboardButtonsColor = 'color_dashboard_buttons';
  static const _kLogWorkoutHeroColor = 'color_log_workout_hero';
  static const _kWorkoutDraft = 'workout_draft';
  static const _kDefaultRepRangeLow = 'default_rep_range_low';
  static const _kDefaultRepRangeHigh = 'default_rep_range_high';
  static const _kDefaultSetCount = 'default_set_count';
  static const _kHasSeededWorkoutDays = 'has_seeded_workout_days';
  static const _kHasCleanedUpDuplicateWorkoutDays =
      'has_cleaned_up_duplicate_workout_days';
  static const _kHasBackfilledWorkoutDaySortOrder =
      'has_backfilled_workout_day_sort_order';
  static const _kAutoThemeRotationEnabled = 'auto_theme_rotation_enabled';
  static const _kLastAutoThemeChangeDate = 'last_auto_theme_change_date';
  static const _kHeightCm = 'height_cm';
  static const _kTrainingStartDate = 'training_start_date';
  static const _kPersonalRecords = 'personal_records_v1';
  static const _kBiologicalSex = 'biological_sex';
  static const _kBirthDate = 'birth_date';
  static const _kHasMigratedToLocalDb = 'has_migrated_to_local_db_v1';
  static const _kHasSeededDefaultExerciseData =
      'has_seeded_default_exercise_data_v1';
  static const _kHasResetCuratedMuscleGroups =
      'has_reset_curated_muscle_groups_v1';
  static const _kHasDismissedProfilePrompt = 'has_dismissed_profile_prompt';

  static Future<AppSettingsService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettingsService(prefs);
  }

  String? get spreadsheetId => _prefs.getString(_kSpreadsheetId);
  String? get spreadsheetUrl => _prefs.getString(_kSpreadsheetUrl);
  String? get lastSignedInEmail => _prefs.getString(_kLastSignedInEmail);

  /// The account signed in before the current one, when they differ — lets
  /// the app tell that the data on the phone came from someone else.
  String? get previousSignedInEmail =>
      _prefs.getString('previous_signed_in_email');

  /// Records a successful sign-in, keeping the account it replaced.
  Future<void> rememberSignIn(String email) async {
    final old = lastSignedInEmail;
    if (old != null && old != email) {
      await _prefs.setString('previous_signed_in_email', old);
    }
    await _prefs.setString(_kLastSignedInEmail, email);
  }

  Future<void> setSpreadsheet({required String id, required String url}) async {
    await _prefs.setString(_kSpreadsheetId, id);
    await _prefs.setString(_kSpreadsheetUrl, url);
  }

  Future<void> clearSpreadsheet() async {
    await _prefs.remove(_kSpreadsheetId);
    await _prefs.remove(_kSpreadsheetUrl);
  }

  Future<void> setLastSignedInEmail(String? email) async {
    if (email == null) {
      await _prefs.remove(_kLastSignedInEmail);
    } else {
      await _prefs.setString(_kLastSignedInEmail, email);
    }
  }

  /// Web only: the OAuth refresh token from the hand-rolled PKCE flow (see
  /// `GoogleWebOAuthClient`), persisted in the PWA's own local storage so a
  /// fresh access token can be silently minted on every launch without
  /// depending on Safari's (often-blocked) cross-site cookie check.
  String? get webRefreshToken => _prefs.getString(_kWebRefreshToken);

  Future<void> setWebRefreshToken(String? token) async {
    if (token == null) {
      await _prefs.remove(_kWebRefreshToken);
    } else {
      await _prefs.setString(_kWebRefreshToken, token);
    }
  }

  /// Web only: the PKCE code verifier and CSRF state stashed just before
  /// navigating away to Google's consent screen, so they survive the
  /// full-page round trip and can be checked/consumed on return.
  String? get webPendingPkceVerifier =>
      _prefs.getString(_kWebPendingPkceVerifier);
  String? get webPendingPkceState => _prefs.getString(_kWebPendingPkceState);

  Future<void> setWebPendingPkce({
    required String verifier,
    required String state,
  }) async {
    await _prefs.setString(_kWebPendingPkceVerifier, verifier);
    await _prefs.setString(_kWebPendingPkceState, state);
  }

  Future<void> clearWebPendingPkce() async {
    await _prefs.remove(_kWebPendingPkceVerifier);
    await _prefs.remove(_kWebPendingPkceState);
  }

  String get appDisplayName =>
      _prefs.getString(_kAppDisplayName) ?? kDefaultAppDisplayName;

  Future<void> setAppDisplayName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == kDefaultAppDisplayName) {
      await _prefs.remove(_kAppDisplayName);
    } else {
      await _prefs.setString(_kAppDisplayName, trimmed);
    }
  }

  AppColors get appColors => AppColors(
    appBar: Color(
      _prefs.getInt(_kAppBarColor) ?? AppColors.kDefaultAppBar.toARGB32(),
    ),
    background: Color(
      _prefs.getInt(_kBackgroundColor) ??
          AppColors.kDefaultBackground.toARGB32(),
    ),
    dashboardButtons: Color(
      _prefs.getInt(_kDashboardButtonsColor) ??
          AppColors.kDefaultDashboardButtons.toARGB32(),
    ),
    logWorkoutHero: Color(
      _prefs.getInt(_kLogWorkoutHeroColor) ??
          AppColors.kDefaultLogWorkoutHero.toARGB32(),
    ),
  );

  Future<void> setAppBarColor(Color color) =>
      _prefs.setInt(_kAppBarColor, color.toARGB32());
  Future<void> setBackgroundColor(Color color) =>
      _prefs.setInt(_kBackgroundColor, color.toARGB32());
  Future<void> setDashboardButtonsColor(Color color) =>
      _prefs.setInt(_kDashboardButtonsColor, color.toARGB32());
  Future<void> setLogWorkoutHeroColor(Color color) =>
      _prefs.setInt(_kLogWorkoutHeroColor, color.toARGB32());

  Future<void> resetColors() async {
    await _prefs.remove(_kAppBarColor);
    await _prefs.remove(_kBackgroundColor);
    await _prefs.remove(_kDashboardButtonsColor);
    await _prefs.remove(_kLogWorkoutHeroColor);
  }

  /// Everything under the Settings screen's "Appearance" section: the
  /// theme colors plus the app's display name and auto-rotation toggle.
  Future<void> resetAppearance() async {
    await resetColors();
    await setAppDisplayName(kDefaultAppDisplayName);
    await setAutoThemeRotationEnabled(false);
  }

  /// Everything under the Settings screen's "Profile" section — used only
  /// for the Stats tab's BMI/BMR calculations, so resetting just clears
  /// them back to "not set" rather than to any particular value.
  Future<void> resetProfileInfo() async {
    await setHeightCm(null);
    await setTrainingStartDate(null);
    await setBiologicalSex(null);
    await setBirthDate(null);
  }

  /// The fallback suggested rep range/set count shown for an exercise with
  /// no history and no curated suggestion of its own (see
  /// [defaultRepRangeLow]/[defaultRepRangeHigh]/[defaultSetCount]) —
  /// resetting reverts to the app's built-in [kDefaultRepRangeLow]/
  /// [kDefaultRepRangeHigh]/[kDefaultSetCount].
  Future<void> resetDefaultRepRange() async {
    await _prefs.remove(_kDefaultRepRangeLow);
    await _prefs.remove(_kDefaultRepRangeHigh);
    await _prefs.remove(_kDefaultSetCount);
  }

  /// Signatures of the form `'${kind.name}::$subjectName'` — a "Not now" on
  /// one suggestion kind for an exercise no longer suppresses unrelated
  /// kinds for that same exercise (unlike the old, coarser
  /// `name::isPlateaued` scheme this replaces).
  Set<String> get dismissedSuggestionSignatures =>
      (_prefs.getStringList(_kDismissedSuggestionSignatures) ?? const [])
          .toSet();

  Future<void> dismissSuggestion(SuggestionKind kind, String subjectName) async {
    final current = dismissedSuggestionSignatures;
    current.add('${kind.name}::$subjectName');
    await _prefs.setStringList(
      _kDismissedSuggestionSignatures,
      current.toList(),
    );
  }

  /// Workout-day ids marked "temporary" in Settings — done once in a while,
  /// so skipped by the widget's "Next" rotation. Local-only, like sortOrder.
  Set<String> get temporaryDayIds =>
      (_prefs.getStringList(_kTemporaryDayIds) ?? const []).toSet();

  Future<void> setTemporaryDayIds(Set<String> ids) async {
    await _prefs.setStringList(_kTemporaryDayIds, ids.toList());
    await _stamp(kSharedTempDays);
  }

  /// Pre-planned workouts per workout-day id (exercises, sets, rep
  /// range, optional weight). Local-only.
  Map<String, List<PlannedExercise>> get workoutPlans =>
      decodeWorkoutPlans(_prefs.getString(_kWorkoutPlans));

  Future<void> setWorkoutPlans(Map<String, List<PlannedExercise>> plans) async {
    await _prefs.setString(_kWorkoutPlans, encodeWorkoutPlans(plans));
    await _stamp(kSharedPlans);
  }

  /// Workout days whose plan the Log page is following (the toggle).
  Set<String> get planEnabledDayIds =>
      (_prefs.getStringList(_kPlanEnabledDayIds) ?? const []).toSet();

  Future<void> setPlanEnabledDayIds(Set<String> ids) async {
    await _prefs.setStringList(_kPlanEnabledDayIds, ids.toList());
    await _stamp(kSharedPlanDays);
  }

  /// When missed-week XP loss started counting — the first time this is
  /// read (i.e. the v5.0.0 install), never moved afterward, so old gaps in
  /// history are never charged retroactively.
  DateTime get xpDecaySince {
    final stored = DateTime.tryParse(_prefs.getString(_kXpDecaySince) ?? '');
    if (stored != null) return stored;
    final now = DateTime.now();
    _prefs.setString(_kXpDecaySince, now.toIso8601String());
    return now;
  }

  /// The league last seen by the league-change notifier — null before the
  /// first check, which then stores silently instead of notifying.
  String? get lastLeagueName => _prefs.getString(_kLastLeagueName);

  Future<void> setLastLeagueName(String name) async {
    await _prefs.setString(_kLastLeagueName, name);
    await _stamp(kSharedLeague);
  }

  // --- Settings shared between phones (see sync/shared_state.dart) ---

  Map<String, String> get _sharedTimes {
    try {
      final decoded = jsonDecode(_prefs.getString(_kSharedTimes) ?? '{}');
      return {
        for (final e in (decoded as Map).entries) '${e.key}': '${e.value}',
      };
    } catch (_) {
      return {};
    }
  }

  /// Called after a shared setting changes on this phone, so a sync can be
  /// scheduled right away (set by `AutoSync`).
  void Function()? onSharedChanged;

  /// Records that [key] was just changed on this phone.
  Future<void> _stamp(String key, [DateTime? at]) async {
    final times = _sharedTimes;
    times[key] = (at ?? DateTime.now()).toUtc().toIso8601String();
    await _prefs.setString(_kSharedTimes, jsonEncode(times));
    if (at == null) onSharedChanged?.call();
  }

  /// Visits deleted here whose removal from the sheet hasn't succeeded yet.
  /// Each entry is `visitId`; retried on every sync.
  List<String> get pendingVisitDeletes =>
      _prefs.getStringList(_kPendingVisitDeletes) ?? const [];

  Future<void> setPendingVisitDeletes(List<String> ids) => ids.isEmpty
      ? _prefs.remove(_kPendingVisitDeletes)
      : _prefs.setStringList(_kPendingVisitDeletes, ids);

  Future<void> _setList(String key, List<String> v) =>
      v.isEmpty ? _prefs.remove(key) : _prefs.setStringList(key, v);

  /// Workout days deleted / edited here, still to be written to the sheet.
  List<String> get pendingDayDeletes =>
      _prefs.getStringList(_kPendingDayDeletes) ?? const [];
  Future<void> setPendingDayDeletes(List<String> v) =>
      _setList(_kPendingDayDeletes, v);
  List<String> get pendingDayUpdates =>
      _prefs.getStringList(_kPendingDayUpdates) ?? const [];
  Future<void> setPendingDayUpdates(List<String> v) =>
      _setList(_kPendingDayUpdates, v);

  /// Body weight dates (yyyy-MM-dd) deleted here, still to leave the sheet.
  List<String> get pendingWeightDeletes =>
      _prefs.getStringList(_kPendingWeightDeletes) ?? const [];
  Future<void> setPendingWeightDeletes(List<String> v) =>
      _setList(_kPendingWeightDeletes, v);

  /// Exercises deleted (or added back) on any phone: lower-case name ->
  /// `[isoTime, deleted]`. Shared between phones so a delete reaches them
  /// all, and a later re-add wins over the delete.
  Map<String, List<Object>> get exerciseTombstones {
    try {
      final decoded = jsonDecode(_prefs.getString(_kExerciseTombstones) ?? '{}');
      return {
        for (final e in (decoded as Map).entries)
          '${e.key}': List<Object>.from(e.value as List),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _markExercise(String name, bool deleted) async {
    final map = exerciseTombstones;
    map[name.toLowerCase()] = [
      DateTime.now().toUtc().toIso8601String(),
      deleted,
    ];
    await _prefs.setString(_kExerciseTombstones, jsonEncode(map));
    await _stamp(kSharedTombstones);
  }

  Future<void> markExerciseDeleted(String name) => _markExercise(name, true);
  Future<void> markExerciseRestored(String name) => _markExercise(name, false);

  /// Names whose latest word is "deleted".
  Set<String> get deletedExerciseNames => {
    for (final e in exerciseTombstones.entries)
      if (e.value.length > 1 && e.value[1] == true) e.key,
  };

  /// Records the time a newer day order arrived from the sheet.
  Future<void> adoptDayOrderTime(DateTime at) => _stamp(kSharedDayOrder, at);

  /// Stamps the workout-day order as changed on this phone.
  Future<void> markDayOrderChanged() => _stamp(kSharedDayOrder);

  /// When the day order last changed here (epoch if never).
  DateTime get dayOrderTime =>
      DateTime.tryParse(_sharedTimes[kSharedDayOrder] ?? '') ??
      DateTime.utc(1970);

  /// This phone's current value of every shared setting, with the time it
  /// last changed here (never changed on this phone = the epoch, so any
  /// edit made elsewhere wins).
  Map<String, SharedItem> get sharedItems {
    final times = _sharedTimes;
    DateTime timeOf(String key) =>
        DateTime.tryParse(times[key] ?? '') ?? DateTime.utc(1970);
    final planDays = planEnabledDayIds.toList()..sort();
    final tempDays = temporaryDayIds.toList()..sort();
    return {
      kSharedPlans: SharedItem(
        encodeWorkoutPlans(workoutPlans),
        timeOf(kSharedPlans),
      ),
      kSharedPlanDays: SharedItem(jsonEncode(planDays), timeOf(kSharedPlanDays)),
      kSharedTempDays: SharedItem(jsonEncode(tempDays), timeOf(kSharedTempDays)),
      kSharedDefaults: SharedItem(
        jsonEncode([
          defaultRepRangeLow,
          defaultRepRangeHigh,
          defaultSetCount,
        ]),
        timeOf(kSharedDefaults),
      ),
      kSharedXpSince: SharedItem(
        xpDecaySince.toIso8601String(),
        timeOf(kSharedXpSince),
      ),
      if (lastLeagueName != null)
        kSharedLeague: SharedItem(lastLeagueName!, timeOf(kSharedLeague)),
      kSharedTombstones: SharedItem(
        jsonEncode(exerciseTombstones),
        timeOf(kSharedTombstones),
      ),
    };
  }

  /// Writes a value that arrived from the sheet, keeping its own time.
  Future<void> applySharedItem(String key, SharedItem item) async {
    try {
      switch (key) {
        case kSharedPlans:
          await _prefs.setString(_kWorkoutPlans, item.value);
        case kSharedPlanDays:
          await _prefs.setStringList(_kPlanEnabledDayIds, [
            for (final v in jsonDecode(item.value) as List) '$v',
          ]);
        case kSharedTempDays:
          await _prefs.setStringList(_kTemporaryDayIds, [
            for (final v in jsonDecode(item.value) as List) '$v',
          ]);
        case kSharedDefaults:
          final v = (jsonDecode(item.value) as List).cast<num>();
          await _prefs.setInt(_kDefaultRepRangeLow, v[0].toInt());
          await _prefs.setInt(_kDefaultRepRangeHigh, v[1].toInt());
          await _prefs.setInt(_kDefaultSetCount, v[2].toInt());
        case kSharedXpSince:
          await _prefs.setString(_kXpDecaySince, item.value);
        case kSharedLeague:
          await _prefs.setString(_kLastLeagueName, item.value);
        case kSharedTombstones:
          await _prefs.setString(_kExerciseTombstones, item.value);
        default:
          return;
      }
      await _stamp(key, item.time);
    } catch (_) {
      // A value this version can't read is ignored, never crashes a sync.
    }
  }

  /// Whether the Android 13+ notification permission prompt was already
  /// shown once — never re-prompted after that.
  bool get hasAskedNotificationPermission =>
      _prefs.getBool(_kAskedNotificationPermission) ?? false;

  Future<void> setHasAskedNotificationPermission() =>
      _prefs.setBool(_kAskedNotificationPermission, true);

  /// Suggestions actually shown to the user recently — drives per-kind
  /// cooldown/variety in [AnalysisEngine.analyze] (`recentlySuggestedKinds`)
  /// so the same nudge doesn't repeat every session. Recorded once, at
  /// display time (see `SuggestionCard`), not whenever the engine merely
  /// computes a candidate.
  List<RecentSuggestionRecord> get recentSuggestions {
    final raw = _prefs.getString(_kRecentSuggestions);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final e in list)
          RecentSuggestionRecord.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> recordSuggestionShown(
    SuggestionKind kind,
    String subjectName, {
    String? detail,
  }) async {
    final updated = [
      ...recentSuggestions,
      RecentSuggestionRecord(
        kind: kind,
        subjectName: subjectName,
        detail: detail,
        shownAt: DateTime.now(),
      ),
    ];
    final trimmed = updated.length > recentSuggestionsCap
        ? updated.sublist(updated.length - recentSuggestionsCap)
        : updated;
    await _prefs.setString(
      _kRecentSuggestions,
      jsonEncode([for (final r in trimmed) r.toJson()]),
    );
  }

  /// Suggestions the user has accepted but not yet consumed — one per
  /// exercise name (accepting a new one for the same exercise overwrites
  /// the old one). Consulted by `log_workout_screen.dart` when starting a
  /// new entry for that exercise, or (for [SuggestionKind.changeExercise])
  /// when building a day's exercise list. See `PendingSuggestionsNotifier`.
  Map<String, PendingSuggestion> get pendingSuggestions {
    final raw = _prefs.getString(_kPendingSuggestions);
    if (raw == null) return const {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in map.entries)
          entry.key: PendingSuggestion.fromJson(
            entry.value as Map<String, dynamic>,
          ),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> setPendingSuggestions(
    Map<String, PendingSuggestion> suggestions,
  ) => _prefs.setString(
    _kPendingSuggestions,
    jsonEncode({
      for (final e in suggestions.entries) e.key: e.value.toJson(),
    }),
  );

  /// The single in-progress "Log workout" draft, as JSON — overwritten on
  /// every change (only one draft exists at a time) so a session survives
  /// leaving the screen before finally publishing it.
  String? get workoutDraftJson => _prefs.getString(_kWorkoutDraft);

  Future<void> setWorkoutDraft(String json) =>
      _prefs.setString(_kWorkoutDraft, json);

  Future<void> clearWorkoutDraft() => _prefs.remove(_kWorkoutDraft);

  int get defaultRepRangeLow =>
      _prefs.getInt(_kDefaultRepRangeLow) ?? kDefaultRepRangeLow;
  int get defaultRepRangeHigh =>
      _prefs.getInt(_kDefaultRepRangeHigh) ?? kDefaultRepRangeHigh;
  int get defaultSetCount =>
      _prefs.getInt(_kDefaultSetCount) ?? kDefaultSetCount;

  Future<void> setDefaultRepRangeLow(int value) async {
    await _prefs.setInt(_kDefaultRepRangeLow, value);
    await _stamp(kSharedDefaults);
  }

  Future<void> setDefaultRepRangeHigh(int value) async {
    await _prefs.setInt(_kDefaultRepRangeHigh, value);
    await _stamp(kSharedDefaults);
  }

  Future<void> setDefaultSetCount(int value) async {
    await _prefs.setInt(_kDefaultSetCount, value);
    await _stamp(kSharedDefaults);
  }

  /// Guards the one-time Push/Pull/Legs/Full Body seed done in `main()`
  /// before the local `workout_day_defs` table has any rows — set before
  /// the seed write, not after, so a crash mid-write can never re-seed a
  /// duplicate set of rows on next launch.
  bool get hasSeededWorkoutDays =>
      _prefs.getBool(_kHasSeededWorkoutDays) ?? false;

  Future<void> setHasSeededWorkoutDays(bool value) =>
      _prefs.setBool(_kHasSeededWorkoutDays, value);

  /// Guards the one-time startup sweep (`SnapshotNotifier
  /// .cleanupDuplicateWorkoutDays`) that merges and deletes any duplicate
  /// `WorkoutDays` rows left over from before [hasSeededWorkoutDays] existed.
  bool get hasCleanedUpDuplicateWorkoutDays =>
      _prefs.getBool(_kHasCleanedUpDuplicateWorkoutDays) ?? false;

  Future<void> setHasCleanedUpDuplicateWorkoutDays(bool value) =>
      _prefs.setBool(_kHasCleanedUpDuplicateWorkoutDays, value);

  /// Guards the one-time startup backfill (in `main()`) that pins each
  /// pre-existing `workout_day_defs` row's current list position as its new
  /// `sort_order` column — added in schema v4, where every row otherwise
  /// starts at the column's `DEFAULT 0`.
  bool get hasBackfilledWorkoutDaySortOrder =>
      _prefs.getBool(_kHasBackfilledWorkoutDaySortOrder) ?? false;

  Future<void> setHasBackfilledWorkoutDaySortOrder(bool value) =>
      _prefs.setBool(_kHasBackfilledWorkoutDaySortOrder, value);

  bool get autoThemeRotationEnabled =>
      _prefs.getBool(_kAutoThemeRotationEnabled) ?? false;

  Future<void> setAutoThemeRotationEnabled(bool value) =>
      _prefs.setBool(_kAutoThemeRotationEnabled, value);

  /// yyyy-mm-dd of the last automatic theme rotation, or null if it's never
  /// run — compared against today's date so it fires at most once per day.
  String? get lastAutoThemeChangeDate =>
      _prefs.getString(_kLastAutoThemeChangeDate);

  Future<void> setLastAutoThemeChangeDate(String value) =>
      _prefs.setString(_kLastAutoThemeChangeDate, value);

  /// Height in cm, used only for the Stats tab's BMI row — null until the
  /// user enters one in Settings.
  double? get heightCm => _prefs.getDouble(_kHeightCm);

  Future<void> setHeightCm(double? value) async {
    if (value == null) {
      await _prefs.remove(_kHeightCm);
    } else {
      await _prefs.setDouble(_kHeightCm, value);
    }
  }

  /// User-declared "I started working out on this date", used for the
  /// Stats tab's training-duration display. Overrides the app-logged
  /// [workingOutSince] fallback, since the user may have trained for years
  /// before ever logging a workout in this app. Null until set in Settings.
  DateTime? get trainingStartDate {
    final raw = _prefs.getString(_kTrainingStartDate);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> setTrainingStartDate(DateTime? value) async {
    if (value == null) {
      await _prefs.remove(_kTrainingStartDate);
    } else {
      await _prefs.setString(
        _kTrainingStartDate,
        DateTime(value.year, value.month, value.day).toIso8601String(),
      );
    }
  }

  /// User-logged PRs for the Stats tab's Records card — manually entered
  /// only, never auto-detected from logged sets.
  List<PersonalRecord> get personalRecords {
    final raw = _prefs.getString(_kPersonalRecords);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final e in list)
          PersonalRecord.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _setPersonalRecords(List<PersonalRecord> records) =>
      _prefs.setString(
        _kPersonalRecords,
        jsonEncode([for (final r in records) r.toJson()]),
      );

  Future<void> addPersonalRecord(PersonalRecord record) =>
      _setPersonalRecords([...personalRecords, record]);

  Future<void> deletePersonalRecord(String id) => _setPersonalRecords(
    personalRecords.where((r) => r.id != id).toList(),
  );

  /// Used only for the Stats tab's maintenance-calorie calculator (Mifflin-
  /// St Jeor BMR). Null until set in Settings.
  BiologicalSex? get biologicalSex {
    final raw = _prefs.getString(_kBiologicalSex);
    if (raw == null) return null;
    for (final sex in BiologicalSex.values) {
      if (sex.name == raw) return sex;
    }
    return null;
  }

  Future<void> setBiologicalSex(BiologicalSex? value) async {
    if (value == null) {
      await _prefs.remove(_kBiologicalSex);
    } else {
      await _prefs.setString(_kBiologicalSex, value.name);
    }
  }

  /// Used only for the Stats tab's maintenance-calorie calculator (age, for
  /// Mifflin-St Jeor BMR). Null until set in Settings.
  DateTime? get birthDate {
    final raw = _prefs.getString(_kBirthDate);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> setBirthDate(DateTime? value) async {
    if (value == null) {
      await _prefs.remove(_kBirthDate);
    } else {
      await _prefs.setString(
        _kBirthDate,
        DateTime(value.year, value.month, value.day).toIso8601String(),
      );
    }
  }

  /// Guards the one-time v3.0.0 upgrade migration (drain the pending sync
  /// queue, then import/reconcile from the sheet if one's connected) — set
  /// only after both steps succeed, so a kill mid-migration safely retries
  /// on next launch.
  bool get hasMigratedToLocalDb =>
      _prefs.getBool(_kHasMigratedToLocalDb) ?? false;

  Future<void> setHasMigratedToLocalDb(bool value) =>
      _prefs.setBool(_kHasMigratedToLocalDb, value);

  /// Guards the one-time curated-starter-exercise rep-range/set-count seed
  /// (see `seedDefaultExerciseData`) — set only after it completes, so a
  /// kill mid-seed safely retries on next launch rather than leaving some
  /// exercises half-filled forever.
  bool get hasSeededDefaultExerciseData =>
      _prefs.getBool(_kHasSeededDefaultExerciseData) ?? false;

  Future<void> setHasSeededDefaultExerciseData(bool value) =>
      _prefs.setBool(_kHasSeededDefaultExerciseData, value);

  /// Guards the one-time reset of curated exercises' muscle groups back to
  /// the default package's values (see `resetCuratedMuscleGroups`) — fixes
  /// local data already corrupted by the sheet-sync bug in
  /// `ExerciseDao.upsert` before it was patched. Set only after it
  /// completes, so a kill mid-reset safely retries on next launch.
  bool get hasResetCuratedMuscleGroups =>
      _prefs.getBool(_kHasResetCuratedMuscleGroups) ?? false;

  Future<void> setHasResetCuratedMuscleGroups(bool value) =>
      _prefs.setBool(_kHasResetCuratedMuscleGroups, value);

  /// Set once the user taps "Skip for now" or "Done" on the cold-start
  /// profile-completeness prompt (see `showProfileInfoPrompt`) — stops it
  /// from reappearing on every launch even if some fields are still unset.
  bool get hasDismissedProfilePrompt =>
      _prefs.getBool(_kHasDismissedProfilePrompt) ?? false;

  Future<void> setHasDismissedProfilePrompt(bool value) =>
      _prefs.setBool(_kHasDismissedProfilePrompt, value);
}
