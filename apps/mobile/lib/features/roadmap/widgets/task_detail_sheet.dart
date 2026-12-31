import 'package:bloompath/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../pathway_task_edits.dart';

class TaskDetailSheet extends ConsumerWidget {
  const TaskDetailSheet({super.key, required this.task, required this.taskKey});

  final Task task;
  final PathwayTaskKey taskKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final edit = ref.watch(
      pathwayTaskEditsProvider.select((edits) => edits[taskKey]),
    );
    final controller = ref.read(pathwayTaskEditsProvider.notifier);
    final status = pathwayTaskStatus(task, edit);
    final complete = status == PathwayTaskStatus.completed;
    final skipped = status == PathwayTaskStatus.skipped;
    final savedTime = task.customReminderTime ?? task.recommendedTime;
    final reminderText =
        edit?.reminder?.format(context) ?? savedTime ?? 'No reminder set';
    final safety = task.safetyNote?.trim();
    final schedule = task.dayOfWeek.isEmpty
        ? task.frequency.replaceAll('_', ' ')
        : '${task.frequency.replaceAll('_', ' ')} · ${task.dayOfWeek.join(', ')}';
    final variations = {
      'Main variation': task.mainVariation,
      'Easier variation': task.easierVariation,
      'Progression tip': task.progressionTip,
    };
    final hasVariations = variations.values.any(
      (text) => text?.trim().isNotEmpty ?? false,
    );
    final details = [
      if (task.sets case final sets?) '$sets sets',
      if (task.repetitions case final reps?) '$reps reps',
      if (task.holdDurationSeconds case final seconds?) '$seconds sec hold',
      if (task.restBetweenSets?.trim() case final rest? when rest.isNotEmpty)
        'Rest: $rest',
    ];

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                children: [
                  Text(task.title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  Text(
                    '${task.durationMinutes} min · $schedule',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (details.isNotEmpty)
                    Text(details.join(' · '), style: theme.textTheme.bodySmall),
                  if (task.description.trim().isNotEmpty)
                    _TaskSection(
                      title: 'Instructions',
                      child: Text(task.description.trim()),
                    ),
                  if (task.equipmentNeeded.isNotEmpty)
                    _TaskSection(
                      title: 'Equipment',
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final item in task.equipmentNeeded)
                            Chip(label: Text(item)),
                        ],
                      ),
                    ),
                  if (safety != null && safety.isNotEmpty)
                    _TaskSection(
                      title: 'Safety note',
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(safety),
                        ),
                      ),
                    ),
                  if (hasVariations)
                    _TaskSection(
                      title: 'Variations & progression',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final entry in variations.entries)
                            if (entry.value?.trim() case final value?
                                when value.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text('${entry.key}: $value'),
                              ),
                        ],
                      ),
                    ),
                  _TaskSection(
                    title: 'Reminder',
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(reminderText),
                        TextButton.icon(
                          onPressed: () async {
                            final selected = await showTimePicker(
                              context: context,
                              initialTime:
                                  edit?.reminder ??
                                  _readTime(savedTime) ??
                                  TimeOfDay.now(),
                            );
                            if (selected != null && context.mounted) {
                              controller.setReminder(taskKey, selected);
                            }
                          },
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit Reminder Time'),
                        ),
                      ],
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Modify / Adapt Task'),
                          content: const Text(
                            'Task adaptations will be available in a future update.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('OK'),
                            ),
                          ],
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded),
                      label: const Text('Modify / Adapt Task'),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: () => controller.setStatus(
                      taskKey,
                      complete
                          ? PathwayTaskStatus.pending
                          : PathwayTaskStatus.completed,
                    ),
                    icon: Icon(
                      complete ? Icons.undo_rounded : Icons.check_rounded,
                    ),
                    label: Text(complete ? 'Undo complete' : 'Complete'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => controller.setStatus(
                      taskKey,
                      skipped
                          ? PathwayTaskStatus.pending
                          : PathwayTaskStatus.skipped,
                    ),
                    icon: const Icon(Icons.skip_next_rounded),
                    label: Text(skipped ? 'Undo skip' : 'Skip'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  TimeOfDay? _readTime(String? value) {
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})\s*(am|pm)?$',
      caseSensitive: false,
    ).firstMatch(value?.trim() ?? '');
    if (match == null) return null;
    var hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    final half = match[3]?.toLowerCase();
    if (minute > 59 || hour > 23 || (half != null && (hour < 1 || hour > 12))) {
      return null;
    }
    if (half != null) hour = hour % 12 + (half == 'pm' ? 12 : 0);
    return TimeOfDay(hour: hour, minute: minute);
  }
}

class _TaskSection extends StatelessWidget {
  const _TaskSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}
