import '../core/utils.dart';
import 'task.dart';

typedef Suggestion = ({Task task, String reason, bool confirmDate});

abstract interface class AssistantService {
  Future<Suggestion> suggest(String input, DateTime now);
}

class LocalAssistant implements AssistantService {
  static const weekdays = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
  static final dates = RegExp(
    r'\b(?:\d{1,4}[-/.]\d{1,2}(?:[-/.]\d{1,4})?|today|tomorrow|tonight|in \d+ days?|(?:next |this )?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday|weekend|week|month)|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* \d{1,2}(?:st|nd|rd|th)?(?:,? \d{4})?)\b',
    caseSensitive: false);

  @override
  Future<Suggestion> suggest(String input, DateTime now) async {
    final raw = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (raw.length > 500) throw const FormatException('Use up to 500 characters.');
    final text = raw.toLowerCase();
    final today = dateOnly(now);
    final matches = dates.allMatches(text).toList();
    DateTime? due;
    var confirm = matches.length > 1;
    if (matches.length == 1) {
      final token = matches.single.group(0)!;
      final day = weekdays.indexWhere((d) => token.endsWith(d.toLowerCase()));
      if (token == 'today' || token == 'tonight') {
        due = today;
      } else if (token == 'tomorrow') {
        due = addDays(today, 1);
      } else if (day >= 0) {
        final delta = (day + 1 - today.weekday) % 7;
        due = addDays(today, delta == 0 ? 7 : delta);
        confirm = true;
      } else if (token.startsWith('in ')) {
        final days = int.tryParse(token.split(' ')[1]);
        if (days == null || days > 1460) throw const FormatException('Choose a nearer date.');
        due = addDays(today, days);
      } else if (RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(token)) {
        final parts = token.split('-').map(int.parse).toList();
        due = DateTime(parts[0], parts[1], parts[2]);
        if (due.year != parts[0] || due.month != parts[1] || due.day != parts[2] ||
            due.isAfter(DateTime(now.year + 5)) || due.isBefore(DateTime(now.year - 1))) {
          throw const FormatException('Check the calendar date or use the date picker.');
        }
        confirm = due.isBefore(today);
      } else {
        confirm = true;
      }
    }
    final duration = RegExp(r'\b(\d+)\s*(minutes?|mins?|hours?|hrs?|h)\b').firstMatch(text);
    var minutes = 0;
    if (duration != null) {
      minutes = int.tryParse(duration[1]!) ?? 0;
      if (minutes < 1 || minutes > 1440) throw const FormatException('Check the duration.');
      if (duration[2]!.startsWith('h')) minutes *= 60;
      if (minutes > 1440) throw const FormatException('Use at most 24 hours.');
    }
    var title = raw.replaceAll(dates, ' ');
    if (duration != null) {
      title = title.replaceFirst(RegExp(r'(?:for )?' + RegExp.escape(duration[0]!), caseSensitive:false), ' ');
    }
    title = title.replaceFirst(RegExp(r'^i (?:need to |have to |have (?:an? )?|want to )', caseSensitive:false), '')
        .replaceAll(RegExp(r'\s+'), ' ').trim()
        .replaceFirst(RegExp(r'[.!?, ]+$'), '')
        .replaceFirst(RegExp(r'\s+(?:by|on|due|for)$', caseSensitive:false), '').trim();
    if (!RegExp(r'\p{L}', unicode:true).hasMatch(title)) {
      throw const FormatException('Describe what you want to do.');
    }
    bool has(String words) => RegExp(r'\b(?:' + words + r')\b').hasMatch(text);
    final study = has('exam|study|chapters?|homework|final year|course|revision');
    final category = study ? 'studies'
        : has('client|presentation|meeting|report|office|project') ? 'work'
        : has('buy|shopping|groceries') ? 'shopping'
        : has('pay|rent|bill|invoice') ? 'finance'
        : has('gym|doctor|workout|dentist') ? 'health' : 'personal';
    final (priority, reason) = has('urgent|asap|critical') || (due != null && !due.isAfter(today))
        ? (Priority.urgent, 'Immediate wording or a deadline today or earlier.')
        : has('exam|important|high priority|deadline') || (due != null && isSameDay(due, addDays(today,1)))
        ? (Priority.high, 'Important wording, an exam or a deadline tomorrow.')
        : has('optional|low priority|someday|no rush')
        ? (Priority.low, 'Marked as flexible or optional.')
        : (Priority.medium, 'No immediate deadline or urgency detected.');
    final steps = <String>[];
    final count = RegExp(r'\b(\d+|one|two|three|four|five|six|seven|eight|nine|ten) chapters?\b').firstMatch(text);
    if (count != null) {
      final n = int.tryParse(count[1]!) ??
          const ['','one','two','three','four','five','six','seven','eight','nine','ten'].indexOf(count[1]!);
      if (n < 1 || n > 50) throw const FormatException('Specify 1–50 chapters.');
      for (var i = 1; i <= n; i++) {
        steps.add('Study chapter $i');
      }
    } else if (has('presentation|slides')) {
      steps.addAll(['Prepare presentation outline','Create slides','Prepare diagrams','Rehearse presentation','Review final version']);
    } else if (study) {
      steps.addAll(['Collect study materials','Review key concepts','Practice questions','Check mistakes']);
    } else if (has('report|project')) {
      steps.addAll(['Define scope','Gather references','Prepare draft','Review and submit']);
    } else if (has('meeting')) {
      steps.addAll(['Confirm attendees','Write agenda','Share meeting notes']);
    } else if (text.contains(' and ')) {
      steps.addAll(title.split(RegExp(' and ', caseSensitive:false)).where((s) => s.trim().isNotEmpty));
    }
    return (task: Task(id:newId(), title:title[0].toUpperCase()+title.substring(1),
      createdAt:now, description:raw, categoryId:category, priority:priority,
      dueDate:due, durationMinutes:minutes,
      subtasks:[for (final step in steps) Subtask(id:newId(),title:step)]),
      reason:reason, confirmDate:confirm);
  }
}

