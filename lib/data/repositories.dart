import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:hive_flutter/hive_flutter.dart';

import '../domain/category.dart';
import '../domain/task.dart';

class TaskRepository {
  TaskRepository(this._box);
  final Box<String> _box;

  List<Task> all() => _box.values
      .map((s) => Task.fromJson(jsonDecode(s) as Map<String, dynamic>))
      .toList();
  Future<void> save(Task t) => _box.put(t.id, jsonEncode(t.toJson()));
  Future<void> delete(String id) => _box.delete(id);
}

class CategoryRepository {
  CategoryRepository(this._box);
  final Box<String> _box;

  List<Category> all() => _box.values
      .map((s) => Category.fromJson(jsonDecode(s) as Map<String, dynamic>))
      .toList()
    ..sort((a, b) => a.order.compareTo(b.order));
  Future<void> save(Category c) => _box.put(c.id, jsonEncode(c.toJson()));
  Future<void> delete(String id) => _box.delete(id);

  Future<void> seedDefaults() async {
    if (_box.isNotEmpty) return;
    for (final c in defaultCategories) {
      await save(c);
    }
  }
}

class SettingsRepository {
  SettingsRepository(this._box);
  final Box<String> _box;

  String? get profile => _box.get('profile');
  Future<void> saveProfile(String raw) => _box.put('profile',raw);
  String? get alertPrefs => _box.get('alertPrefs');
  Future<void> writeAlerts(String value) => _box.put('alertPrefs',value);

  List<String> taskOrder() =>
      (jsonDecode(_box.get('taskOrder') ?? '[]') as List).cast<String>();

  Future<void> saveOrder(List<String> ids) => _box.put('taskOrder', jsonEncode(ids));

  ThemeMode themeMode() => ThemeMode.values.byName(_box.get('theme') ?? 'system');
  Future<void> setThemeMode(ThemeMode m) => _box.put('theme', m.name);

  /// Keys of reminders the user has already seen or dismissed.
  Set<String> dismissedReminders() {
    final raw = _box.get('dismissedReminders');
    if (raw == null) return {};
    return (jsonDecode(raw) as List).cast<String>().toSet();
  }

  Future<void> setDismissedReminders(Set<String> keys) =>
      _box.put('dismissedReminders', jsonEncode(keys.toList()));
}
