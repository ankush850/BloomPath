import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pathway_schedule.dart';
import 'pathway_task_edits.dart';
import 'widgets/pathway_pause_button.dart';
import 'widgets/progress_sprig.dart';
import 'widgets/task_detail_sheet.dart';

class RoadmapDetailScreen extends ConsumerWidget {
  const RoadmapDetailScreen({
    super.key,
    required this.pathwayId,
    this.highlightTaskId,
  });

  final String pathwayId;
  final String? highlightTaskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(roadmapProvider);
    final pathway = state.pathways
        .where((pathway) => pathway.id == pathwayId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Pathway details')),
      body: SafeArea(
        top: false,
        child: pathway != null
            ? _PathwayTimeline(
                key: ValueKey((pathwayId, highlightTaskId)),
                pathway: pathway,
                highlightTaskId: highlightTaskId,
              )
            : Center(
                child: state.isLoading
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          state.errorMessage ?? 'This pathway is unavailable.',
                        ),
                      ),
              ),
      ),
    );
  }
}

class _PathwayTimeline extends ConsumerStatefulWidget {
  const _PathwayTimeline({
    super.key,
    required this.pathway,
    this.highlightTaskId,
  });

  final PersistedPathway pathway;
  final String? highlightTaskId;

  @override
  ConsumerState<_PathwayTimeline> createState() => _PathwayTimelineState();
}

