import 'profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../domain/task.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/task_card.dart';
import '../widgets/weekly_chart.dart';
import 'notifications_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final hidden = profile.hidden;
    final stats = ref.watch(statsProvider);
    final myDay = ref.watch(myDayProvider);
    final upcoming = ref.watch(upcomingDeadlinesProvider);
    final important = ref.watch(importantTasksProvider);
    final recent = ref.watch(recentTasksProvider);
    final week = ref.watch(weeklyChartProvider);
    final alerts = ref.watch(dueRemindersProvider).length;
    final tt = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    final tiles = [
      ('Total', stats.total, AppColors.violet),
      ('Done', stats.done, const Color(0xFF30A46C)),
      ('Pending', stats.pending, const Color(0xFFF76808)),
      ('Overdue', stats.overdue, cs.error),
    ];

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
        children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(profile.name.isEmpty ? greeting() : 'Hello, ${profile.name}',
                    maxLines:2, overflow:TextOverflow.ellipsis, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(formatLong(DateTime.now()), style: tt.bodyMedium?.copyWith(color: cs.outline)),
              ]),
            ),
            IconButton.filledTonal(
              tooltip:'Profile and preferences',
              icon:const Icon(Icons.person_outline_rounded),
              onPressed:() => Navigator.push(context,slideRoute(const ProfileScreen())),
            ),
            const SizedBox(width:6),
            IconButton.filledTonal(
              tooltip: 'Notifications',
              onPressed: () => Navigator.push(context, slideRoute(const NotificationsScreen())),
              icon: Badge(
                isLabelVisible: alerts > 0,
                label: Text('$alerts'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: 'Toggle theme',
              onPressed: () => ref
                  .read(themeModeProvider.notifier)
                  .set(isDark ? ThemeMode.light : ThemeMode.dark),
              icon: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
            ),
          ]),
          const SizedBox(height: 20),
          if (profile.welcome) const WelcomePanel(),
          _ProgressCard(stats: stats),
          const SizedBox(height: 14),
          if (!hidden.contains('stats')) Row(children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  child: Column(children: [
                    Text('${tiles[i].$2}',
                        style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: tiles[i].$3)),
                    Text(tiles[i].$1, style: tt.labelSmall),
                  ]),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 14),
          if (!hidden.contains('chart')) WeeklyChart(data: week),
          const SizedBox(height: 26),
          Text('My Day', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (myDay.isEmpty)
            const EmptyState(
              icon: Icons.wb_sunny_outlined,
              title: 'Your day is clear',
              subtitle: 'Tasks due today or overdue will appear here.',
            )
          else
            for (final t in myDay)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: TaskCard(task: t)),
          if (!hidden.contains('upcoming')) _Section(title: 'Upcoming deadlines', tasks: upcoming),
          if (!hidden.contains('important')) _Section(title: 'Important', tasks: important),
          if (!hidden.contains('recent')) _Section(title: 'Recently added', tasks: recent),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.tasks});
  final String title;
  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 18),
      Text(title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      for (final t in tasks)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: TaskCard(task: t)),
    ]);
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.stats});
  final Stats stats;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return SoftCard(
      padding: const EdgeInsets.all(22),
      gradient: LinearGradient(
        colors: [Theme.of(context).colorScheme.primaryContainer,
          Theme.of(context).colorScheme.primaryContainer.withValues(alpha:0.68)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      child: Row(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: stats.progress),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) => SizedBox(
            width: 92,
            height: 92,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: value,
                strokeWidth: 9,
                strokeCap: StrokeCap.round,
                backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha:0.16),
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
              Center(
                child: Text('${(value * 100).round()}%',
                    style: tt.titleLarge?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text("Today's progress",
                style: tt.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              stats.todayTotal == 0
                  ? 'No tasks planned today'
                  : '${stats.todayDone} of ${stats.todayTotal} tasks done',
              style: tt.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 8),
            Text('Organize your time. Master your day.',
                style: tt.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onPrimaryContainer)),
          ]),
        ),
      ]),
    );
  }
}
