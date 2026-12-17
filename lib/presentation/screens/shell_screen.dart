import '../../notifications/delivery.dart';
import '../../notifications/preferences.dart';
import 'assistant_screen.dart';
import 'profile_screen.dart';
import '../../domain/task.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'calendar_screen.dart';
import 'categories_screen.dart';
import 'home_screen.dart';
import 'focus_screen.dart';
import 'insights_screen.dart';
import 'rewards_screen.dart';
import 'notifications_screen.dart';
import 'task_editor_screen.dart';
import 'tasks_screen.dart';

/// Main navigation: animated page switcher + custom floating bottom bar.
class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> with WidgetsBindingObserver {
  String? _lastQueue;
  DateTime _previous = DateTime.now();
  DateTime? _planned;

  void _feedback(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));
  }

  Future<void> _schedule(List<Notice> queue) async {
    if (!Delivery.android) return;
    final signature = queue.take(200).map((e) => e.signature).join('\n');
    if (signature == _lastQueue) return;
    _lastQueue = signature;
    try {
      await Delivery.reconcile(queue);
    } catch (_) {
      _lastQueue = null;
      _feedback('Android could not update reminders. Check app permissions.');
    }
  }

  void _tick() {
    final now = DateTime.now();
    final before = _previous;
    _previous = now;
    final prefs = ref.read(alertPrefsProvider);
    final at = prefs.on(now);
    final daily = prefs.daily && at.isAfter(before) && !at.isAfter(now) &&
        (_planned == null || _planned!.day != now.day || _planned!.month != now.month);
    if (daily) {
      _planned = now;
      _feedback('Plan your day · Open Assistant to choose your tasks.');
    }
    if (prefs.system && !Delivery.android) {
      final batch = <Notice>[
        if (daily) Notice('plan:$at','Plan your day','Open Taskly Assistant.',at),
        for (final a in allAlerts(ref.read(tasksProvider),prefs))
          if (a.fireAt.isAfter(before) && !a.fireAt.isAfter(now) &&
              !ref.read(dismissedRemindersProvider).contains(a.key))
            asNotice(a),
      ];
      if (batch.isNotEmpty) {
        final n = batch.length == 1 ? batch.first :
            Notice('batch:$now','Taskly','${batch.length} reminders are ready.',now);
        if (!Delivery.send(n)) _feedback('Check your browser notification permission.');
      }
    }
    ref.read(nowProvider.notifier).tick();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lastQueue = null;
      _tick();
    }
  }

  int _index = 0;
  Timer? _clock;
  static const _pages = [HomeScreen(), TasksScreen(), CalendarScreen(), CategoriesScreen(), FocusScreen(), InsightsScreen(), RewardsScreen(), AssistantScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual<List<Notice>>(queueProvider, (_, next) => _schedule(next),
        fireImmediately: true);
    _clock = Timer.periodic(const Duration(seconds: 10), (_) => _tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<List<ReminderAlert>>(dueRemindersProvider, (prev, next) {
      final seen = (prev ?? const <ReminderAlert>[]).map((a) => a.key).toSet();
      final fresh = next.where((a) => !seen.contains(a.key)).toList();
      if (fresh.isEmpty) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(fresh.length == 1
              ? 'Reminder: ${fresh.first.task.title}'
              : '${fresh.length} new reminders'),
          action: SnackBarAction(
            label: 'View',
            onPressed: () => Navigator.push(context, slideRoute(const NotificationsScreen())),
          ),
        ));
    });

    final reduced = MediaQuery.disableAnimationsOf(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    ref.listen<List<Task>>(tasksProvider,(old, tasks) {
      if (old == null || !ref.read(profileProvider).celebrate) return;
      final open = old.where((t) => !t.completed).map((t) => t.id).toSet();
      if (!tasks.any((t) => t.completed && open.contains(t.id) && !t.recurrence.isRecurring)) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(duration:const Duration(seconds:2),
          content:Row(children:[
            TweenAnimationBuilder<double>(
              duration:reduced ? Duration.zero : const Duration(milliseconds:400),
              curve:Curves.easeOutBack, tween:Tween(begin:0.4,end:1.0),
              builder:(_,v,child) => Transform.scale(scale:v,child:child),
              child:const Icon(Icons.stars_rounded,color:Colors.amber)),
            const SizedBox(width:12),
            const Expanded(child:Text('Task complete · +10 XP')),
          ])));
    });
    final page = Center(child:ConstrainedBox(
      constraints:BoxConstraints(maxWidth:wide ? 860 : 700),
      child:AnimatedSwitcher(
        duration:reduced ? Duration.zero : const Duration(milliseconds:250),
        child:KeyedSubtree(key:ValueKey(_index),child:_pages[_index]))));
    if (wide) {
      const items = [
        (0,Icons.home_outlined,'Home'), (7,Icons.auto_awesome_outlined,'Assistant'),
        (1,Icons.checklist_rounded,'Tasks'), (2,Icons.calendar_month_outlined,'Calendar'),
        (3,Icons.category_outlined,'Lists'), (4,Icons.center_focus_strong,'Focus'),
        (5,Icons.insights,'Insights'), (6,Icons.emoji_events_outlined,'Rewards'),
      ];
      final cs = Theme.of(context).colorScheme;
      return Scaffold(body:Row(children:[
        SizedBox(width:232,child:Material(color:cs.surface,child:SafeArea(child:ListView(
          key: const ValueKey('desktop-menu'),
          padding:const EdgeInsets.symmetric(horizontal:14,vertical:24),
          children:[
            Row(children:[const SizedBox(width:12),Icon(Icons.task_alt,size:32,color:cs.primary),
              const SizedBox(width:10),Text('Taskly',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800))]),
            const SizedBox(height:24),
            FilledButton.icon(onPressed:() => Navigator.push(context,slideRoute(const TaskEditorScreen())),
              icon:const Icon(Icons.add),label:const Text('New task')),
            const SizedBox(height:20),
            for (final item in items)
              Padding(padding:const EdgeInsets.only(bottom:4),child:Material(
                color:_index == item.$1 ? cs.primaryContainer : Colors.transparent,
                borderRadius:BorderRadius.circular(16),
                child:ListTile(key:ValueKey('route-${item.$3}'),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16)),
                  selected:_index==item.$1,selectedColor:cs.onPrimaryContainer,
                  leading:Icon(item.$2),title:Text(item.$3),
                  onTap:() => setState(() => _index=item.$1)))),
            const Divider(height:28),
            ListTile(key:const ValueKey('route-Your space'),leading:const Icon(Icons.person_outline),title:const Text('Your space'),
              onTap:() => Navigator.push(context,slideRoute(const ProfileScreen()))),
          ],
        )))),
        const VerticalDivider(width:1),
        Expanded(child:page),
      ]));
    }
    return Scaffold(
      extendBody:true,
      body:page,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Row(children: [
              Expanded(
                child: SizedBox(
                  height: 68,
                  child: SoftCard(
                    padding: EdgeInsets.zero,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _NavItem(Icons.home_rounded, 'Home', _index == 0, () => setState(() => _index = 0)),
                        _NavItem(Icons.auto_awesome_outlined, 'Assistant', _index == 7, () => setState(() => _index = 7)),
                        _NavItem(Icons.checklist_rounded, 'Tasks', _index == 1, () => setState(() => _index = 1)),
                        _NavItem(Icons.calendar_month_rounded, 'Calendar', _index == 2, () => setState(() => _index = 2)),
                        _NavItem(Icons.category_rounded, 'Lists', _index == 3, () => setState(() => _index = 3)),
                        _NavItem(Icons.center_focus_strong_rounded, 'Focus', _index == 4, () => setState(() => _index = 4)),
                        _NavItem(Icons.insights_rounded, 'Insights', _index == 5, () => setState(() => _index = 5)),
                        _NavItem(Icons.emoji_events_rounded, 'Rewards', _index == 6, () => setState(() => _index = 6)),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _AddButton(onTap: () => Navigator.push(context, slideRoute(const TaskEditorScreen()))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem(this.icon, this.label, this.selected, this.onTap);
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? cs.primary : cs.onSurfaceVariant;
    return SizedBox(
      width: 92.0 + (MediaQuery.textScalerOf(context).scale(11) - 11).abs() * 9,
      key: ValueKey('compact-$label'),
      child: InkResponse(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? cs.primary.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, softWrap: false,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _AddButton extends StatefulWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<_AddButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(button:true,label:'New task',onTap:widget.onTap,
      child: GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed ? 0.9 : 1,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [AppColors.violet, AppColors.lavender],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.violet.withValues(alpha: 0.4),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 34),
        ),
      ),
    ));
  }
}
