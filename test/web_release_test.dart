import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:taskly/app.dart';
import 'package:taskly/data/backup.dart';
import 'package:taskly/data/repositories.dart';
import 'package:taskly/domain/profile.dart';
import 'package:taskly/domain/task.dart';
import 'package:taskly/notifications/preferences.dart';
import 'package:taskly/presentation/providers/providers.dart';
import 'package:taskly/presentation/screens/assistant_screen.dart';
import 'package:taskly/presentation/screens/calendar_screen.dart';
import 'package:taskly/presentation/screens/categories_screen.dart';
import 'package:taskly/presentation/screens/focus_screen.dart';
import 'package:taskly/presentation/screens/home_screen.dart';
import 'package:taskly/presentation/screens/insights_screen.dart';
import 'package:taskly/presentation/screens/profile_screen.dart';
import 'package:taskly/presentation/screens/rewards_screen.dart';
import 'package:taskly/presentation/screens/tasks_screen.dart';

void main() {
  test('Profile round trip preserves choices and onboarding', () {
    const p = Profile(name:'Sam',accent:3,hidden:{'chart'},motion:false,
        celebrate:false,welcome:false);
    final copy = Profile.read(p.encode());
    expect(copy.name,'Sam');
    expect(copy.accent,3);
    expect(copy.hidden,{'chart'});
    expect(copy.welcome || copy.motion || copy.celebrate,isFalse);
    expect(Profile.read(null).welcome,isTrue);
  });

  test('Bad formats, missing categories and invalid goals are rejected', () {
    expect(() => Backup.parse('{}'),throwsFormatException);
    final data = Backup.empty();
    data['gamification']!['weekly_goal']='0';
    expect(() => Backup.parse(Backup.encode(data)),throwsFormatException);
    data['gamification']!.clear();
    data['categories']!.clear();
    expect(() => Backup.parse(Backup.encode(data)),throwsFormatException);
  });

  late Directory dir;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('taskly_release');
    Hive.init(dir.path);
    for (final name in Backup.boxes) {
      await Hive.openBox<String>(name);
    }
    await CategoryRepository(Hive.box<String>('categories')).seedDefaults();
  });
  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) dir.deleteSync(recursive:true);
  });

  test('Export, erase and restore preserve task data and reset consent', () async {
    final repo = TaskRepository(Hive.box<String>('tasks'));
    await repo.save(Task(id:'t',title:'Plan',createdAt:DateTime(2026),
      categoryId:'work',attachments:const [TaskAttachment('test.txt','YWJj')]));
    final settings = SettingsRepository(Hive.box<String>('settings'));
    await settings.writeAlerts(const AlertPrefs(system:true,daily:true).encode());
    await Hive.box<String>('focus_sessions').add(jsonEncode({
      'date':DateTime(2026).toIso8601String(),'minutes':25,
    }));
    final raw = Backup.encode(Backup.capture());
    await Backup.replace(Backup.empty());
    expect(repo.all(),isEmpty);
    await Backup.replace(Backup.parse(raw));
    expect(repo.all().single.attachments.single.data,'YWJj');
    expect(AlertPrefs.read(settings.alertPrefs).system,isFalse);
    expect(AlertPrefs.read(settings.alertPrefs).daily,isTrue);
    expect(Hive.box<String>('focus_sessions').length,1);
  });

  testWidgets('Desktop routes, focus controls, profile and narrow navigation', (tester) async {
    final view = tester.view;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(1280, 950);
    await tester.pumpWidget(ProviderScope(overrides:[
      taskRepositoryProvider.overrideWithValue(TaskRepository(Hive.box<String>('tasks'))),
      categoryRepositoryProvider.overrideWithValue(CategoryRepository(Hive.box<String>('categories'))),
      settingsRepositoryProvider.overrideWithValue(SettingsRepository(Hive.box<String>('settings'))),
    ],child:const TasklyApp()));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePanel),findsOneWidget);
    expect(find.byKey(const ValueKey('desktop-menu')), findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final entry in <String,Type>{
      'Assistant':AssistantScreen,'Tasks':TasksScreen,'Calendar':CalendarScreen,
      'Lists':CategoriesScreen,'Focus':FocusScreen,'Insights':InsightsScreen,
      'Rewards':RewardsScreen,'Home':HomeScreen,'Your space':ProfileScreen,
    }.entries) {
      final target = find.byKey(ValueKey('route-${entry.key}'));
      expect(target, findsOneWidget, reason: 'Desktop menu is missing ${entry.key}');
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.byType(entry.value),findsOneWidget);
      expect(tester.takeException(), isNull, reason: entry.key);
      if (entry.value == FocusScreen) {
        await tester.tap(find.text('Start'));
        await tester.pump(const Duration(seconds:1));
        expect(find.text('24:59'),findsOneWidget);
        await tester.tap(find.text('Pause'));
        await tester.pumpAndSettle();
      }
    }
    await tester.pageBack();
    await tester.pumpAndSettle();
    view.physicalSize = const Size(390,844);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop-menu')), findsNothing);
    expect(find.byKey(const ValueKey('compact-Home')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('compact-Tasks')));
    await tester.pumpAndSettle();
    expect(find.byType(TasksScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
