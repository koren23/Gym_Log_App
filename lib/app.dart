import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import 'core/app_page_route.dart';
import 'core/color_utils.dart';
import 'bootstrap.dart';
import 'providers/accounts_providers.dart';
import 'providers/auth_providers.dart';
import 'providers/auto_sync_provider.dart';
import 'providers/db_providers.dart';
import 'providers/local_history_providers.dart';
import 'providers/settings_providers.dart';
import 'providers/sheet_data_providers.dart';
import 'screens/body_weight/body_weight_entry_screen.dart';
import 'screens/log_workout/log_workout_screen.dart';
import 'screens/onboarding/sign_in_screen.dart';
import 'screens/root/main_shell.dart';
import 'services/db/default_exercise_data_seeder.dart';
import 'services/notifications/notification_service.dart';
import 'services/widget/home_widget_service.dart';
import 'widgets/profile_info_prompt.dart';

class GymTrackerApp extends ConsumerWidget {
  const GymTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Alive for the app's full lifetime — keeps the home-screen widget's
    // streak numbers in sync with every visit mutation, with no changes
    // needed at any of those call sites (see homeWidgetSyncProvider).
    ref.watch(homeWidgetSyncProvider);
    // Same lifetime: league-change notifications + the Saturday XP warning.
    ref.watch(leagueWatcherProvider);
    final colors = ref.watch(appColorsProvider);
    // Both light and dark theme presets share this one ThemeData — brightness
    // and text/icon tones are derived from the preset's own background color
    // rather than the phone's system setting, so a dark preset reads correctly
    // (light text on dark surfaces) and a light preset does too, regardless of
    // which the user picks.
    final isDarkBackground =
        ThemeData.estimateBrightnessForColor(colors.background) ==
        Brightness.dark;
    final brightness = isDarkBackground ? Brightness.dark : Brightness.light;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: colors.appBar,
      brightness: brightness,
    );
    // surfaceContainerHigh backs every "box" (Last few weeks, Push/Pull/Legs,
    // calendar day detail...). The Material-3 seed-generated tone doesn't
    // track our custom `background` color, so it's overridden here to always
    // read a touch brighter than whatever background the user picks —
    // otherwise some presets end up with boxes barely distinguishable from
    // the page behind them.
    final boxColor = lightenColor(colors.background, 0.08);
    return MaterialApp(
      title: "Koren's Gym Log",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: baseScheme.copyWith(surfaceContainerHigh: boxColor),
        brightness: brightness,
        useMaterial3: true,
        scaffoldBackgroundColor: colors.background,
        appBarTheme: AppBarTheme(
          backgroundColor: colors.appBar,
          foregroundColor: Colors.white,
          // Flutter's Material-3 AppBar already listens for bubbling scroll
          // notifications and raises `scrolledUnderElevation` automatically
          // once a tab's content scrolls — explicit `shadowColor` is the only
          // thing missing, since the default is transparent and the tint-only
          // effect barely shows against a custom solid background color.
          elevation: 0,
          scrolledUnderElevation: 4,
          shadowColor: Colors.black,
        ),
      ),
      // The theme itself (not the phone's system setting) decides light vs.
      // dark now, based on the picked preset's background — see above.
      themeMode: ThemeMode.light,
      home: const _RootScreen(),
    );
  }
}

class _RootScreen extends ConsumerStatefulWidget {
  const _RootScreen();

