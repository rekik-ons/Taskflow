import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../notifications/delivery.dart';
import '../../notifications/preferences.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';

class AlertSettingsScreen extends ConsumerStatefulWidget {
  const AlertSettingsScreen({super.key});
  @override
  ConsumerState<AlertSettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<AlertSettingsScreen> {
  bool busy = false;
  String? status;

  Future<void> save(AlertPrefs value, {bool permission = false}) async {
    setState(() { busy = true; status = null; });
    try {
      if (permission && !await Delivery.request()) {
        status = 'Permission unavailable. Check site or device permissions. In-app alerts still work.';
        return;
      }
      if (!mounted) return;
      await ref.read(alertPrefsProvider.notifier).updatePrefs(value);
    } catch (_) {
      status = 'Could not apply this change. Check permissions and local storage.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> test() async {
    setState(() => busy = true);
    try {
      final ok = await Delivery.test();
      status = ok ? 'Test sent. Check your notification centre.' :
          'No permission. Check the site or app settings.';
    } catch (_) {
      status = 'System notifications are unavailable here.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(alertPrefsProvider);
    final time = TimeOfDay(hour:p.minutes ~/ 60, minute:p.minutes % 60);
    return Scaffold(
      appBar: AppBar(title:const Text('Reminder settings')),
      body: AbsorbPointer(absorbing:busy, child:ListView(
        padding:const EdgeInsets.all(16),
        children:[
          SoftCard(padding:EdgeInsets.zero, child:Column(children:[
            SwitchListTile(
              title:Text(kIsWeb ? 'Browser notifications' : 'Device notifications'),
              subtitle:Text(kIsWeb ? 'Keep Taskly open. Chrome may delay background tabs.' :
                'Android may delay alarms to save power.'),
              value:p.system,
              onChanged:(v) => save(p.change(system:v),permission:v),
            ),
            if (p.system) TextButton.icon(onPressed:test,
              icon:const Icon(Icons.notifications_active_outlined),label:const Text('Send a test')),
          ])),
          if (busy) const LinearProgressIndicator(),
          if (status != null) Padding(padding:const EdgeInsets.all(12), child:Text(status!)),
          const SizedBox(height:16),
          SoftCard(padding:EdgeInsets.zero,child:Column(children:[
            SwitchListTile(title:const Text('Task reminders'),
              subtitle:const Text('Includes recurring tasks. All-day deadlines use 09:00.'),
              value:p.tasks,onChanged:(v) => save(p.change(tasks:v))),
            SwitchListTile(title:const Text('Upcoming deadlines'),
              subtitle:const Text('Add a one-hour warning to every dated task.'),
              value:p.upcoming,onChanged:p.tasks ? (v) => save(p.change(upcoming:v)) : null),
          ])),
          const SizedBox(height:16),
          SoftCard(padding:EdgeInsets.zero,child:Column(children:[
            SwitchListTile(title:const Text('Daily planning'),
              subtitle:const Text('A daily prompt to plan with Assistant.'),
              value:p.daily,onChanged:(v) => save(p.change(daily:v))),
            if (p.daily) ListTile(
              leading:const Icon(Icons.schedule_outlined),
              title:Text(time.format(context)),trailing:const Icon(Icons.edit_outlined),
              onTap:() async {
                final t = await showTimePicker(context:context,initialTime:time);
                if (t != null && mounted) await save(p.change(minutes:t.hour*60+t.minute));
              }),
          ])),
          const Padding(padding:EdgeInsets.all(12),child:Text(
            'In-app reminders work without system permission. System alerts can show task titles on your lock screen.')),
        ],
      )),
    );
  }
}
