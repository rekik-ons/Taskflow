import 'package:flutter_test/flutter_test.dart';
import 'package:taskly/domain/task.dart';

void main() {
  Task sample({DateTime? due}) => Task(
        id: '1',
        title: 'Study chapter 1',
        categoryId: 'studies',
        priority: Priority.high,
        dueDate: due,
        createdAt: DateTime(2026, 1, 1),
      );

  test('Task survives a JSON round trip', () {
    final t = sample(due: DateTime(2026, 5, 1));
    final back = Task.fromJson(t.toJson());
    expect(back.title, t.title);
    expect(back.priority, Priority.high);
    expect(back.dueDate, t.dueDate);
  });

  test('overdue only when pending and past due', () {
    final past = DateTime.now().subtract(const Duration(days: 3));
    expect(sample(due: past).isOverdue, isTrue);
    expect(sample(due: past).copyWith(completed: true).isOverdue, isFalse);
    expect(sample().isOverdue, isFalse);
  });

  test('completing sets completedAt and reopening clears it', () {
    final done = sample().copyWith(completed: true);
    expect(done.completedAt, isNotNull);
    expect(done.copyWith(completed: false).completedAt, isNull);
  });

  test('clearDueDate removes the due date', () {
    final t = sample(due: DateTime(2026, 5, 1)).copyWith(clearDueDate: true);
    expect(t.dueDate, isNull);
  });
}
