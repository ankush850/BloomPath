import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/roadmap_provider.dart';

extension TaskReminder on Task {
  String get reminder {
    final custom = customReminderTime?.trim() ?? '';
    // Some templates use relative times such as 'during_screen_breaks'.
    return custom.isNotEmpty
        ? custom
        : recommendedTime?.trim().replaceAll('_', ' ') ?? '';
  }

  TimeOfDay get pickerTime {
    final match = RegExp(
      r'^([01]?\d|2[0-3]):([0-5]\d)\s*(AM|PM)?$',
    ).firstMatch(reminder.toUpperCase());
    if (match == null) return TimeOfDay.now();
    var hour = int.parse(match[1]!);
    final period = match[3];
    if (period != null) {
      if (hour < 1 || hour > 12) return TimeOfDay.now();
      hour = hour % 12 + (period == 'PM' ? 12 : 0);
    }
    return TimeOfDay(hour: hour, minute: int.parse(match[2]!));
  }
}

/// Watches the same saved task as the timeline, including while the modal is open.
class TaskDetailSheet extends ConsumerStatefulWidget {
  const TaskDetailSheet({
    super.key,
    required this.pathwayId,
    required this.phaseIndex,
    required this.taskIndex,
    this.onAdapt,
  });

  final String pathwayId;
  final int phaseIndex;
  final int taskIndex;
  final ValueChanged<Task>? onAdapt;

