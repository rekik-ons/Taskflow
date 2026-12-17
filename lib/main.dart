import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'data/repositories.dart';
import 'presentation/providers/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  await Hive.openBox<String>('gamification');
  await Hive.openBox<String>('focus_sessions');

  final categories = CategoryRepository(await Hive.openBox<String>('categories'));
  await categories.seedDefaults();

  final tasks = TaskRepository(await Hive.openBox<String>('tasks'));
  final settings = SettingsRepository(await Hive.openBox<String>('settings'));
  runApp(ValueListenableBuilder<int>(
    valueListenable: restartApp,
    builder: (_, version, child) => ProviderScope(
    key: ValueKey(version),
    overrides: [
      taskRepositoryProvider.overrideWithValue(tasks),
      categoryRepositoryProvider.overrideWithValue(categories),
      settingsRepositoryProvider.overrideWithValue(settings),
    ],
    child: const TasklyApp(),
  )));
}
