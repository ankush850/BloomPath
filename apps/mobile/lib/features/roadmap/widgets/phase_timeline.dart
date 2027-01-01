import 'package:flutter/material.dart';

import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/features/roadmap/widgets/task_detail_sheet.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/services/firestore_service.dart';

/// Mounted once per (pathway, highlighted task) by RoadmapDetailScreen.
/// Only expanded phases lay out task rows, including off-screen link targets.
class PhaseTimeline extends StatefulWidget {
  const PhaseTimeline({super.key, required this.pathway, this.highlightTaskId});

  final PersistedPathway pathway;
  final String? highlightTaskId;

  @override
  State<PhaseTimeline> createState() => _PhaseTimelineState();
}

class _PhaseTimelineState extends State<PhaseTimeline> {
  final _anchor = GlobalKey();
  (int, int)? _target;

  @override
  void initState() {
    super.initState();
    final id = widget.highlightTaskId;
    if (id == null || id.trim().isEmpty) return;
    for (final (i, phase) in widget.pathway.roadmap.phases.indexed) {
      final j = phase.tasks.indexWhere((task) => task.taskId == id);
      if (j == -1) continue;
      // A template may repeat a task ID. Only the first match gets the key.
      _target = (i, j);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
        final row = _anchor.currentContext;
        if (row == null) return;
        Scrollable.ensureVisible(row, alignment: 0.25);
        _openTask(i, j);
      });
      break;
    }
  }

  void _openTask(int phaseIndex, int taskIndex) {
    final pathwayId = widget.pathway.id;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).cardTheme.color,
      builder: (_) => TaskDetailSheet(
        pathwayId: pathwayId,
        phaseIndex: phaseIndex,
        taskIndex: taskIndex,
      ),
    );
  }

  String _phaseSummary(Phase phase) {
    final weeks = phase.weeks?.trim() ?? '';
    final duration = phase.durationWeeks;
    final done = phase.tasks.where((task) => task.isCompleted).length;
    return [
      if (weeks.isNotEmpty)
        int.tryParse(weeks) == null ? 'Weeks $weeks' : 'Week $weeks'
      else if (duration != null && duration > 0)
        duration == 1 ? '1 week' : '$duration weeks',
      '$done / ${phase.tasks.length}',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final phases = widget.pathway.roadmap.phases;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (phases.isEmpty) {
      return const Text('This pathway has no phases yet.');
    }
    return Column(
      children: [
        for (final (i, phase) in phases.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm + 4),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: Key('phase_$i'),
                initiallyExpanded: i == (_target?.$1 ?? 0),
                shape: const Border(),
                minTileHeight: 64,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Text(
                    '${phase.phaseNumber}',
                    semanticsLabel: 'Phase ${phase.phaseNumber}',
                  ),
                ),
                title: Text(phase.title, style: theme.textTheme.titleMedium),
                subtitle: Text(
                  _phaseSummary(phase),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                children: [
                  const Divider(),
                  if (phase.description?.trim().isNotEmpty ?? false)
                    Padding(
                      padding: AppSpacing.cardPadding,
                      child: Text(
                        phase.description!.trim(),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  if (phase.tasks.isEmpty)
                    const Padding(
                      padding: AppSpacing.cardPadding,
                      child: Text('No tasks in this phase.'),
                    ),
                  for (final (j, task) in phase.tasks.indexed)
                    _TaskRow(
                      key: _target == (i, j) ? _anchor : null,
                      rowKey: Key('task_${i}_$j'),
                      task: task,
                      highlighted: _target == (i, j),
                      last: j == phase.tasks.length - 1,
                      onTap: () => _openTask(i, j),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    super.key,
    required this.rowKey,
    required this.task,
    required this.highlighted,
    required this.last,
    required this.onTap,
  });

  final Key rowKey;
  final Task task;
  final bool highlighted;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, label) = task.isCompleted
        ? (Icons.check_circle_rounded, 'Completed')
        : task.isSkipped
        ? (Icons.fast_forward_rounded, 'Skipped')
        : (Icons.radio_button_unchecked_rounded, 'Pending');
    final reminder = task.reminder;
    final detailColor = highlighted
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    return Material(
      color: highlighted ? colors.primaryContainer : Colors.transparent,
      child: InkWell(
        key: rowKey,
        onTap: onTap,
        child: Stack(
          children: [
            if (!last)
              Positioned(
                left: 31,
                top: 42,
                bottom: 0,
                child: VerticalDivider(
                  width: 2,
                  thickness: 2,
                  color: colors.outlineVariant,
                ),
              ),
            Padding(
              padding: AppSpacing.cardPadding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 32,
                    child: Icon(
                      icon,
                      size: 22,
                      semanticLabel: label,
                      color: task.isSkipped ? detailColor : colors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(task.title, style: theme.textTheme.titleSmall),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm + 4,
                          runSpacing: AppSpacing.xs,
                          children: [
                            if (task.durationMinutes > 0)
                              _Meta(
                                Icons.schedule_rounded,
                                '${task.durationMinutes} min',
                                detailColor,
                              ),
                            if (reminder.isNotEmpty)
                              _Meta(
                                Icons.notifications_none_rounded,
                                reminder,
                                detailColor,
                              ),
                            if (task.isSkipped)
                              _Meta(
                                Icons.fast_forward_rounded,
                                'Skipped',
                                detailColor,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: detailColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.label, this.color);
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
