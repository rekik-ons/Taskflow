import 'package:flutter_test/flutter_test.dart';
import 'package:taskly/domain/assistant.dart';
import 'package:taskly/domain/task.dart';

void main() {
  final now = DateTime(2026,12,16,12);
  final engine = LocalAssistant();
  Task item(String id, int minutes, {Priority priority = Priority.medium}) =>
      Task(id:id,title:id,categoryId:'work',createdAt:now,
          durationMinutes:minutes,priority:priority);

  test('Exam draft requires Friday confirmation and includes five steps', () async {
    final d = await engine.suggest('I have an exam next Friday and need to study five chapters.',now);
    expect(d.confirmDate,isTrue);
    expect(d.task.dueDate,DateTime(2026,12,18));
    expect(d.task.categoryId,'studies');
    expect(d.task.priority,Priority.high);
    expect(d.task.subtasks.length,5);
    expect(d.task.subtasks.map((s) => s.id).toSet().length,5);
  });

  test('Rejects empty requests, impossible dates and excessive durations', () async {
    for (final text in [' ', 'tomorrow', 'Study 2027-02-29','Walk 25 hours']) {
      await expectLater(engine.suggest(text,now),throwsFormatException);
    }
  });

  test('Numeric ambiguity needs manual resolution', () async {
    final d = await engine.suggest('Call client 03/04',now);
    expect(d.confirmDate,isTrue);
    expect(d.task.dueDate,isNull);
  });

  test('Presentation, duration and deadline', () async {
    final d = await engine.suggest('Prepare my final year project presentation today for 40 min',now);
    expect(d.task.subtasks.length,5);
    expect(d.task.durationMinutes,40);
    expect(d.task.priority,Priority.urgent);
    expect(d.reason,isNotEmpty);
    expect(d.task.dueDate,DateTime(2026,12,16));
  });

  test('Fits short items after oversized tasks and excludes completed work', () {
    final tasks = [item('long',120),item('default',0),
      item('first',15,priority:Priority.urgent),item('done',1).copyWith(completed:true)];
    expect(dailyPlan(tasks,now,45).map((t) => t.id),['first','default']);
    expect(dailyPlan(tasks,now,14),isEmpty);
  });

  test('Weekly counts exclude prior Sunday and include overdue backlog', () {
    Task done(int day) => Task(id:'$day',title:'Read',categoryId:'studies',
        createdAt:DateTime(2026,12,1),completed:true,completedAt:DateTime(2026,12,day));
    final result = weeklySummary([done(13),done(14),
      item('late',20).copyWith(dueDate:DateTime(2026,12,12)),item('later',10)],now);
    expect(result,contains('1 completed since Monday · 2 pending overall · 1 overdue'));
    expect(result,contains('50%'));
    expect(result,contains('Monday'));
    expect(weeklySummary([],now),contains('No completions yet'));
  });
}
