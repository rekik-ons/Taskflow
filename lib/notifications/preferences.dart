import 'dart:convert';

class AlertPrefs {
  const AlertPrefs({this.system = false, this.tasks = true, this.daily = false,
    this.minutes = 480, this.upcoming = false});
  final bool system, tasks, daily, upcoming;
  final int minutes;

  AlertPrefs change({bool? system, bool? tasks, bool? daily, int? minutes,
      bool? upcoming}) => AlertPrefs(
    system: system ?? this.system, tasks: tasks ?? this.tasks,
    daily: daily ?? this.daily, minutes: minutes ?? this.minutes,
    upcoming: upcoming ?? this.upcoming,
  );

  String encode() => jsonEncode({'system':system,'tasks':tasks,'daily':daily,
    'minutes':minutes,'upcoming':upcoming});

  factory AlertPrefs.read(String? raw) {
    if (raw == null) return const AlertPrefs();
    try {
      final data = jsonDecode(raw) as Map;
      final minute = data['minutes'];
      return AlertPrefs(system:data['system'] == true, tasks:data['tasks'] != false,
        daily:data['daily'] == true, upcoming:data['upcoming'] == true,
        minutes:minute is int && minute >= 0 && minute < 1440 ? minute : 480);
    } catch (_) {
      return const AlertPrefs();
    }
  }

  DateTime on(DateTime day) => DateTime(day.year,day.month,day.day,0,minutes);
}

class Notice {
  const Notice(this.key, this.title, this.body, this.at);
  final String key, title, body;
  final DateTime at;
  String get signature => jsonEncode([key,title,body,at.millisecondsSinceEpoch]);
}

List<Notice> planningQueue(AlertPrefs prefs, DateTime now) {
  if (!prefs.daily) return [];
  final result = <Notice>[];
  for (int i = 0; i <= 14; i++) {
    final at = prefs.on(DateTime(now.year,now.month,now.day+i));
    if (at.isAfter(now)) result.add(Notice('plan:$at','Plan your day',
        'Open Assistant to plan your available time.',at));
  }
  return result.take(14).toList();
}
