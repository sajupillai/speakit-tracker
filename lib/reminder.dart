import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'sk.dart';

/// Students: a reminder at 7 pm on each of the next 7 days that has no update
/// yet. Rescheduled whenever the student saves, so a day already updated gets
/// no reminder. Works without a server (Firebase free plan).
class DailyReminder {
  DailyReminder._();
  static final DailyReminder instance = DailyReminder._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _last = '';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'speakit_daily',
      'Daily SpeakIt reminder',
      channelDescription: 'Reminds you to update your SpeakIt progress',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  Future<void> _init() async {
    if (_ready || kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_rc')));
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('Reminder init failed: $e');
    }
  }

  /// [updatedDates]: dates (yyyy-MM-dd) the student has already updated.
  Future<void> sync(Set<String> updatedDates) async {
    if (kIsWeb) return;
    await _init();
    if (!_ready) return;
    final now = DateTime.now();
    final days = [
      for (var i = 0; i < 7; i++) DateTime(now.year, now.month, now.day + i, 19),
    ].where((d) => d.isAfter(now) && !updatedDates.contains(dateKey(d))).toList();
    final key = days.map(dateKey).join(',');
    if (key == _last) return;
    _last = key;
    try {
      await _plugin.cancelAll();
      var id = 1;
      for (final d in days) {
        await _plugin.zonedSchedule(
          id: id++,
          scheduledDate: tz.TZDateTime.from(d, tz.local),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: 'SpeakIt: update today\'s progress',
          body: 'Open SpeakIt Tracker and mark today\'s practice.',
        );
      }
    } catch (e) {
      debugPrint('Reminder scheduling failed: $e');
    }
  }

  Future<void> cancelAll() async {
    if (kIsWeb || !_ready) return;
    _last = '';
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
