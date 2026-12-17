import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'presentation/providers/providers.dart';
import 'presentation/screens/shell_screen.dart';

final restartApp = ValueNotifier<int>(0);

class TasklyApp extends ConsumerWidget {
  const TasklyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return MaterialApp(
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final reduce = !profile.motion || media.disableAnimations;
        return MediaQuery(data:media.copyWith(disableAnimations:reduce),
          child: child!);
      },
      title: 'Taskly',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(Brightness.light,profile.accent),
      darkTheme: AppTheme.build(Brightness.dark,profile.accent),
      themeMode: ref.watch(themeModeProvider),
      home: const ShellScreen(),
    );
  }
}