class _PathwayTimelineState extends ConsumerState<_PathwayTimeline> {
  final _highlightedTile = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.highlightTaskId?.isNotEmpty != true) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final tile = _highlightedTile.currentContext;
      if (!mounted || tile == null) return;
      await Scrollable.ensureVisible(tile, alignment: 0.35);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (_findHighlightedTask() case final target?) {
        _openTask(target.task, target.key);
      }
    });
  }

  ({Task task, PathwayTaskKey key})? _findHighlightedTask() {
    final taskId = widget.highlightTaskId;
    if (taskId == null || taskId.isEmpty) return null;
    for (final (phaseIndex, phase) in widget.pathway.roadmap.phases.indexed) {
      for (final (taskIndex, task) in phase.tasks.indexed) {
        if (task.taskId == taskId) {
          return (
            task: task,
            key: pathwayTaskKey(widget.pathway.id, phaseIndex, taskIndex, task),
          );
        }
      }
    }
    return null;
  }

  void _openTask(Task task, PathwayTaskKey key) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => TaskDetailSheet(task: task, taskKey: key),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pathway = widget.pathway;
    final roadmap = pathway.roadmap;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final edits = ref.watch(pathwayTaskEditsProvider);
    final target = _findHighlightedTask()?.key;
    final total = pathway.taskCount;
    final schedule = PathwaySchedule(pathway, DateTime.now());
    final currentPhase = schedule.phaseIndex;
    final active = pathway.status == PathwayStatus.active;
    final completed = pathwayCompletedTasks(pathway, edits);
    final progress = total == 0 ? 0.0 : completed / total;
    final safety = roadmap.safetyDisclaimer.trim();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              roadmap.title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            if (roadmap.description.trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                roadmap.description.trim(),
                                style: TextStyle(
                                  color: colors.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      const ProgressSprig(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      SizedBox.square(
                        dimension: 76,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: progress,
                              color: colors.primary,
                              backgroundColor: colors.onPrimaryContainer
                                  .withValues(alpha: 0.16),
                              strokeCap: StrokeCap.round,
                              strokeWidth: 6,
                              semanticsLabel: 'Overall pathway progress',
                            ),
                            Center(
                              child: ExcludeSemantics(
                                child: Text(
                                  '${(progress * 100).round()}%',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$completed of $total tasks complete',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              switch (pathway.status) {
                                PathwayStatus.active => 'Active pathway',
                                PathwayStatus.paused => 'Paused pathway',
                                PathwayStatus.completed => 'Completed pathway',
                                PathwayStatus.archived => 'Archived pathway',
                              },
                              style: TextStyle(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            if (pathway.status == PathwayStatus.active ||
                                pathway.status == PathwayStatus.paused) ...[
                              const SizedBox(height: 6),
                              PathwayPauseButton(pathway: pathway),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: const Icon(Icons.health_and_safety_outlined),
              title: const Text('Safety Notes & Limitations'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  safety.isEmpty
                      ? 'No additional safety notes for this pathway.'
                      : safety,
                ),
              ],
            ),
          ),
          if (roadmap.milestones.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Weekly milestones', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (final milestone in roadmap.milestones)
                    _MilestoneRow(milestone: milestone),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text('Phase timeline', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (active && currentPhase != null) ...[
            Text(
              schedule.isRestDay
                  ? 'Week ${schedule.week} · Rest day'
                  : 'Week ${schedule.week} · ${roadmap.phases[currentPhase].title}',
              style: theme.textTheme.bodyMedium,
            ),
            if (schedule.optionalActivity case final activity?)
              Text(
                'Optional today: $activity',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
          ],
          if (roadmap.phases.isEmpty)
            const Text('This pathway has no phases yet.'),
          for (final (phaseIndex, phase) in roadmap.phases.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  key: PageStorageKey((
                    pathway.id,
                    phaseIndex,
                    target?.phaseIndex,
                  )),
                  initiallyExpanded:
                      phaseIndex == (target?.phaseIndex ?? currentPhase ?? 0),
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: Text('${phase.phaseNumber}'),
                  ),
                  title: Text(phase.title, style: theme.textTheme.titleMedium),
                  subtitle: Text(
                    phase.weeks?.trim().isNotEmpty == true
                        ? 'Weeks ${phase.weeks}'
                        : '${phase.tasks.length} ${phase.tasks.length == 1 ? 'task' : 'tasks'}',
                  ),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (phase.description?.trim() case final description?
                        when description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Text(description),
                      ),
                    if (phase.tasks.isEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Text('No tasks in this phase.'),
                      ),
                    for (final (taskIndex, task) in phase.tasks.indexed)
                      _taskTile(
                        task,
                        pathwayTaskKey(pathway.id, phaseIndex, taskIndex, task),
                        edits,
                        target,
                        dueToday: active && schedule.isDue(phaseIndex, task),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _taskTile(
    Task task,
    PathwayTaskKey key,
    Map<PathwayTaskKey, PathwayTaskEdit> edits,
    PathwayTaskKey? target, {
    required bool dueToday,
  }) {
    final edit = edits[key];
    final status = pathwayTaskStatus(task, edit);
    final statusLabel = switch (status) {
      PathwayTaskStatus.completed => 'Completed',
      PathwayTaskStatus.skipped => 'Skipped',
      PathwayTaskStatus.pending => null,
    };
    final reminder =
        edit?.reminder?.format(context) ??
        task.customReminderTime ??
        task.recommendedTime;
    final info = [
      '${task.durationMinutes} min',
      ?reminder,
      ?statusLabel,
      if (dueToday && status == PathwayTaskStatus.pending) 'Due today',
    ];
    return ListTile(
      key: key == target ? _highlightedTile : ValueKey(key),
      selected: key == target,
      leading: Icon(switch (status) {
        PathwayTaskStatus.completed => Icons.check_circle_outline_rounded,
        PathwayTaskStatus.skipped => Icons.skip_next_rounded,
        PathwayTaskStatus.pending => Icons.radio_button_unchecked,
      }),
      title: Text(task.title),
      subtitle: Text(info.join(' · ')),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => _openTask(task, key),
    );
  }
}

class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({required this.milestone});

  final Milestone milestone;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (milestone.title.trim().isNotEmpty) milestone.title.trim(),
      if (milestone.goal?.trim() case final goal? when goal.isNotEmpty) goal,
      if (milestone.rewardBadge.trim().isNotEmpty) milestone.rewardBadge.trim(),
    ];
    return ListTile(
      leading: Icon(
        milestone.isAchieved ? Icons.verified_rounded : Icons.flag_outlined,
      ),
      title: Text('Week ${milestone.weekNumber}'),
      subtitle: details.isEmpty ? null : Text(details.join(' · ')),
    );
  }
}
