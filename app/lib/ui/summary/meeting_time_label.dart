// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import 'summary_theme.dart';

class MeetingTimeLabel extends StatelessWidget {
  const MeetingTimeLabel({
    super.key,
    required this.start,
    required this.end,
    required this.solarClock,
    required this.color,
  });

  final DateTime start;
  final DateTime end;
  final SolarClock? solarClock;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = meetingTimeText(start, end, clock: solarClock);
    final theme = Theme.of(context).textTheme;
    const figures = [FontFeature.tabularFigures()];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text.primary,
          style: theme.bodyMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
            fontFeatures: figures,
          ),
        ),
        if (text.secondary case final secondary?)
          Text(
            secondary,
            style: theme.bodySmall?.copyWith(
              color: context.mutedColor,
              fontFeatures: figures,
            ),
          ),
      ],
    );
  }
}
