import 'package:taskly/notifications/preferences.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:taskly/core/utils.dart';
import 'package:taskly/data/repositories.dart';
import 'package:taskly/domain/task.dart';
import 'package:taskly/domain/assistant.dart';
import 'package:taskly/presentation/providers/providers.dart';

void main() {
  late Directory dir;
  late ProviderContainer c;

  Task make(String id, {DateTime? due, Priority p = Priority.medium, Recurrence r = Recurrence.none, List<int> reminders = const [], int? time}) =>
      Task(
        id: id,
        title: 'Task $id',
        categoryId: 'work',
        priority: p,
        dueDate: due,
        timeMinutes: time,
        recurrence: r,
        reminders: reminders,
        createdAt: DateTime.now(),
      );

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('taskly_test');
    Hive.init(dir.path);
    c = ProviderContainer(overrides: [
      taskRepositoryProvider.overrideWithValue(TaskRepository(await Hive.openBox<String>('tasks'))),
      categoryRepositoryProvider.overrideWithValue(CategoryRepository(await Hive.openBox<String>('categories'))),
      settingsRepositoryProvider.overrideWithValue(SettingsRepository(await Hive.openBox<String>('settings'))),
    ]);
  });

  tearDown(() async {
    c.dispose();
    await Hive.deleteFromDisk();
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  final today = dateOnly(DateTime.now());

  test('completing a recurring task creates the next occurrence', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('a', due: today, r: const Recurrence(type: RecurrenceType.daily)));
    final next = await n.toggle('a');
    expect(next, addDays(today, 1));
    final tasks = c.read(tasksProvider);
    expect(tasks.length, 2);
    expect(tasks.where((t) => t.completed).length, 1);
    expect(tasks.firstWhere((t) => !t.completed).dueDate, addDays(today, 1));
  });

  test('completing a normal task creates nothing', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('a', due: today));
    expect(await n.toggle('a'), isNull);
    expect(c.read(tasksProvider).length, 1);
  });

  test('toggling a subtask updates progress', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('a').copyWith(subtasks: const [
      Subtask(id: 's1', title: 'one'),
      Subtask(id: 's2', title: 'two'),
    ]));
    await n.toggleSubtask('a', 's1');
    expect(c.read(tasksProvider).single.subtaskProgress, 0.5);
  });

  test('scope filters pick the right tasks', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('today', due: today));
    await n.upsert(make('late', due: addDays(today, -2)));
    await n.upsert(make('soon', due: addDays(today, 3)));
    await n.upsert(make('hot', p: Priority.urgent));
    final f = c.read(filtersProvider.notifier);

    List<String> ids() => c.read(filteredTasksProvider).map((t) => t.id).toList()..sort();

    f.setScope(TaskScope.today);
    expect(ids(), ['today']);
    f.setScope(TaskScope.overdue);
    expect(ids(), ['late']);
    f.setScope(TaskScope.upcoming);
    expect(ids(), ['soon']);
    f.setScope(TaskScope.important);
    expect(ids(), ['hot']);
    f.setScope(TaskScope.all);
    expect(ids().length, 4);
  });

  test('search matches subtask titles', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('a').copyWith(subtasks: const [Subtask(id: 's', title: 'buy flowers')]));
    await n.upsert(make('b'));
    c.read(filtersProvider.notifier).setQuery('flower');
    expect(c.read(filteredTasksProvider).map((t) => t.id), ['a']);
  });

  test('a passed reminder shows up and can be dismissed', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('a', due: addDays(today, -1), time: 600, reminders: const [0]));
    final due = c.read(dueRemindersProvider);
    expect(due.length, 1);
    c.read(dismissedRemindersProvider.notifier).dismiss([due.single.key]);
    expect(c.read(dueRemindersProvider), isEmpty);
  });

  test('a future reminder is only scheduled', () async {
    final n = c.read(tasksProvider.notifier);
    await n.upsert(make('a', due: addDays(today, 5), time: 600, reminders: const [30]));
    expect(c.read(dueRemindersProvider), isEmpty);
    expect(c.read(scheduledRemindersProvider).length, 1);
  });

  test('calendar navigation moves by month, week and day', () {
    final cal = c.read(calendarProvider.notifier);
    cal.select(DateTime(2026, 1, 31));
    cal.shift(1);
    expect(c.read(calendarProvider).selected, DateTime(2026, 2, 28));
    cal.setView(CalendarView.week);
    cal.shift(1);
    expect(c.read(calendarProvider).selected, DateTime(2026, 3, 7));
    cal.setView(CalendarView.day);
    cal.shift(-1);
    expect(c.read(calendarProvider).selected, DateTime(2026, 3, 6));
  });

  group('Phase 7', () {
    test('Legacy JSON keeps identity, completion and missing fields', () {
      final old = make('old').copyWith(completed: true).toJson()
        ..remove('notes')
        ..remove('attachments')
        ..remove('startDate');
      final restored = Task.fromJson(old);
      expect(restored.id, 'old');
      expect(restored.completedAt?.toIso8601String(), old['completedAt']);
      expect(restored.notes, isEmpty);
      expect(restored.attachments, isEmpty);
      expect(restored.startDate, isNull);
    });

    test('Files, notes and start date survive Hive and duplication', () async {
      final task = make('a', due: today).copyWith(
        startDate: today, notes: 'Review tolerances',
        attachments: const [TaskAttachment('drawing.pdf', 'QUJD')],
      );
      final repo = c.read(taskRepositoryProvider);
      await repo.save(task);
      final saved = repo.all().single;
      expect(saved.attachments.single.data, 'QUJD');
      expect(saved.startDate, today);
      expect(saved.duplicated().matches('DRAWING tolerances'), isTrue);
      expect(saved.copyWith(clearStart: true).startDate, isNull);
    });

    test('Range, pending, priority, category and text combine', () async {
      final n = c.read(tasksProvider.notifier);
      for (var i = 0; i < 4; i++) {
        await n.upsert(make('$i', due: addDays(today, i), p: Priority.high)
            .copyWith(notes: 'blue print', completed: i == 1));
      }
      c.read(filtersProvider.notifier)
        ..setScope(TaskScope.pending)
        ..setDates(today, addDays(today, 2))
        ..togglePriority(Priority.high)
        ..toggleCategory('work')
        ..setQuery('blue TASK');
      expect(c.read(filteredTasksProvider).map((t) => t.id), unorderedEquals(['0','2']));
      c.read(filtersProvider.notifier).clear();
      expect(c.read(filteredTasksProvider), hasLength(4));
    });

    test('Moving filtered rows preserves hidden slots and persists order', () async {
      final n = c.read(tasksProvider.notifier);
      for (final id in ['a','b','c']) {
        await n.upsert(make(id, p: id == 'b' ? Priority.low : Priority.high));
      }
      await c.read(settingsRepositoryProvider).saveOrder(['a','b','c']);
      c.read(filtersProvider.notifier)
        ..setSort(SortMode.manual)
        ..togglePriority(Priority.high);
      await c.read(manualOrderProvider.notifier).move(c.read(filteredTasksProvider), 0, 2);
      c.read(filtersProvider.notifier).clear();
      expect(c.read(filteredTasksProvider).map((t) => t.id), ['c','b','a']);
      expect(SettingsRepository(Hive.box<String>('settings')).taskOrder(), ['c','b','a']);
    });

    test('Calendar indexes start and deadline once each', () async {
      final n = c.read(tasksProvider.notifier);
      await n.upsert(make('a', due: today).copyWith(startDate: today));
      await n.upsert(make('b', due: addDays(today, 2)).copyWith(startDate: today));
      await n.upsert(make('c').copyWith(startDate: today));
      final days = c.read(tasksByDayProvider);
      expect(days[today], hasLength(3));
      expect(days[addDays(today, 2)]!.single.id, 'b');
    });

    test('Future starts stay out of the assistant plan', () {
      final later = make('later').copyWith(startDate: addDays(today, 1));
      expect(dailyPlan([later], today, 60), isEmpty);
      expect(dailyPlan([later], addDays(today, 1), 60), [later]);
    });

    test('Monthly recurrence preserves lead time over short February', () {
      final task = make('m', due: DateTime(2027,1,31),
          r: const Recurrence(type: RecurrenceType.monthly))
          .copyWith(startDate: DateTime(2027,1,28));
      final next = task.nextOccurrence();
      expect(next.dueDate, DateTime(2027,2,28));
      expect(next.startDate, DateTime(2027,2,25));
    });
  });

  group('Phase 8', () {
    test('System notifications are opt-in and preferences survive a reload', () async {
      expect(c.read(alertPrefsProvider).system, isFalse);
      const settings = AlertPrefs(system:true, daily:true, minutes:555);
      await c.read(alertPrefsProvider.notifier).updatePrefs(settings);
      final stored = AlertPrefs.read(c.read(settingsRepositoryProvider).alertPrefs);
      expect(stored.minutes, 555);
      expect(stored.system, isTrue);
      expect(stored.daily, isTrue);
      expect(AlertPrefs.read('bad json').system, isFalse);
    });

    test('Automatic alerts deduplicate an existing hour reminder', () {
      final t = make('a', due:today, reminders:const [60, 95]);
      final result = allAlerts([t], const AlertPrefs(upcoming:true));
      expect(result, hasLength(2));
      expect(result.last.fireAt, DateTime(today.year,today.month,today.day,7,25));
      expect(allAlerts([t], const AlertPrefs(tasks:false)), isEmpty);
    });

    test('Only dated pending tasks get an automatic warning', () {
      final list = [make('none'), make('done',due:today).copyWith(completed:true),
        make('active',due:today)];
      final alert = allAlerts(list,const AlertPrefs(upcoming:true)).single;
      expect(alert.task.id,'active');
      expect(alert.offsetMinutes,60);
    });

    test('Edit, disable and deletion invalidate pending system requests', () async {
      final tasks = c.read(tasksProvider.notifier);
      final prefs = c.read(alertPrefsProvider.notifier);
      final t = make('a',due:addDays(today,2),time:600,reminders:const [90]);
      await tasks.upsert(t);
      expect(c.read(queueProvider),isEmpty);
      await prefs.updatePrefs(const AlertPrefs(system:true));
      final original = c.read(queueProvider).single;
      await tasks.upsert(t.copyWith(timeMinutes:630));
      final edited = c.read(queueProvider).single;
      expect(edited.at.difference(original.at).inMinutes,30);
      expect(edited.signature,isNot(original.signature));
      await prefs.updatePrefs(const AlertPrefs());
      expect(c.read(queueProvider),isEmpty);
      expect(c.read(scheduledRemindersProvider),hasLength(1));
      await prefs.updatePrefs(const AlertPrefs(system:true));
      await tasks.remove('a');
      expect(c.read(queueProvider),isEmpty);
    });

    test('Recurring completion replaces the alarm with the next occurrence', () async {
      final tasks = c.read(tasksProvider.notifier);
      await c.read(alertPrefsProvider.notifier).updatePrefs(const AlertPrefs(system:true));
      await tasks.upsert(make('r',due:addDays(today,2),reminders:const [0],
          r:const Recurrence(type:RecurrenceType.weekly)));
      await tasks.toggle('r');
      final next = c.read(queueProvider).single;
      expect(dateOnly(next.at),addDays(today,9));
      expect(next.at.hour,9);
    });

    test('Daily planning rolls into January and skips elapsed times', () {
      final clock = DateTime(2026,12,31,9);
      expect(planningQueue(const AlertPrefs(),clock),isEmpty);
      final queue = planningQueue(const AlertPrefs(daily:true,minutes:480),clock);
      expect(queue,hasLength(14));
      expect(queue.first.at,DateTime(2027,1,1,8));
      expect(queue.last.at,DateTime(2027,1,14,8));
    });
  });
}
