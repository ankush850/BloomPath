import 'dart:async';

import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/widgets/streak_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'checklist_item.dart';
import 'daily_progress.dart';
import 'daily_tasks.dart';
import 'pathway_strip.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<DashboardScreen> {
  Timer? _midnight;
  ({String user, DateTime date})? _scope;
  final _edits = <TaskKey, TaskEdit>{};
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _reloadDate);
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    final now = DateTime.now();
    _midnight?.cancel();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _reloadDate,
    );
  }

  void _reloadDate() {
    _scheduleMidnight();
    setState(() {});
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _listener.dispose();
    super.dispose();
  }

  void _open({required bool explore}) {
    ref.read(selectedTabIndexProvider.notifier).setIndex(explore ? 1 : 2);
    context.go(explore ? '/explore' : '/pathways');
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final auth = ref.watch(authStateProvider).valueOrNull;
    final state = ref.watch(roadmapProvider);
    // An edit in the task sheet supersedes only the corresponding daily
    // preview. A pause, resume or refresh must not discard unrelated edits.
    ref.listen(roadmapProvider, (before, after) {
      _edits.removeWhere((key, _) => after.pathwayById(key.pathway) == null);
      _edits.updateAll((key, edit) {
        final previous = before?.taskAt(key.pathway, key.phase, key.task);
        final current = after.taskAt(key.pathway, key.phase, key.task);
        if (current == null || previous == null || previous == current) {
          return edit;
        }
        final statusChanged =
            previous.isCompleted != current.isCompleted ||
            previous.isSkipped != current.isSkipped ||
            previous.completedAt != current.completedAt ||
            previous.skippedAt != current.skippedAt;
        return (
          state: statusChanged ? null : edit.state,
          title: current.title == previous.title ? edit.title : null,
          reminder: current.customReminderTime == previous.customReminderTime
              ? edit.reminder
              : null,
        );
      });
    });
    final now = DateTime.now();
    final name = [profile?.displayName, auth?.displayName]
        .whereType<String>()
        .map((n) => n.trim())
        .firstWhere((n) => n.isNotEmpty, orElse: () => 'there')
        .split(RegExp(r'\s+'))
        .first;
    final scope = (
      user: auth?.id ?? profile?.id ?? '',
      date: DateUtils.dateOnly(now),
    );
    // The indexed shell keeps this state mounted across tabs.
    if (scope != _scope) {
      _edits.clear();
      _scope = scope;
    }
    final paths = {
      for (final p in state.activePathways) p: todayFor(p, now, _edits),
    };
    final tasks = paths.values.expand((items) => items).toList();
    final done = tasks.where((t) => t.state == TaskState.done).length;
    final skipped = tasks.where((t) => t.state == TaskState.skipped).length;
    final pending = tasks.where((t) => t.state == TaskState.pending);
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleLarge?.copyWith(
      fontSize: 19,
      fontWeight: FontWeight.w700,
    );
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    const inset = EdgeInsets.symmetric(horizontal: 18);
    Future<void> refresh() => ref.read(roadmapProvider.notifier).refresh();
    void pathways() => _open(explore: false);

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 14, bottom: 30),
              children: [
                Padding(
                  padding: inset,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatMediumDate(now).toUpperCase(),
                              style: theme.textTheme.labelMedium?.copyWith(
                                letterSpacing: 1.3,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: StreakPill(
                                streakDays: profile?.streakDays ?? 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$greeting, $name',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 16),
                      if (state.loadError != null)
                        _Notice(
                          title: 'Could not load pathways',
                          detail: state.loadError!,
                          icon: Icons.cloud_off_outlined,
                          action: TextButton(
                            onPressed: refresh,
                            child: const Text('Try again'),
                          ),
                        ),
                      if (state.isLoading && paths.isEmpty)
                        const LinearProgressIndicator()
                      else if (paths.isEmpty &&
                          state.loadError == null &&
                          state.pausedPathways.isNotEmpty)
                        _Notice(
                          title: 'Your pathways are paused',
                          detail:
                              'Resume a pathway to see its tasks here again.',
                          icon: Icons.pause_circle_outline,
                          action: FilledButton(
                            onPressed: pathways,
                            child: const Text('View paused pathways'),
                          ),
                        )
                      else if (paths.isEmpty && state.loadError == null)
                        _Notice(
                          title: state.pathways.isEmpty
                              ? 'Start your first pathway'
                              : 'No active pathways',
                          detail:
                              'Choose a routine that fits your day. Your daily checklist will appear here.',
                          icon: Icons.spa_outlined,
                          showGarden: true,
                          action: FilledButton.icon(
                            onPressed: () => _open(explore: true),
                            icon: const Icon(Icons.explore_outlined),
                            label: const Text('Explore pathways'),
                          ),
                        )
                      else if (paths.isNotEmpty)
                        DailyProgress(
                          total: tasks.length,
                          done: done,
                          skipped: skipped,
                          minutes: pending.fold<int>(
                            0,
                            (n, t) => n + t.task.durationMinutes,
                          ),
                        ),
                    ],
                  ),
                ),
                if (paths.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 12, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Active pathways', style: heading),
                        ),
                        TextButton(
                          onPressed: pathways,
                          child: const Text('View all'),
                        ),
                      ],
                    ),
                  ),
                  PathwayStrip(paths: paths, onOpen: pathways),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 24, 18, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text("Today's checklist", style: heading),
                        ),
                        if (pending.isNotEmpty)
                          Text(
                            '${pending.length} left',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (pending.isEmpty)
                    Padding(
                      padding: inset,
                      child: tasks.isEmpty
                          ? const _Notice(
                              title: 'A day to rest',
                              detail: 'No tasks are scheduled for today.',
                              icon: Icons.wb_sunny_outlined,
                            )
                          : _Notice(
                              title: 'All done for today',
                              detail: skipped == 0
                                  ? 'Every task complete. Enjoy the rest of your day.'
                                  : '$done complete · $skipped skipped. You can resume a task below.',
                              icon: Icons.spa_rounded,
                            ),
                    ),
                  for (final item in tasks)
                    Padding(
                      key: ValueKey((scope, item.key)),
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                      child: ChecklistItem(
                        item: item,
                        onEdit: (edit) {
                          if (_scope == scope) {
                            setState(() => _edits[item.key] = edit);
                          }
                        },
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    required this.detail,
    required this.icon,
    this.action,
    this.showGarden = false,
  });
  final String title, detail;
  final IconData icon;
  final Widget? action;
  final bool showGarden;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: theme.colorScheme.primaryContainer,
      ),
      child: Stack(
        children: [
          if (showGarden)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 58,
              child: ClipRect(
                child: CustomPaint(
                  painter: GardenPainter(theme.brightness == Brightness.dark),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(22, 26, 22, showGarden ? 74 : 22),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                spacing: 8,
                children: [
                  Icon(
                    icon,
                    color: theme.colorScheme.onPrimaryContainer,
                    size: 32,
                  ),
                  Text(
                    title,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  Text(detail, textAlign: TextAlign.center),
                  ?action,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
