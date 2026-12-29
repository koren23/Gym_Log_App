import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Several Google accounts on one phone, each with its own data.
///
/// An account owns a database file and a set of settings (its sheet, plans,
/// temporary days, defaults, XP start, league, draft, queued syncs,
/// suggestions ...). Only the active account's settings live in the normal
/// preference keys; the others are parked inside the account list and
/// swapped back in on [activate]. Themes, profile (height etc.) and the
/// notification choice are the same for every account.
class AccountEntry {
  AccountEntry({
    required this.email,
    required this.dbFile,
    this.saved = const {},
    this.hidden = false,
  });

  /// Lower-case Google email; empty for the data that was on the phone
  /// before any account was connected ("This phone").
  final String email;
  final String dbFile;

  /// Parked settings (only filled while the account is not active).
  final Map<String, Object> saved;

  /// Removed from the list but kept: signing in with it again restores it.
  final bool hidden;

  AccountEntry copyWith({Map<String, Object>? saved, bool? hidden}) =>
      AccountEntry(
        email: email,
        dbFile: dbFile,
        saved: saved ?? this.saved,
        hidden: hidden ?? this.hidden,
      );

  Map<String, dynamic> toJson() => {
    'email': email,
    'dbFile': dbFile,
    'hidden': hidden,
    'saved': saved,
  };

  factory AccountEntry.fromJson(Map<String, dynamic> json) => AccountEntry(
    email: json['email'] as String,
    dbFile: json['dbFile'] as String,
    hidden: json['hidden'] as bool? ?? false,
    saved: {
      for (final e in ((json['saved'] as Map?) ?? const {}).entries)
        '${e.key}': e.value as Object,
    },
  );
}

/// The settings that belong to one account (see [AccountEntry]).
const List<String> kAccountScopedKeys = [
  'spreadsheet_id',
  'spreadsheet_url',
  'workout_plans_v1',
  'plan_enabled_day_ids_v1',
  'temporary_day_ids_v1',
  'default_rep_range_low',
  'default_rep_range_high',
  'default_set_count',
  'xp_decay_since_v1',
  'last_league_name_v1',
  'shared_state_times_v1',
  'workout_draft',
  'has_seeded_workout_days',
  'has_cleaned_up_duplicate_workout_days',
  'has_backfilled_workout_day_sort_order',
  'has_migrated_to_local_db_v1',
  'has_seeded_default_exercise_data_v1',
  'has_reset_curated_muscle_groups_v1',
  'pending_sync_queue_v1',
  'pending_visit_deletes_v1',
  'pending_day_deletes_v1',
  'pending_day_updates_v1',
  'pending_weight_deletes_v1',
  'exercise_tombstones_v1',
  'recent_suggestions_v1',
  'pending_suggestions_v1',
  'dismissed_suggestion_signatures_v1',
  'personal_records_v1',
];

/// The database file the app has always used — the first account keeps it,
/// so nobody's existing data moves.
const String kFirstDbFile = 'gym_tracker.db';

class AccountsService {
  AccountsService(this._prefs);

  final SharedPreferences _prefs;

  static const _kAccounts = 'accounts_v1';
  static const _kActive = 'active_account_v1';

