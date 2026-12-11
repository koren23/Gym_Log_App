import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../providers/settings_providers.dart';
import '../../providers/xp_providers.dart';
import '../analysis/stats_engine.dart';
import '../analysis/xp_engine.dart';
import '../settings/app_settings_service.dart';

/// Local (on-device) notifications for league changes and the Saturday
/// "last chance" XP warning. A no-op on web and anywhere but Android.
class NotificationService {
  NotificationService(this._settings);

  final AppSettingsService _settings;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool>? _ready;

  static const _leagueChangeId = 1;
  static const _weekWarningId = 2;

  /// `res/drawable/ic_stat_gym.xml` — a one-color silhouette, since Android
  /// draws only a small icon's alpha channel.
  static const _smallIcon = 'ic_stat_gym';

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'league',
      'League updates',
      channelDescription: 'Promotions, demotions and XP warnings',
      icon: _smallIcon,
      color: Color(0xFF347D46), // the app icon's green
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<bool> _ensureReady() => _ready ??= _init();

  Future<bool> _init() async {
    if (!_supported) return false;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_smallIcon),
        ),
      );
      if (!_settings.hasAskedNotificationPermission) {
        await _settings.setHasAskedNotificationPermission();
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> showLeagueChange(XpTier from, XpTier to) async {
    if (!await _ensureReady()) return;
    final promoted = kXpTiers.indexOf(to) > kXpTiers.indexOf(from);
    await _plugin.show(
      id: _leagueChangeId,
      title: promoted ? '🎉 Promoted!' : '😢 Demoted',
      body: promoted
          ? 'You climbed to ${to.icon} ${to.name} League. Keep it going!'
          : 'You dropped to ${to.icon} ${to.name} League. '
                'Log a workout to climb back.',
      notificationDetails: _details,
    );
  }

  /// (Re)schedules this week's Saturday-18:00 warning while the week is still
  /// workout-free, or cancels it once it's safe.
  Future<void> scheduleWeekWarning(XpState state, {DateTime? now}) async {
    if (!await _ensureReady()) return;
    await _plugin.cancel(id: _weekWarningId);
    if (state.atRiskThisWeek == 0) return;
    final today = now ?? DateTime.now();
    final monday = weekStartOf(today);
    final saturdayEvening = DateTime(
      monday.year,
      monday.month,
      monday.day + 6,
      18,
    );
    if (!saturdayEvening.isAfter(today)) return;
    final demotion = state.demotionAtRisk;
    await _plugin.zonedSchedule(
      id: _weekWarningId,
      // An absolute instant — no timezone-name lookup needed.
      scheduledDate: tz.TZDateTime.from(saturdayEvening, tz.UTC),
      title: '⏳ Last chance this week',
      body:
          '${state.week.count == 0 ? 'Work out today or lose' : "You're ${state.week.usual - state.week.count} short of your usual workouts — train today or lose"} '
          '${state.atRiskThisWeek} XP tomorrow'
          '${demotion == null ? '' : ' and drop to ${demotion.icon} ${demotion.name}'}.',
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(ref.watch(appSettingsServiceProvider)),
);

/// Alive for the app's lifetime (watched in `GymTrackerApp`): notifies on
/// every league change and keeps the Saturday warning in sync with this
/// week's workouts. The first check after install stores the league
/// silently, so updating the app never fires a notification by itself.
final leagueWatcherProvider = Provider<void>((ref) {
  ref.listen<XpState?>(xpProvider, (previous, next) {
    if (next == null) return;
    final settings = ref.read(appSettingsServiceProvider);
    final notifications = ref.read(notificationServiceProvider);
    final tier = next.tier;
    final lastName = settings.lastLeagueName;
    if (lastName != tier.name) {
      settings.setLastLeagueName(tier.name);
      final from = kXpTiers.where((t) => t.name == lastName).firstOrNull;
      if (from != null) notifications.showLeagueChange(from, tier);
    }
    notifications.scheduleWeekWarning(next);
  }, fireImmediately: true);
});
