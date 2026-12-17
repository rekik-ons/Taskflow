import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'preferences.dart';
import 'stub.dart' if (dart.library.js_interop) 'browser.dart' as browser;

class Delivery {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool ready = false;
  static bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const details = NotificationDetails(android:AndroidNotificationDetails(
    'taskly_reminders','Taskly reminders', importance: Importance.high,
    priority: Priority.high));

  static Future<void> init() async {
    if (ready) return;
    await plugin.initialize(const InitializationSettings(
      android:AndroidInitializationSettings('ic_taskly')));
    ready = true;
  }

  static Future<bool> request() async {
    if (kIsWeb) return browser.request();
    if (!android) return false;
    await init();
    final platform = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await platform?.requestNotificationsPermission() ?? false;
  }

  static Future<bool> test() async {
    const text = 'Your reminders are enabled.';
    if (kIsWeb) return browser.notify('Taskly',text,'test');
    if (!android) return false;
    await init();
    final platform = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (await platform?.areNotificationsEnabled() != true) return false;
    await plugin.show(0,'Taskly',text,details);
    return true;
  }

  static bool send(Notice n) {
    if (!kIsWeb) return true;
    try {
      return browser.notify(n.title,n.body,n.key);
    } catch (_) {
      return false;
    }
  }

  // Serialize updates so a rapid edit followed by deletion cannot leave a stale alarm.
  static Future<void> _tail = Future.value();
  static Future<void> reconcile(List<Notice> queue) {
    if (!android) return Future.value();
    final next = _tail.then((_) => _sync(queue));
    _tail = next.catchError((Object _) {});
    return next;
  }

  static Future<void> _sync(List<Notice> queue) async {
    await init();
    final pending = await plugin.pendingNotificationRequests();
    final wanted = {for (final n in queue.take(200)) n.signature:n};
    final used = <int>{0};
    for (final old in pending) {
      if (wanted.remove(old.payload) != null) {
        used.add(old.id);
      } else {
        await plugin.cancel(old.id);
      }
    }
    var id = 1;
    for (final n in wanted.values) {
      if (!n.at.isAfter(DateTime.now())) continue;
      while (used.contains(id)) { id++; }
      await plugin.zonedSchedule(id++, n.title, n.body,
        tz.TZDateTime.from(n.at, tz.UTC), details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload:n.signature);
    }
  }
}
