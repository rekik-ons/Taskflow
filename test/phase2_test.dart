import 'package:flutter_test/flutter_test.dart';
import 'package:taskly/core/utils.dart';
import 'package:taskly/domain/task.dart';

void main() {
  Task make({
    String id = '1',
    DateTime? due,
    int? time,
    int duration = 0,
    Recurrence recurrence = Recurrence.none,
    List<Subtask> subtasks = const [],
    List<int> reminders = const [],
  }) =>
      Task(
        id: id,
        title: 'Task $id',
        categoryId: 'work',
        dueDate: due,
        timeMinutes: time,
        durationMinutes: duration,
        recurrence: recurrence,
        subtasks: subtasks,
        reminders: reminders,
        createdAt: DateTime(2026, 1, 1),
      );

  group('Recurrence', () {
    test('daily / weekly / custom move the date forward', () {
      final d = DateTime(2026, 3, 10);
      expect(const Recurrence(type: RecurrenceType.daily).next(d), DateTime(2026, 3, 11));
      expect(const Recurrence(type: RecurrenceType.weekly).next(d), DateTime(2026, 3, 17));
      expect(const Recurrence(type: RecurrenceType.custom, interval: 3).next(d), DateTime(2026, 3, 13));
    });

    test('monthly clamps the day (31 Jan -> 28 Feb)', () {
      const r = Recurrence(type: RecurrenceType.monthly);
      expect(r.next(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
      expect(r.next(DateTime(2026, 12, 15)), DateTime(2027, 1, 15));
    });

    test('yearly handles 29 Feb', () {
      const r = Recurrence(type: RecurrenceType.yearly);
      expect(r.next(DateTime(2028, 2, 29)), DateTime(2029, 2, 28));
    });
  });

  group('Subtasks', () {
    test('progress is null without subtasks, then done / total', () {
      expect(make().subtaskProgress, isNull);
      final t = make(subtasks: const [
        Subtask(id: 'a', title: 'a', done: true),
        Subtask(id: 'b', title: 'b'),
      ]);
      expect(t.subtaskProgress, 0.5);
      expect(t.subtasksDone, 1);
    });

    test('next occurrence resets subtasks and moves the due date', () {
      final t = make(
        due: DateTime(2026, 3, 10),
        recurrence: const Recurrence(type: RecurrenceType.daily),
        subtasks: const [Subtask(id: 'a', title: 'a', done: true)],
      );
      final next = t.nextOccurrence();
      expect(next.id, isNot(t.id));
      expect(next.dueDate, DateTime(2026, 3, 11));
      expect(next.subtasks.single.done, isFalse);
      expect(next.completed, isFalse);
    });
  });

  group('Conflicts', () {
    final day = DateTime(2026, 3, 10);

    test('overlapping timed tasks on the same day conflict', () {
      final a = make(id: 'a', due: day, time: 600, duration: 60); // 10:00-11:00
      final b = make(id: 'b', due: day, time: 630); // 10:30-11:00 (default 30 min)
      expect(a.conflictsWith(b), isTrue);
      expect(conflictingIds([a, b]), {'a', 'b'});
    });

    test('back-to-back tasks do not conflict', () {
      final a = make(id: 'a', due: day, time: 600, duration: 60);
      final b = make(id: 'b', due: day, time: 660);
      expect(a.conflictsWith(b), isFalse);
    });

    test('untimed, other-day or completed tasks never conflict', () {
      final a = make(id: 'a', due: day, time: 600);
      expect(a.conflictsWith(make(id: 'b', due: day)), isFalse);
      expect(a.conflictsWith(make(id: 'c', due: DateTime(2026, 3, 11), time: 600)), isFalse);
      expect(a.conflictsWith(make(id: 'd', due: day, time: 600).copyWith(completed: true)), isFalse);
    });
  });

  group('Persistence', () {
    test('new fields survive a JSON round trip', () {
      final t = make(
        due: DateTime(2026, 3, 10),
        time: 570,
        duration: 45,
        reminders: const [15, 60],
        recurrence: const Recurrence(type: RecurrenceType.custom, interval: 4),
        subtasks: const [Subtask(id: 's', title: 'sub', done: true)],
      );
      final back = Task.fromJson(t.toJson());
      expect(back.timeMinutes, 570);
      expect(back.durationMinutes, 45);
      expect(back.reminders, [15, 60]);
      expect(back.recurrence.type, RecurrenceType.custom);
      expect(back.recurrence.interval, 4);
      expect(back.subtasks.single.done, isTrue);
    });

    test('tasks saved by Phase 1 still load', () {
      final back = Task.fromJson({
        'id': 'old',
        'title': 'Old task',
        'description': '',
        'categoryId': 'work',
        'priority': 'high',
        'dueDate': null,
        'completed': false,
        'completedAt': null,
        'createdAt': '2026-01-01T00:00:00.000',
      });
      expect(back.subtasks, isEmpty);
      expect(back.reminders, isEmpty);
      expect(back.recurrence.isRecurring, isFalse);
      expect(back.timeMinutes, isNull);
    });

    test('removing the due date also removes the time', () {
      final t = make(due: DateTime(2026, 3, 10), time: 600).copyWith(clearDueDate: true);
      expect(t.dueDate, isNull);
      expect(t.timeMinutes, isNull);
    });
  });

  group('Reminders and dates', () {
    test('reminder time uses 09:00 when the task has no time', () {
      final t = make(due: DateTime(2026, 3, 10));
      expect(t.dueDateTime, DateTime(2026, 3, 10, 9, 0));
    });

    test('formatTime and startOfWeek', () {
      expect(formatTime(570), '09:30');
      expect(startOfWeek(DateTime(2026, 3, 11)), DateTime(2026, 3, 9)); // Wed -> Mon
    });

    test('newId never repeats', () {
      expect({for (var i = 0; i < 500; i++) newId()}.length, 500);
    });
  });
}
