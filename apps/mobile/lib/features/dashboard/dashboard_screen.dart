import 'dart:async';

import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:bloompath/widgets/streak_pill.dart';
import 'package:bloompath/widgets/task_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'dashboard_checklist.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(dashboardDayProvider);
      _scheduleMidnight();
    });
  }

  void _scheduleMidnight() {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(midnight.difference(now), () {
      ref.invalidate(dashboardDayProvider);
      _scheduleMidnight();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final authUser = ref.watch(authStateProvider).valueOrNull;
    final profileName = profile?.displayName.trim() ?? '';
    final name = profileName.isEmpty
        ? (authUser?.displayName?.trim() ?? '')
        : profileName;
    final roadmap = ref.watch(roadmapProvider);
    final today = ref.watch(dashboardDayProvider);
    final checklist = ref.watch(dashboardChecklistProvider);
    final pathways = roadmap.activePathways;
    final tasks = [
      for (final pathway in pathways)
        for (final (position, task) in pathway.allTasks.indexed)
          if (isScheduledToday(task, today))
            (
              pathway: pathway,
              task: task,
              id: (
                pathwayId: pathway.id,
                taskId: task.taskId,
                position: position,
              ),
            ),
    ];
    ChecklistStatus statusOf(ChecklistTaskId id, Task task) =>
        checklist[id] ?? savedStatusForToday(task, today);

    final completed = tasks
        .where(
          (entry) =>
              statusOf(entry.id, entry.task) == ChecklistStatus.completed,
        )
        .length;
    final skipped = tasks
        .where(
          (entry) => statusOf(entry.id, entry.task) == ChecklistStatus.skipped,
        )
        .length;
    final allDone = tasks.isNotEmpty && completed + skipped == tasks.length;
    final theme = Theme.of(context);

    void openTab(int index, String path) {
      ref.read(selectedTabIndexProvider.notifier).setIndex(index);
      context.go(path);
    }

    return SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: ref.read(roadmapProvider.notifier).refresh,
        child: CustomScrollView(
          key: const PageStorageKey('dashboard-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              sliver: SliverList.list(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          name.isEmpty ? 'Welcome!' : 'Hi, $name',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 156),
                        child: StreakPill(streakDays: profile?.streakDays ?? 0),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (roadmap.isLoading && pathways.isEmpty)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    if (roadmap.errorMessage case final message?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _DashboardMessage(
                          icon: Icons.error_outline_rounded,
                          title: message,
                          action: OutlinedButton(
                            onPressed: ref
                                .read(roadmapProvider.notifier)
                                .refresh,
                            child: const Text('Retry'),
                          ),
                        ),
                      ),
                    if (pathways.isEmpty && roadmap.errorMessage == null)
                      _DashboardMessage(
                        icon: Icons.eco_outlined,
                        title: 'Start your first pathway',
                        detail:
                            'Choose a pathway to bring its habits into your daily checklist.',
                        action: FilledButton(
                          onPressed: () => openTab(1, '/explore'),
                          child: const Text('Explore pathways'),
                        ),
                      ),
                    if (pathways.isNotEmpty) ...[
                      _CompletionCard(
                        total: tasks.length,
                        completed: completed,
                        skipped: skipped,
                      ),
                      if (allDone) ...[
                        const SizedBox(height: 12),
                        _DashboardMessage(
                          icon: Icons.check_circle_outline_rounded,
                          title: 'All set for today',
                          detail: skipped == 0
                              ? 'You completed every habit on today’s checklist.'
                              : 'You’ve checked in on every habit for today.',
                        ),
                      ],
                      const SizedBox(height: 20),
                      Text(
                        'Active pathways',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final pathway in pathways)
                              Padding(
                                padding: EdgeInsetsDirectional.only(
                                  end: pathway == pathways.last ? 0 : 10,
                                ),
                                child: _PathwayCard(
                                  pathway: pathway,
                                  onTap: () => openTab(2, '/pathways'),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Today’s checklist',
                        style: theme.textTheme.titleLarge,
                      ),
                      if (tasks.isEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('No habits are scheduled for today.'),
                      ],
                    ],
                  ],
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              sliver: SliverList.builder(
                itemCount: tasks.length,
                itemBuilder: (context, index) {
                  final entry = tasks[index];
                  final status = statusOf(entry.id, entry.task);
                  final controller = ref.read(
                    dashboardChecklistProvider.notifier,
                  );
                  return Padding(
                    key: ValueKey(entry.id),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ChecklistCard(
                      task: entry.task,
                      pathwayTitle: entry.pathway.roadmap.title,
                      status: status,
                      onStatusChanged: (status) =>
                          controller.setStatus(entry.id, status),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletionCard extends StatelessWidget {
  const _CompletionCard({
    required this.total,
    required this.completed,
    required this.skipped,
  });

  final int total;
  final int completed;
  final int skipped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final progress = total == 0 ? 0.0 : (completed + skipped) / total;
    final percent = '${(progress * 100).round()}%';
    final foreground = colors.onPrimaryContainer;
    return Card(
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 96,
              child: Stack(
                alignment: Alignment.center,
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 7,
                    strokeCap: StrokeCap.round,
                    color: colors.primary,
                    backgroundColor: foreground.withValues(alpha: 0.16),
                    semanticsLabel: 'Today’s habits handled',
                  ),
                  Center(
                    child: ExcludeSemantics(
                      child: Text(
                        percent,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Today’s progress',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$completed/$total done',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: foreground,
                    ),
                  ),
                  if (skipped > 0)
                    Text(
                      '$skipped skipped',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: foreground,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PathwayCard extends StatelessWidget {
  const _PathwayCard({required this.pathway, required this.onTap});

  final PersistedPathway pathway;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = pathway.roadmap.category.trim();
    final source = pathway.isAiGenerated ? 'Custom plan' : 'Curated template';
    final metadata = category.isEmpty
        ? source
        : '${category[0].toUpperCase()}${category.substring(1)} · $source';
    final total = pathway.taskCount;
    final completed = pathway.completedTaskCount;
    return SizedBox(
      width: 220,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        pathway.roadmap.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right_rounded, size: 20),
                  ],
                ),
                Text(
                  metadata,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: total == 0 ? 0 : completed / total,
                  borderRadius: BorderRadius.circular(4),
                  minHeight: 5,
                  semanticsLabel: 'Pathway progress',
                ),
                const SizedBox(height: 4),
                Text(
                  '$completed of $total tasks',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _TaskAction { skip, modify, reminder }

class _ChecklistCard extends StatelessWidget {
  const _ChecklistCard({
    required this.task,
    required this.pathwayTitle,
    required this.status,
    required this.onStatusChanged,
  });

  final Task task;
  final String pathwayTitle;
  final ChecklistStatus status;
  final ValueChanged<ChecklistStatus> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final completed = status == ChecklistStatus.completed;
    final skipped = status == ChecklistStatus.skipped;
    return TaskCard(
      title: task.title,
      pathwayLabel: pathwayTitle,
      durationMinutes: task.durationMinutes,
      reminderTime:
          task.customReminderTime ?? task.recommendedTime ?? 'No reminder',
      isCompleted: completed,
      isSkipped: skipped,
      onToggle: () => onStatusChanged(
        status == ChecklistStatus.pending
            ? ChecklistStatus.completed
            : ChecklistStatus.pending,
      ),
      trailing: PopupMenuButton<_TaskAction>(
        tooltip: 'Actions for ${task.title}',
        onSelected: (action) {
          switch (action) {
            case _TaskAction.skip:
              onStatusChanged(
                skipped ? ChecklistStatus.pending : ChecklistStatus.skipped,
              );
            case _TaskAction.modify:
              _showFeedback(
                context,
                'Modify task',
                'Task adjustments will be available in a future update.',
              );
            case _TaskAction.reminder:
              _showFeedback(
                context,
                'Edit reminder',
                'Reminder editing will be available in a future update.',
              );
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _TaskAction.skip,
            child: Text(skipped ? 'Undo skip' : 'Skip'),
          ),
          const PopupMenuItem(
            value: _TaskAction.modify,
            child: Text('Modify task'),
          ),
          const PopupMenuItem(
            value: _TaskAction.reminder,
            child: Text('Edit reminder'),
          ),
        ],
      ),
    );
  }

  void _showFeedback(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _DashboardMessage extends StatelessWidget {
  const _DashboardMessage({
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  if (detail case final description?) ...[
                    const SizedBox(height: 4),
                    Text(description),
                  ],
                  if (action case final button?) ...[
                    const SizedBox(height: 12),
                    button,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