int estimate(Task task) => task.durationMinutes > 0 ? task.durationMinutes : 30;

List<Task> dailyPlan(List<Task> tasks, DateTime now, int available) {
  final tomorrow = addDays(dateOnly(now),1);
  int group(Task t) => t.dueDate == null ? 2 : t.dueDate!.isBefore(tomorrow) ? 0 : 1;
  final queue = tasks.where((t) => !t.completed && t.availableOn(now)).toList()
    ..sort((a,b) {
      final bucket = group(a).compareTo(group(b));
      if (bucket != 0) return bucket;
      final rank = b.priority.index.compareTo(a.priority.index);
      if (rank != 0) return rank;
      return (a.dueDate ?? a.createdAt).compareTo(b.dueDate ?? b.createdAt);
    });
  final plan = <Task>[];
  for (final t in queue) {
    if (estimate(t) <= available) {
      plan.add(t);
      available -= estimate(t);
    }
  }
  return plan;
}

String weeklySummary(List<Task> tasks, DateTime now) {
  final today = dateOnly(now);
  final monday = addDays(today,1-today.weekday);
  final counts = List.filled(7,0);
  int remaining = 0, overdue = 0, due = 0, done = 0;
  for (final t in tasks) {
    final date = t.completedAt;
    if (t.completed && date != null && !date.isBefore(monday) && !date.isAfter(now)) {
      counts[date.weekday-1]++;
      done++;
    } else if (!t.completed) {
      remaining++;
      if (t.dueDate != null) {
        if (t.dueDate!.isBefore(today)) overdue++;
        if (t.dueDate!.isBefore(addDays(monday,7))) due++;
      }
    }
  }
  final peak = counts.reduce((a,b) => a > b ? a : b);
  final best = peak == 0 ? 'No completions yet' : LocalAssistant.weekdays[counts.indexOf(peak)];
  final rate = done+due == 0 ? '—' : '${(100*done/(done+due)).round()}%';
  final tip = overdue > 0 ? 'Review overdue tasks first and reschedule what cannot fit.'
      : remaining > 0 ? 'Reserve a focus block for your highest priority.' : 'Plan your next goal.';
  return '$done completed since Monday · $remaining pending overall · $overdue overdue\n'
      'Weekly completion: $rate ($done done, $due still due by Sunday)\n'
      'Best day: $best\n\n$tip';
}
