import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/task.dart';
import '../providers/providers.dart';

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final completed = tasks.where((t) => t.completed && t.completedAt != null).toList();
    final week = ref.watch(weeklyChartProvider);
    final total = tasks.length;
    final done = completed.length;
    final rate = total == 0 ? 0.0 : done / total;
    final lastSeven = DateTime.now().subtract(const Duration(days: 6));
    final weeklyDone = completed.where((t) => !t.completedAt!.isBefore(DateTime(lastSeven.year, lastSeven.month, lastSeven.day))).length;
    final previousStart = DateTime.now().subtract(const Duration(days: 13));
    final previousEnd = DateTime.now().subtract(const Duration(days: 7));
    final previousDone = completed.where((t) => !t.completedAt!.isBefore(DateTime(previousStart.year, previousStart.month, previousStart.day)) && t.completedAt!.isBefore(DateTime(previousEnd.year, previousEnd.month, previousEnd.day).add(const Duration(days: 1)))).length;
    final change = weeklyDone - previousDone;
    final maxDay = week.fold<int>(0, (m, d) => d.count > m ? d.count : m);
    final high = tasks.where((t) => !t.completed && t.priority.index >= Priority.high.index).length;
    final overdue = tasks.where((t) => t.isOverdue).length;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: [
        Text('Your productivity at a glance', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4), Text('A clear picture of your progress, based on your tasks on this device.', style: TextStyle(color: cs.onSurfaceVariant)),
        const SizedBox(height: 18),
        GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 150, children: [
          _StatCard(title: 'Completed', value: '$done', icon: Icons.task_alt_rounded, tint: cs.primary),
          _StatCard(title: 'Completion rate', value: '${(rate * 100).round()}%', icon: Icons.donut_large_rounded, tint: Colors.teal),
          _StatCard(title: 'Last 7 days', value: '$weeklyDone', icon: Icons.date_range_rounded, tint: Colors.deepPurple),
          _StatCard(title: 'High priority open', value: '$high', icon: Icons.priority_high_rounded, tint: Colors.deepOrange),
        ]),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Weekly activity'),
        Card(child: Padding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('$weeklyDone tasks completed', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), Text(change >= 0 ? '+$change vs prev. week' : '$change vs prev. week', style: TextStyle(color: change >= 0 ? Colors.green : cs.error, fontSize: 12, fontWeight: FontWeight.w600))]),
          const SizedBox(height: 20),
          SizedBox(height: 150, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: week.map((d) {
            final fraction = maxDay == 0 ? 0.04 : d.count / maxDay;
            final isToday = d.day.year == DateTime.now().year && d.day.month == DateTime.now().month && d.day.day == DateTime.now().day;
            return Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [Text('${d.count}', style: Theme.of(context).textTheme.labelSmall), const SizedBox(height: 6), Expanded(child: Align(alignment: Alignment.bottomCenter, child: FractionallySizedBox(heightFactor: fraction.clamp(0.04, 1).toDouble(), child: Container(decoration: BoxDecoration(color: isToday ? cs.tertiary : cs.primary.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(8)))))), const SizedBox(height: 8), Text(_weekday(d.day.weekday), style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: isToday ? FontWeight.bold : FontWeight.normal))])));
          }).toList())),
        ]))),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Task breakdown'),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          _BreakdownRow(label: 'Completed', count: done, total: total, color: Colors.teal),
          const SizedBox(height: 16), _BreakdownRow(label: 'Pending', count: tasks.where((t) => !t.completed && !t.isOverdue).length, total: total, color: cs.primary),
          const SizedBox(height: 16), _BreakdownRow(label: 'Overdue', count: overdue, total: total, color: cs.error),
        ]))),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Priority distribution'),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          for (final p in Priority.values) Padding(padding: const EdgeInsets.only(bottom: 13), child: _BreakdownRow(label: p.label, count: tasks.where((t) => t.priority == p).length, total: total, color: _priorityColor(p))),
        ]))),
        const SizedBox(height: 18),
        if (total == 0) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Create a few tasks to start seeing your productivity insights.')))
        else Text('Insights are calculated from your task history. Focus sessions are tracked separately in Focus Mode.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }

  static String _weekday(int day) => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1];
  static Color _priorityColor(Priority p) => switch (p) { Priority.low => Colors.teal, Priority.medium => Colors.blue, Priority.high => Colors.orange, Priority.urgent => Colors.red };
  static Widget _sectionTitle(BuildContext context, String title) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)));
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.title, required this.value, required this.icon, required this.tint});
  final String title, value; final IconData icon; final Color tint;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Icon(icon, color: tint), Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)), Text(title, style: Theme.of(context).textTheme.labelMedium)])));
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({required this.label, required this.count, required this.total, required this.color});
  final String label; final int count, total; final Color color;
  @override Widget build(BuildContext context) => Column(children: [Row(children: [Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))), Text('$count', style: const TextStyle(fontWeight: FontWeight.bold)), const SizedBox(width: 8), Text('${total == 0 ? 0 : (count / total * 100).round()}%', style: Theme.of(context).textTheme.labelSmall)]), const SizedBox(height: 7), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: total == 0 ? 0 : count / total, minHeight: 8, color: color, backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest))]);
}
