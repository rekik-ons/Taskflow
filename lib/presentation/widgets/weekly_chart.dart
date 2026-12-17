import 'package:flutter/material.dart';

import '../../core/utils.dart';
import '../providers/providers.dart';
import 'common.dart';

/// Animated bar chart of tasks completed during the last 7 days.
class WeeklyChart extends StatelessWidget {
  const WeeklyChart({super.key, required this.data});
  final List<DayCount> data;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final maxCount = data.fold<int>(1, (m, d) => d.count > m ? d.count : m);
    final total = data.fold<int>(0, (s, d) => s + d.count);

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('This week', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          Text('$total completed', style: tt.labelMedium?.copyWith(color: cs.outline)),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 128,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < data.length; i++)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('${data[i].count}',
                      style: tt.labelSmall?.copyWith(
                          color: data[i].count == 0 ? cs.outline.withValues(alpha: 0.5) : cs.onSurface,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: data[i].count / maxCount),
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: 500 + i * 70),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Container(
                      width: 22,
                      height: 6 + 70 * v,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: i == data.length - 1
                            ? cs.primary
                            : cs.primary.withValues(alpha: data[i].count == 0 ? 0.18 : 0.55),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(weekdayShort(data[i].day.weekday),
                      style: tt.labelSmall?.copyWith(
                          color: i == data.length - 1 ? cs.primary : cs.outline,
                          fontWeight: i == data.length - 1 ? FontWeight.w800 : FontWeight.w500)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
