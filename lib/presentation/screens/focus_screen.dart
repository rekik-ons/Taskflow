import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../domain/task.dart';
import '../providers/providers.dart';

class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});
  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  Timer? _timer;
  int _focusMinutes = 25;
  int _shortBreak = 5;
  int _longBreak = 15;
  int _remaining = 25 * 60;
  int _sessions = 0;
  String _mode = 'Focus';
  bool _running = false;
  String? _taskId;

  @override
  void initState() {
    super.initState();
    _sessions = Hive.box<String>('focus_sessions').length;
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  void _start() {
    if (_running) return;
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining <= 1) { _timer?.cancel(); _finish(); }
      else if (mounted) setState(() => _remaining--);
    });
  }

  void _pause() { _timer?.cancel(); setState(() => _running = false); }
  void _reset() { _timer?.cancel(); setState(() { _running = false; _remaining = _duration * 60; }); }
  int get _duration => _mode == 'Focus' ? _focusMinutes : (_mode == 'Short break' ? _shortBreak : _longBreak);

  Future<void> _finish() async {
    final wasFocus = _mode == 'Focus';
    if (wasFocus) {
      _sessions++;
      await Hive.box<String>('focus_sessions').add(jsonEncode({
        'date': DateTime.now().toIso8601String(), 'minutes': _focusMinutes,
        'taskId': _taskId,
      }));
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _mode = wasFocus ? (_sessions % 4 == 0 ? 'Long break' : 'Short break') : 'Focus';
      _remaining = _duration * 60;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(wasFocus ? 'Focus session complete. Take a break!' : 'Break complete. Ready to focus?')));
  }

  Future<void> _editDurations() async {
    final focus = TextEditingController(text: '$_focusMinutes');
    final short = TextEditingController(text: '$_shortBreak');
    final long = TextEditingController(text: '$_longBreak');
    final result = await showDialog<List<int>>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Timer durations'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        _durationField('Focus (minutes)', focus), _durationField('Short break', short), _durationField('Long break', long),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () {
        final values = [focus, short, long].map((c) => int.tryParse(c.text) ?? 0).toList();
        if (values.every((v) => v >= 1 && v <= 180)) Navigator.pop(ctx, values);
      }, child: const Text('Save'))],
    ));
    focus.dispose(); short.dispose(); long.dispose();
    if (result != null && mounted) setState(() { _focusMinutes = result[0]; _shortBreak = result[1]; _longBreak = result[2]; _remaining = _duration * 60; });
  }

  Widget _durationField(String label, TextEditingController controller) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(controller: controller, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label)),
  );

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).where((t) => !t.completed).toList();
    final cs = Theme.of(context).colorScheme;
    final minutes = (_remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    final progress = 1 - (_remaining / (_duration * 60));
    final allSessions = Hive.box<String>('focus_sessions').values.toList();
    final todaySessions = allSessions.map((raw) => jsonDecode(raw) as Map<String, dynamic>).where((data) {
      final date = DateTime.tryParse(data['date'] as String? ?? '');
      final now = DateTime.now();
      return date != null && date.year == now.year && date.month == now.month && date.day == now.day;
    }).toList();
    final todayMinutes = todaySessions.fold<int>(0, (sum, data) => sum + ((data['minutes'] as num?)?.toInt() ?? 0));
    final history = allSessions.reversed.take(5).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Focus mode'), actions: [IconButton(tooltip: 'Timer settings', onPressed: _running ? null : _editDurations, icon: const Icon(Icons.tune_rounded))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: [
        SegmentedButton<String>(segments: const [ButtonSegment(value: 'Focus', label: Text('Focus'), icon: Icon(Icons.bolt_rounded)), ButtonSegment(value: 'Short break', label: Text('Short'), icon: Icon(Icons.coffee_rounded)), ButtonSegment(value: 'Long break', label: Text('Long'), icon: Icon(Icons.self_improvement_rounded))], selected: {_mode}, onSelectionChanged: _running ? null : (s) => setState(() { _mode = s.first; _remaining = _duration * 60; })),
        const SizedBox(height: 26),
        Center(child: SizedBox(width: 260, height: 260, child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(child: CircularProgressIndicator(value: progress, strokeWidth: 12, strokeCap: StrokeCap.round, backgroundColor: cs.surfaceContainerHighest)),
          Column(mainAxisSize: MainAxisSize.min, children: [Text(_mode.toUpperCase(), style: TextStyle(letterSpacing: 2, color: cs.onSurfaceVariant, fontWeight: FontWeight.bold)), const SizedBox(height: 8), Text('$minutes:$seconds', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800)), Text(_running ? 'Stay in the zone' : 'Ready when you are', style: TextStyle(color: cs.onSurfaceVariant))]),
        ]))),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [FilledButton.icon(onPressed: _running ? _pause : _start, icon: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded), label: Text(_running ? 'Pause' : 'Start'), style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14))), const SizedBox(width: 12), OutlinedButton.icon(onPressed: _reset, icon: const Icon(Icons.refresh_rounded), label: const Text('Reset'))]),
        const SizedBox(height: 24),
        Text('Focus on a task', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 8),
        DropdownButtonFormField<String?>(value: _taskId, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'No task selected'), items: [const DropdownMenuItem<String?>(value: null, child: Text('No task selected')), ...tasks.map((t) => DropdownMenuItem<String?>(value: t.id, child: Text(t.title, overflow: TextOverflow.ellipsis)))], onChanged: _running ? null : (v) => setState(() => _taskId = v)),
        const SizedBox(height: 22),
        Row(children: [Expanded(child: _FocusMetric(value: '${todaySessions.length}', label: 'Sessions today', icon: Icons.timer_rounded)), const SizedBox(width: 12), Expanded(child: _FocusMetric(value: '$todayMinutes', label: 'Focus minutes', icon: Icons.hourglass_bottom_rounded))]),
        const SizedBox(height: 22), Text('Recent sessions', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 8),
        if (history.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Your completed focus sessions will appear here.')))
        else ...history.map((raw) { final data = jsonDecode(raw) as Map<String, dynamic>; final date = DateTime.tryParse(data['date'] as String? ?? ''); return Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.check_rounded)), title: Text('${data['minutes']} minutes'), subtitle: Text(date == null ? 'Completed' : '${date.day}/${date.month}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}'))); }),
      ]),
    );
  }
}

class _FocusMetric extends StatelessWidget {
  const _FocusMetric({required this.value, required this.label, required this.icon});
  final String value, label; final IconData icon;
  @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [Icon(icon, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 5), Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), Text(label, style: Theme.of(context).textTheme.labelSmall)])));
}
