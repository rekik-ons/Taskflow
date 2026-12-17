import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/theme.dart';
import '../../data/backup.dart';
import '../../domain/profile.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';

class WelcomePanel extends ConsumerWidget {
  const WelcomePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding:const EdgeInsets.only(bottom:16),
    child:SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Welcome to Taskly',style:Theme.of(context).textTheme.titleLarge),
      const SizedBox(height:8),
      const Text('Use + to add a task or describe it in Assistant. Pick a task in Focus to start a timer, then check Rewards for your progress.'),
      const SizedBox(height:12),
      const Text('Your data stays in this browser. Export a backup before switching devices.'),
      const SizedBox(height:12),
      Wrap(spacing:10,children:[
        FilledButton(onPressed:() => Navigator.push(context,slideRoute(const ProfileScreen())),
          child:const Text('Personalize')),
        TextButton(onPressed:() async {
          final next = ref.read(profileProvider).dismissWelcome();
          await ref.read(profileProvider.notifier).save(next);
        },child:const Text('Got it')),
      ]),
    ])),
  );
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<ProfileScreen> {
  late final initial = ref.read(profileProvider);
  late final name = TextEditingController(text:initial.name);
  late int accent = initial.accent;
  late bool motion = initial.motion, celebrate = initial.celebrate;
  late final hidden = {...initial.hidden};
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() operation) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await operation();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:Text('Could not finish. Check the Taskly file and available browser storage.')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    await ref.read(profileProvider.notifier).save(Profile(name:name.text.trim(),
        motion:motion,celebrate:celebrate,hidden:Set.unmodifiable(hidden),
        accent:accent,welcome:false));
    if (mounted) { setState(() => busy = false); WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); }); }
  }

  Future<void> exportFile() async {
    final bytes = Uint8List.fromList(utf8.encode(Backup.encode(Backup.capture())));
    await FilePicker.platform.saveFile(
      fileName:'taskly-${DateTime.now().millisecondsSinceEpoch}.json',bytes:bytes);
  }

  Future<void> replace(bool erase) async {
    Snapshot next;
    if (erase) {
      next = Backup.empty();
    } else {
      final file = await FilePicker.platform.pickFiles(type:FileType.custom,
        allowedExtensions:['json'],withData:true);
      if (file == null) return;
      next = Backup.parse(utf8.decode(file.files.single.bytes!));
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(context:context,builder:(ctx) => AlertDialog(
      title:Text(erase ? 'Erase local data?' : 'Restore this backup?'),
      content:Text((erase ? 'This resets Taskly in this browser.' :
          'Import ${next["tasks"]!.length} tasks and ${next["focus_sessions"]!.length} focus sessions.') +
          ' All current tasks, files, preferences and history will be replaced. Export a backup first. Close other Taskly tabs.'),
      actions:[
        TextButton(onPressed:() => Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:() => Navigator.pop(ctx,true),
          child:Text(erase ? 'Erase everything' : 'Replace local data')),
      ],
    ));
    if (ok != true || !mounted) return;
    await Backup.replace(next);
    restartApp.value++;
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return PopScope(canPop:!busy, child:Scaffold(
      appBar:AppBar(title:const Text('Your space')),
      body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:660),
        child:AbsorbPointer(absorbing:busy,child:ListView(
          padding:const EdgeInsets.fromLTRB(20,12,20,42),
          children:[
            if (busy) const LinearProgressIndicator(),
            SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Local profile',style:tt.titleLarge),
              const SizedBox(height:14),
              TextField(controller:name,maxLength:32,decoration:const InputDecoration(
                labelText:'Display name',hintText:'What should we call you?')),
              Text('Accent',style:tt.titleMedium),
              Wrap(spacing:8,children:[
                for (var i=0;i<AppTheme.accents.length;i++)
                  ChoiceChip(label:Text(AppTheme.labels[i]),selected:accent==i,
                    avatar:CircleAvatar(backgroundColor:AppTheme.accents[i]),
                    onSelected:(_) => setState(() => accent=i)),
              ]),
              const SizedBox(height:12),
              Wrap(spacing:8,children:[
                for (final mode in ThemeMode.values)
                  ChoiceChip(label:Text(mode.name),selected:ref.watch(themeModeProvider)==mode,
                    onSelected:(_) => ref.read(themeModeProvider.notifier).set(mode)),
              ]),
              SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Reduce motion'),
                value:!motion,onChanged:(v) => setState(() => motion=!v)),
              SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Celebrate completed tasks'),
                value:celebrate,onChanged:(v) => setState(() => celebrate=v)),
            ])),
            const SizedBox(height:14),
            SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Show on Home',style:tt.titleLarge),
              for (final entry in sections.entries)
                CheckboxListTile(contentPadding:EdgeInsets.zero,title:Text(entry.value),
                  value:!hidden.contains(entry.key),onChanged:(v) => setState(() {
                    if (v==true) {hidden.remove(entry.key);} else {hidden.add(entry.key);}
                  })),
              FilledButton.icon(onPressed:() => run(save),icon:const Icon(Icons.check),
                label:const Text('Save preferences')),
            ])),
            const SizedBox(height:14),
            SoftCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Your data',style:tt.titleLarge),
              const SizedBox(height:8),
              const Text('Backups contain saved data and attachments in plain JSON. Keep them private. Restoring turns system alerts off until you enable them again.'),
              ListTile(leading:const Icon(Icons.download),title:const Text('Export backup'),
                onTap:() => run(exportFile)),
              ListTile(leading:const Icon(Icons.restore),title:const Text('Restore backup'),
                onTap:() => run(() => replace(false))),
              ListTile(leading:const Icon(Icons.delete_outline),title:const Text('Erase local data'),
                textColor:Theme.of(context).colorScheme.error,onTap:() => run(() => replace(true))),
            ])),
          ],
        )),
      )),
    ));
  }
}