  List<AccountEntry> get all {
    final raw = _prefs.getString(_kAccounts);
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          AccountEntry.fromJson(e as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  /// Accounts shown in Settings.
  List<AccountEntry> get visible => [
    for (final a in all)
      if (!a.hidden) a,
  ];

  /// Email of the active account; null when none has been registered yet.
  String? get activeEmail => _prefs.getString(_kActive);

  bool get hasAccounts => all.isNotEmpty;

  /// The database file to open at startup.
  String get activeDbFile {
    final email = activeEmail;
    for (final a in all) {
      if (a.email == email) return a.dbFile;
    }
    return kFirstDbFile;
  }

  Future<void> _write(List<AccountEntry> accounts) => _prefs.setString(
    _kAccounts,
    jsonEncode([for (final a in accounts) a.toJson()]),
  );

  static String normalise(String email) => email.trim().toLowerCase();

  Map<String, Object> _captureScoped() {
    final out = <String, Object>{};
    for (final key in kAccountScopedKeys) {
      final v = _prefs.get(key);
      if (v != null) out[key] = v is List ? List<String>.from(v) : v;
    }
    return out;
  }

  Future<void> _replaceScoped(Map<String, Object> values) async {
    for (final key in kAccountScopedKeys) {
      final v = values[key];
      if (v == null) {
        await _prefs.remove(key);
      } else if (v is String) {
        await _prefs.setString(key, v);
      } else if (v is int) {
        await _prefs.setInt(key, v);
      } else if (v is double) {
        await _prefs.setDouble(key, v);
      } else if (v is bool) {
        await _prefs.setBool(key, v);
      } else if (v is List) {
        await _prefs.setStringList(key, [for (final e in v) '$e']);
      }
    }
  }

  /// First account on this phone, and the data already here is theirs.
  Future<void> adoptCurrentData(String email) async {
    final e = normalise(email);
    await _write([AccountEntry(email: e, dbFile: kFirstDbFile)]);
    await _prefs.setString(_kActive, e);
  }

  /// First account on this phone, but the data already here is not theirs:
  /// it is kept as "This phone" and [email] starts empty. Returns the new
  /// account's database file.
  Future<String> keepCurrentDataSeparate(String email) async {
    final local = AccountEntry(
      email: '',
      dbFile: kFirstDbFile,
      saved: _captureScoped(),
    );
    await _write([local]);
    await _prefs.setString(_kActive, '');
    return create(email);
  }

  /// Adds (or un-hides) [email], makes it active and swaps in its settings.
  /// Returns the database file to open. The caller restarts the app's data
  /// layer afterwards.
  Future<String> create(String email) async {
    final e = normalise(email);
    final accounts = all;
    final existing = accounts.indexWhere((a) => a.email == e);
    if (existing >= 0) {
      accounts[existing] = accounts[existing].copyWith(hidden: false);
      await _write(accounts);
      return activate(e);
    }
    accounts.add(
      AccountEntry(
        email: e,
        dbFile: 'gym_tracker_${DateTime.now().millisecondsSinceEpoch}.db',
      ),
    );
    await _write(accounts);
    return activate(e);
  }

  /// Parks the active account's settings and swaps in [email]'s. Returns
  /// that account's database file.
  Future<String> activate(String email) async {
    final e = normalise(email);
    final accounts = all;
    final target = accounts.indexWhere((a) => a.email == e);
    if (target < 0) throw StateError('Unknown account $e');
    final current = activeEmail;
    if (current == e) return accounts[target].dbFile;

    final from = accounts.indexWhere((a) => a.email == current);
    if (from >= 0) {
      accounts[from] = accounts[from].copyWith(saved: _captureScoped());
    }
    await _replaceScoped(accounts[target].saved);
    accounts[target] = accounts[target].copyWith(saved: const {});
    await _write(accounts);
    await _prefs.setString(_kActive, e);
    return accounts[target].dbFile;
  }

  /// Hides [email] without deleting anything. If it was active, another
  /// account (or "This phone") takes over; returns that account's email, or
  /// null when [email] wasn't active.
  Future<String?> remove(String email) async {
    final e = normalise(email);
    final accounts = all;
    final i = accounts.indexWhere((a) => a.email == e);
    if (i < 0) return null;
    accounts[i] = accounts[i].copyWith(hidden: true);
    await _write(accounts);
    if (activeEmail != e) return null;
    final next = accounts.where((a) => !a.hidden && a.email != e).firstOrNull;
    if (next != null) {
      await activate(next.email);
      return next.email;
    }
    // Nothing else visible: bring back "This phone" or an empty profile.
    final local = accounts.where((a) => a.email.isEmpty).firstOrNull;
    if (local != null) {
      accounts[accounts.indexWhere((a) => a.email.isEmpty)] = local.copyWith(
        hidden: false,
      );
      await _write(accounts);
      await activate('');
      return '';
    }
    await create('');
    return '';
  }
}