  @override
  ConsumerState<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends ConsumerState<TaskDetailSheet> {
  bool _saveFailed = false;

  Future<void> _save(Future<void> Function(RoadmapNotifier) update) async {
    if (_saveFailed) setState(() => _saveFailed = false);
    try {
      await update(ref.read(roadmapProvider.notifier));
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
    }
  }

  Future<void> _setStatus({bool completed = false, bool skipped = false}) =>
      _save(
        (notifier) => notifier.setTaskStatus(
          widget.pathwayId,
          widget.phaseIndex,
          widget.taskIndex,
          completed: completed,
          skipped: skipped,
        ),
      );

  Future<void> _editReminder(Task task) async {
    final time = await showTimePicker(
      context: context,
      initialTime: task.pickerTime,
    );
    if (time == null || !mounted) return;
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    await _save(
      (notifier) => notifier.setReminderTime(
        widget.pathwayId,
        widget.phaseIndex,
        widget.taskIndex,
        '$hour:$minute',
      ),
    );
  }

  void _adapt(Task task) {
    final adapt = widget.onAdapt;
    if (adapt != null) {
      adapt(task);
      return;
    }
    final easier = task.easierVariation?.trim() ?? '';
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Adapt this task'),
        content: Text(
          easier.isEmpty
              ? 'Try a different reminder time or skip this task and come back to it later. You can undo a skip at any time.'
              : 'Try the easier variation first.\n\n$easier\n\nYour original plan stays the same.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roadmapProvider);
    final pathway = state.pathwayById(widget.pathwayId);
    final task = state.taskAt(
      widget.pathwayId,
      widget.phaseIndex,
      widget.taskIndex,
    );
    if (pathway == null || task == null) {
      return const SafeArea(
        child: Padding(
          padding: AppSpacing.cardPadding,
          child: Text('Task unavailable.'),
        ),
      );
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = state.isMutating;
    final editable = pathway.status.isEditable;
    final reminder = task.reminder;
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: 12,
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Instructions(task: task),
                    if (editable || reminder.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      const Divider(),
                      TextButton(
                        key: const Key('task_reminder'),
                        onPressed: !editable || busy
                            ? null
                            : () => _editReminder(task),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: AppSpacing.sm,
                                children: [
                                  Text(
                                    editable
                                        ? 'Edit Reminder Time'
                                        : 'Reminder',
                                  ),
                                  if (reminder.isNotEmpty)
                                    Text(
                                      reminder,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (editable)
                      OutlinedButton.icon(
                        key: const Key('task_adapt'),
                        onPressed: busy ? null : () => _adapt(task),
                        icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                        label: const Text(
                          'Modify / Adapt Task',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_saveFailed)
              Semantics(
                liveRegion: true,
                child: Text(
                  'Could not save this change. Please try again.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.error,
                  ),
                ),
              ),
            if (editable) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      key: const Key('task_complete'),
                      onPressed: busy
                          ? null
                          : () => _setStatus(completed: !task.isCompleted),
                      style: FilledButton.styleFrom(padding: buttonPadding),
                      icon: Icon(
                        task.isCompleted
                            ? Icons.undo_rounded
                            : Icons.check_rounded,
                        size: 20,
                      ),
                      label: Text(
                        task.isCompleted ? 'Undo completion' : 'Complete',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: FilledButton.tonalIcon(
                      key: const Key('task_skip'),
                      onPressed: busy
                          ? null
                          : () => _setStatus(skipped: !task.isSkipped),
                      style: FilledButton.styleFrom(padding: buttonPadding),
                      icon: Icon(
                        task.isSkipped
                            ? Icons.undo_rounded
                            : Icons.fast_forward_rounded,
                        size: 20,
                      ),
                      label: Text(
                        task.isSkipped ? 'Undo skip' : 'Skip',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Instructions extends StatelessWidget {
  const _Instructions({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final equipment = task.equipmentNeeded
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final days = task.dayOfWeek.map((d) => d.trim()).where((d) => d.isNotEmpty);
    final frequency = task.frequency.trim().replaceAll('_', ' ');
    final schedule = [
      if (task.durationMinutes > 0) '${task.durationMinutes} min',
      if (frequency.isNotEmpty)
        frequency[0].toUpperCase() + frequency.substring(1),
      if (days.isNotEmpty) days.join(', '),
    ];
    final exercise = [
      if (task.sets case final count? when count > 0)
        count == 1 ? '1 set' : '$count sets',
      if (task.repetitions case final count? when count > 0)
        count == 1 ? '1 rep' : '$count reps',
      if (task.holdDurationSeconds case final seconds? when seconds > 0)
        '$seconds sec hold',
      if (task.restBetweenSets?.trim() case final rest? when rest.isNotEmpty)
        '$rest rest',
    ];
    final safety = task.safetyNote?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (task.isCompleted || task.isSkipped) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              task.isCompleted ? 'Completed' : 'Skipped',
              style: text.labelLarge?.copyWith(color: colors.primary),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        Text(task.title, style: text.headlineMedium),
        if (schedule.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 18, color: colors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  schedule.join('  ·  '),
                  style: text.labelLarge?.copyWith(color: colors.primary),
                ),
              ),
            ],
          ),
        ],
        if (task.description.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(task.description.trim(), style: text.bodyLarge),
        ],
        if (exercise.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(exercise.join(' · '), style: text.titleSmall),
        ],
        if (equipment.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Equipment', style: text.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final item in equipment)
                Container(
                  padding: AppSpacing.chipPadding,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  child: Text(
                    item,
                    style: text.labelMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (safety.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: dark
                  ? AppColors.warningContainerDark
                  : AppColors.warningContainerLight,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.health_and_safety_outlined,
                  semanticLabel: 'Safety note',
                  size: 20,
                  color: dark ? AppColors.warningDark : const Color(0xFF92400E),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(safety, style: text.bodyMedium)),
              ],
            ),
          ),
        ],
        for (final (label, tip) in [
          ('Main variation', task.mainVariation?.trim() ?? ''),
          ('Easier variation', task.easierVariation?.trim() ?? ''),
          ('Progression tip', task.progressionTip?.trim() ?? ''),
        ])
          if (tip.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              label,
              style: text.titleSmall?.copyWith(color: colors.primary),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(tip, style: text.bodyMedium),
          ],
      ],
    );
  }
}