  @override
  ConsumerState<_RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends ConsumerState<_RootScreen>
    with WidgetsBindingObserver {
  // Audited: this already does the minimal-UI silent-auth sequence
  // correctly (attemptLightweightAuthentication -> authorizationForScopes,
  // both no-UI, cache-only), exactly once on cold start, and nothing in
  // this app invalidates the cached grant except the explicit Settings
  // "Sign out" button. The two-prompt sign-in flow (identity, then Sheets
  // access) below is a confirmed hard `google_sign_in`/Google Identity
  // Services limitation — separate consent surfaces on every platform, no
  // combined API exists — not something fixable from this app's code.
  // Don't re-investigate this as a mystery bug later.
  bool _attemptedSilentSignIn = false;

  // Set while the app swaps to the data of the account that just signed in.
  bool _switchingAccount = false;

  /// Whichever Google account signs in is the account whose data shows: its
  /// own data (and sheet) is swapped in automatically. A phone that has
  /// never had an account asks once whose data is already on it.
  Future<void> _useSignedInAccount(String email) async {
    final accounts = ref.read(accountsServiceProvider);
    try {
      if (!accounts.hasAccounts) {
        final previous = ref
            .read(appSettingsServiceProvider)
            .previousSignedInEmail
            ?.trim()
            .toLowerCase();
        final hasData = ref.read(appSettingsServiceProvider).spreadsheetId != null;
        if (!hasData || previous == null || previous == email) {
          await accounts.adoptCurrentData(email);
          if (mounted) setState(() => _switchingAccount = false);
          return;
        }
        final mine = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Whose data is on this phone?'),
            content: Text(
              'The workouts already here came from $previous. You just '
              'signed in as $email.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Keep it for $previous, start $email empty'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('It is $email\'s'),
              ),
            ],
          ),
        );
        if (mine == true) {
          await accounts.adoptCurrentData(email);
          if (mounted) setState(() => _switchingAccount = false);
          return;
        }
        await accounts.adoptCurrentData(previous);
      }
      final dbFile = await accounts.create(email);
      await AppBootstrap.restart(dbFile);
    } catch (_) {
      if (mounted) setState(() => _switchingAccount = false);
    }
  }

  // Set by a home-screen-widget tap (cold start via
  // `initiallyLaunchedFromHomeWidget`, or while already running via the
  // `widgetClicked` stream) — consumed the next time `build` reaches
  // MainShell. Host is `home`, `logworkout` or `logbodyweight`.
  Uri? _pendingWidgetUri;
  StreamSubscription<Uri?>? _widgetClickSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
      if (uri == null || !mounted) return;
      setState(() => _pendingWidgetUri = uri);
    });
    HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
      if (uri == null || !mounted) return;
      setState(() => _pendingWidgetUri = uri);
    });
  }

  void _openFromWidget(Uri uri) {
    final navigator = Navigator.of(context);
    // Start every widget tap from the main shell, so screens never pile up.
    navigator.popUntil((route) => route.isFirst);
    switch (uri.host) {
      case 'logworkout':
        final nextDay = ref.read(nextWorkoutDayProvider);
        navigator.push(
          AppPageRoute(builder: (_) => LogWorkoutScreen(initialDay: nextDay)),
        );
      case 'logbodyweight':
        navigator.push(
          AppPageRoute(builder: (_) => const BodyWeightEntryScreen()),
        );
      default:
        ref.read(homeTabRequestProvider.notifier).request();
    }
  }

  /// Back in the foreground: pick up whatever the other phone changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _migrationAttempted) {
      ref.read(autoSyncProvider).run();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _widgetClickSub?.cancel();
    super.dispose();
  }

  // Guards the one-time v3.0.0 upgrade migration (see
  // AppSettingsService.hasMigratedToLocalDb): only ever fired once per
  // app launch from here, right before MainShell is reachable either way
  // (no sheet ever connected, or a sheet connected and already signed in).
  bool _migrationAttempted = false;

  Future<void> _runMigrationIfNeeded() async {
    final settings = ref.read(appSettingsServiceProvider);
    if (settings.hasMigratedToLocalDb) {
      // Every later launch: catch up with the other phone on open.
      ref.read(autoSyncProvider).run(force: true);
      return;
    }
    try {
      final spreadsheetId = ref.read(spreadsheetIdProvider);
      if (spreadsheetId != null) {
        await ref.read(snapshotProvider.notifier).retryPendingSyncs();
        await ref.read(snapshotProvider.notifier).importFromSheet();
      }
      await settings.setHasMigratedToLocalDb(true);
    } catch (_) {
      // Best-effort — the flag stays unset, so this safely retries on the
      // next launch rather than ever being skipped.
    }
  }

  // Guards the one-time curated-starter-exercise rep-range/set-count seed
  // (see AppSettingsService.hasSeededDefaultExerciseData) — fired right
  // alongside the v3.0.0 migration above, same once-per-launch gating.
  bool _exerciseDataSeedAttempted = false;

  Future<void> _seedDefaultExerciseDataIfNeeded() async {
    final settings = ref.read(appSettingsServiceProvider);
    if (settings.hasSeededDefaultExerciseData) return;
    try {
      await seedDefaultExerciseData(ref.read(exerciseDaoProvider));
      // seedDefaultExerciseData writes straight to the DB via ExerciseDao,
      // bypassing LocalExercisesNotifier's cache — without this, every
      // screen reading allKnownExercisesProvider keeps the pre-seed snapshot
      // (no rep range/set count) until something unrelated happens to
      // invalidate it.
      await ref.read(localExercisesProvider.notifier).refresh();
      await settings.setHasSeededDefaultExerciseData(true);
    } catch (_) {
      // Best-effort — the flag stays unset, so this safely retries on the
      // next launch rather than ever being skipped.
    }
  }

  // Guards the one-time muscle-group reset (see
  // AppSettingsService.hasResetCuratedMuscleGroups) — fixes local data
  // already corrupted by the sheet-sync bug in ExerciseDao.upsert before it
  // was patched. Same once-per-launch gating as the migrations above.
  bool _muscleGroupResetAttempted = false;

  Future<void> _resetCuratedMuscleGroupsIfNeeded() async {
    final settings = ref.read(appSettingsServiceProvider);
    if (settings.hasResetCuratedMuscleGroups) return;
    try {
      await resetCuratedMuscleGroups(ref.read(exerciseDaoProvider));
      await ref.read(localExercisesProvider.notifier).refresh();
      await settings.setHasResetCuratedMuscleGroups(true);
    } catch (_) {
      // Best-effort — the flag stays unset, so this safely retries on the
      // next launch rather than ever being skipped.
    }
  }

  // Guards the one-time-per-launch profile-completeness prompt (see
  // `showProfileInfoPrompt`) — interactive, unlike the silent migrations
  // above, so it's only ever scheduled once MainShell is about to be
  // reachable, and only actually shown if the user hasn't already
  // dismissed it and something's still missing.
  bool _profilePromptAttempted = false;

  Future<void> _maybeShowProfileInfoPrompt() async {
    final settings = ref.read(appSettingsServiceProvider);
    if (settings.hasDismissedProfilePrompt) return;
    if (!profileIsIncomplete(settings)) return;
    if (!mounted) return;
    await showProfileInfoPrompt(context);
  }

  @override
  Widget build(BuildContext context) {
    // A connected sheet is optional (v3.0.0: local DB is the source of
    // truth) — only attempt sign-in/sheet access at all once the user has
    // actually set a spreadsheetId (via Settings). With no spreadsheetId,
    // fall straight through to MainShell so the app is fully usable offline
    // with no Google account involved.
    final spreadsheetId = ref.watch(spreadsheetIdProvider);
    if (spreadsheetId != null) {
      final authState = ref.watch(authStateProvider);
      if (!authState.isSignedIn || !authState.hasSheetsAccess) {
        if (!_attemptedSilentSignIn && !authState.isLoading) {
          _attemptedSilentSignIn = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.read(authStateProvider.notifier).signInSilently();
          });
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (authState.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return const SignInScreen();
      }
      // The data on screen belongs to one account; a different Google
      // account signed in must never read or write its sheet.
      final signedIn = authState.account?.email.trim().toLowerCase();
      if (signedIn != null && signedIn.isNotEmpty) {
        final accounts = ref.watch(accountsServiceProvider);
        if (accounts.activeEmail != signedIn) {
          if (!_switchingAccount) {
            _switchingAccount = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _useSignedInAccount(signedIn);
            });
          }
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
      }
    }

    if (!_migrationAttempted) {
      _migrationAttempted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runMigrationIfNeeded();
        ref.read(autoSyncProvider).startPeriodic();
      });
    }

    if (!_exerciseDataSeedAttempted) {
      _exerciseDataSeedAttempted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _seedDefaultExerciseDataIfNeeded();
      });
    }

    if (!_muscleGroupResetAttempted) {
      _muscleGroupResetAttempted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _resetCuratedMuscleGroupsIfNeeded();
      });
    }

    if (!_profilePromptAttempted) {
      _profilePromptAttempted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeShowProfileInfoPrompt();
      });
    }

    final widgetUri = _pendingWidgetUri;
    if (widgetUri != null) {
      _pendingWidgetUri = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _openFromWidget(widgetUri);
      });
    }

    return const MainShell();
  }
}
