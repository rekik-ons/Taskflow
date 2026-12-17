import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';

final weeklyGoalProvider = Provider<int>((ref) => int.tryParse(Hive.box<String>('gamification').get('weekly_goal') ?? '10') ?? 10);

class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  int _streak(List<Task> tasks) {
    final days = tasks.where((t) => t.completedAt != null).map((t) {
      final d = t.completedAt!; return DateTime(d.year, d.month, d.day);
    }).toSet();
    var day = DateTime.now();
    if (!days.contains(DateTime(day.year, day.month, day.day))) day = day.subtract(const Duration(days: 1));
    var count = 0;
    while (days.contains(DateTime(day.year, day.month, day.day))) { count++; day = day.subtract(const Duration(days: 1)); }
    return count;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final completed = tasks.where((t) => t.completed && t.completedAt != null).toList();
    final xp = completed.length * 10;
    final level = xp ~/ 100 + 1;
    final progress = (xp % 100) / 100;
    final streak = _streak(tasks);
    final box = Hive.box<String>('gamification');
    final goal = ref.watch(weeklyGoalProvider);
    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final weekly = completed.where((t) => !t.completedAt!.isBefore(weekStart)).length;
    final achievements = [
      ('First steps', 'Complete your first task', completed.length >= 1, Icons.flag_rounded),
      ('Getting started', 'Complete 10 tasks', completed.length >= 10, Icons.bolt_rounded),
      ('Task champion', 'Complete 50 tasks', completed.length >= 50, Icons.emoji_events_rounded),
      ('3-day streak', 'Stay consistent for 3 days', streak >= 3, Icons.local_fire_department_rounded),
      ('7-day streak', 'Build a one-week streak', streak >= 7, Icons.whatshot_rounded),
      ('Weekly winner', 'Reach your weekly goal', weekly >= goal, Icons.stars_rounded),
    ];
    final cs = Theme.of(context).colorScheme;
    return Scaffold(appBar: AppBar(title: const Text('Your progress')), body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: [
      Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(gradient: LinearGradient(colors: [cs.primary, cs.tertiary]), borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('YOUR LEVEL', style: TextStyle(color: Colors.white70, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8), Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('$level', style: const TextStyle(color: Colors.white, fontSize: 54, fontWeight: FontWeight.w800)), const Padding(padding: EdgeInsets.only(bottom: 10,left: 8), child: Text('LEVEL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))), const Spacer(), const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 48)]),
        Text('$xp XP earned · ${100 - xp % 100} XP to next level', style: const TextStyle(color: Colors.white)), const SizedBox(height: 12), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: progress, minHeight: 9, backgroundColor: Colors.white30, color: Colors.white)),
      ])),
      const SizedBox(height: 16), Row(children: [Expanded(child: _Metric(icon: Icons.local_fire_department_rounded, value: '$streak', label: 'Day streak', color: Colors.deepOrange)), const SizedBox(width: 12), Expanded(child: _Metric(icon: Icons.task_alt_rounded, value: '${completed.length}', label: 'Completed', color: cs.primary)), const SizedBox(width: 12), Expanded(child: _Metric(icon: Icons.stars_rounded, value: '$xp', label: 'Total XP', color: Colors.amber.shade800))]),
      const SizedBox(height: 24), Text('Weekly goal', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 8), Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('$weekly / $goal tasks'), Text('${(weekly / goal * 100).clamp(0, 100).round()}%')]), const SizedBox(height: 10), LinearProgressIndicator(value: (weekly / goal).clamp(0, 1).toDouble(), minHeight: 8, borderRadius: BorderRadius.circular(8)), Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () async { final c = TextEditingController(text: '$goal'); final v = await showDialog<int>(context: context, builder: (ctx) => AlertDialog(title: const Text('Set weekly goal'), content: TextField(controller: c, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Tasks per week')), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () { final n = int.tryParse(c.text); if (n != null && n > 0 && n <= 200) Navigator.pop(ctx, n); }, child: const Text('Save'))])); c.dispose(); if (v != null) { await box.put('weekly_goal', '$v'); if (context.mounted) ref.invalidate(weeklyGoalProvider); } }, icon: const Icon(Icons.edit_rounded), label: const Text('Edit goal')))]))),
      const SizedBox(height: 24), Text('Achievements', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 8), ...achievements.map((a) => Card(child: ListTile(leading: CircleAvatar(backgroundColor: a.$3 ? cs.primaryContainer : cs.surfaceContainerHighest, child: Icon(a.$4, color: a.$3 ? cs.primary : cs.outline)), title: Text(a.$1, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(a.$2), trailing: Icon(a.$3 ? Icons.check_circle_rounded : Icons.lock_outline_rounded, color: a.$3 ? Colors.green : cs.outline)))),
      const SizedBox(height: 10), Text('You earn 10 XP for every completed task. Your progress is calculated from your task history on this device.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
    ]));
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value, required this.label, required this.color});
  final IconData icon; final String value; final String label; final Color color;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8), child: Column(children: [Icon(icon, color: color), const SizedBox(height: 6), Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), Text(label, style: Theme.of(context).textTheme.labelSmall)])));
}
