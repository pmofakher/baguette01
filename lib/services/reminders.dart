import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class Reminders {
  static final plugin = FlutterLocalNotificationsPlugin();
  static Future<void>? _ready;
  static Future<void> initialize() => _ready ??= _initialize();
  static Future<void> _initialize() async {
    tzdata.initializeTimeZones();
    await plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification')));
  }

  static int id(String value) =>
      value.codeUnits.fold<int>(17, (a, b) => (a * 31 + b) & 0x7fffffff);
  static const details = NotificationDetails(
      android: AndroidNotificationDetails(
          'baguette_reminders', 'یادآوری‌های باگت',
          channelDescription: 'قسط، چک و برنامه‌های مالی',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private));

  static Future<bool> permissions() async {
    await initialize();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final allowed = await android?.requestNotificationsPermission() ?? true;
    if (allowed) await android?.requestExactAlarmsPermission();
    return allowed;
  }

  static Future<bool> allowed() async {
    await initialize();
    return await plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.areNotificationsEnabled() ??
        true;
  }

  static Future<void> schedule(String key, String title, DateTime date,
      {String language = 'fa'}) async {
    await initialize();
    await plugin.cancel(id(key));
    if (!date.isAfter(DateTime.now())) return;
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final exact = await android?.canScheduleExactNotifications() ?? false;
    await plugin.zonedSchedule(id(key), language == 'en' ? 'Reminder' : 'وقتشه',
        title, tz.TZDateTime.from(date.toUtc(), tz.UTC), details,
        payload: key,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle);
  }

  static Future<void> reconcile(
      String profile, Map<String, ({String title, DateTime date})> desired,
      {String language = 'fa'}) async {
    await initialize();
    for (final item in await plugin.pendingNotificationRequests()) {
      final key = item.payload;
      if (key != null &&
          key.startsWith('$profile-') &&
          !desired.containsKey(key)) {
        await plugin.cancel(item.id);
      }
    }
    for (final item in desired.entries) {
      await schedule(item.key, item.value.title, item.value.date,
          language: language);
    }
  }

  static Future<void> cancel(String key) async {
    await initialize();
    await plugin.cancel(id(key));
  }

  static Future<void> show(String key, String title, String body) async {
    await initialize();
    await plugin.show(id(key), title, body, details);
  }
}
