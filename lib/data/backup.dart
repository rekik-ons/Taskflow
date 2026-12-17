import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../domain/task.dart';
import '../domain/category.dart';
import '../domain/profile.dart';
import '../notifications/preferences.dart';

typedef Snapshot = Map<String,Map<dynamic,String>>;

class Backup {
  static const boxes = ['tasks','categories','settings','gamification','focus_sessions'];
  static Snapshot capture() => {
    for (final name in boxes) name: Hive.box<String>(name).toMap(),
  };

  static String encode(Snapshot data) => jsonEncode({
    'format':'taskly-1',
    for (final name in boxes) name:[
      for (final e in data[name]!.entries) [e.key,e.value],
    ],
  });

  static Snapshot parse(String source) {
    final root = jsonDecode(source) as Map;
    if (root['format'] != 'taskly-1') throw const FormatException('Unknown backup');
    final result = <String,Map<dynamic,String>>{};
    for (final name in boxes) {
      final rows = <dynamic,String>{};
      for (final row in root[name] as List) {
        final key = row[0];
        final value = row[1] as String;
        if (rows.containsKey(key) || (name == 'focus_sessions'
            ? key is! int || key < 0 || key > 4294967295
            : key is! String || key.isEmpty || key.length > 255)) {
          throw const FormatException('Invalid key');
        }
        rows[key] = value;
      }
      result[name] = rows;
    }
    void check(bool valid) {
      if (!valid) throw const FormatException('Invalid backup data');
    }
    final cats = result['categories']!;
    check(cats.containsKey('other'));
    for (final row in cats.entries) {
      final c = Category.fromJson(jsonDecode(row.value) as Map<String,dynamic>);
      check(c.id == row.key && c.name.trim().isNotEmpty);
    }
    for (final row in result['tasks']!.entries) {
      final data = jsonDecode(row.value) as Map<String,dynamic>;
      final task = Task.fromJson(data);
      check(task.id == row.key && task.title.trim().isNotEmpty &&
          cats.containsKey(task.categoryId) && task.durationMinutes >= 0 &&
          task.durationMinutes <= 1440 && task.attachments.length <= 3 &&
          task.attachments.length == (data['attachments'] as List? ?? []).length &&
          task.reminders.every((m) => m >= 0 && m <= 10080) &&
          (task.timeMinutes == null || (task.timeMinutes! >= 0 && task.timeMinutes! < 1440)) &&
          (task.startDate == null || task.dueDate == null || !task.startDate!.isAfter(task.dueDate!)));
      for (final file in task.attachments) {
        check(base64Decode(file.data).length <= 1048576);
      }
    }
    for (final raw in result['focus_sessions']!.values) {
      final item = jsonDecode(raw) as Map;
      DateTime.parse(item['date'] as String);
      check(item['minutes'] is int && item['minutes'] > 0);
    }
    final goal = int.parse(result['gamification']!['weekly_goal'] ?? '10');
    check(goal > 0 && goal <= 200);
    final prefs = result['settings']!;
    Profile.read(prefs['profile']);
    check(['system','light','dark'].contains(prefs['theme'] ?? 'system'));
    for (final key in ['taskOrder','dismissedReminders']) {
      check((jsonDecode(prefs[key] ?? '[]') as List).every((s) => s is String));
    }
    // An imported file cannot grant system notification consent.
    prefs['alertPrefs'] = AlertPrefs.read(prefs['alertPrefs']).change(system:false).encode();
    return result;
  }

  static Snapshot empty() => {
    for (final name in boxes) if (name != 'categories') name:<dynamic,String>{},
    'categories':{for (final c in defaultCategories) c.id:jsonEncode(c.toJson())},
  };

  static Future<void> _write(Snapshot data) async {
    for (final name in boxes) {
      final box = Hive.box<String>(name);
      await box.clear();
      await box.putAll(data[name]!);
      await box.flush();
    }
  }

  static Future<void> replace(Snapshot next) async {
    final before = capture();
    try {
      await _write(next);
    } catch (_) {
      await _write(before);
      rethrow;
    }
  }
}
