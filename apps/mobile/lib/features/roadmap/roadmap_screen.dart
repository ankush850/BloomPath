import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/core/utils/progress.dart';
import 'package:bloompath/features/roadmap/roadmap_detail_screen.dart';
import 'package:bloompath/features/roadmap/widgets/pathway_controls.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

enum _Section {
  active('Active'),
  paused('Paused'),
  history('Completed / Archived');

  const _Section(this.label);
  final String label;
}

/// The shell supplies the app bar and navigation. Keep the selection local to
/// this tab so that returning from a plan restores the same list.
class RoadmapScreen extends ConsumerStatefulWidget {
  const RoadmapScreen({super.key});

  @override
  ConsumerState<RoadmapScreen> createState() => _RoadmapScreenState();
}

class _RoadmapScreenState extends ConsumerState<RoadmapScreen> {
  late _Section _section = _dashboardSection();

  _Section _dashboardSection() {
    final state = ref.read(roadmapProvider);
    return state.activePathways.isEmpty && state.pausedPathways.isNotEmpty
        ? _Section.paused
        : _Section.active;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roadmapProvider);
    // Dashboard links must also select the right list on a retained tab.
    ref.listen(selectedTabIndexProvider, (previous, next) {
      if (previous == 0 && next == 2) {
        setState(() => _section = _dashboardSection());
      }
    });
    // The shell keeps this tab alive while a new plan starts in Explore.
    ref.listen(roadmapProvider, (previous, next) {
      if (_section == _Section.active ||
          previous == null ||
          previous.isLoading) {
        return;
      }
      final first = next.pathways.firstOrNull;
      if (first != null &&
          first.status == PathwayStatus.active &&
          previous.pathwayById(first.id) == null) {
        setState(() => _section = _Section.active);
      }
    });
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final error = state.loadError;
    if (state.pathways.isEmpty) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (error != null) {
        return Center(
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              children: [
                Icon(Icons.cloud_off_outlined, size: 48, color: colors.error),
                const SizedBox(height: AppSpacing.md),
                Text(error, textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.md),
                FilledButton.tonal(
                  onPressed: ref.read(roadmapProvider.notifier).refresh,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
    }

    final groups = {
      _Section.active: state.activePathways,
      _Section.paused: state.pausedPathways,
      _Section.history: [...state.completedPathways, ...state.archivedPathways],
    };
    final items = groups[_section]!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          children: [
            Container(
              margin: AppSpacing.screenPadding,
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final section in _Section.values)
                      Expanded(
                        flex: section == _Section.history ? 2 : 1,
                        child: _StatusTab(
                          section: section,
                          count: groups[section]!.length,
                          selected: _section == section,
                          onTap: () => setState(() => _section = section),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: ref.read(roadmapProvider.notifier).refresh,
                child: CustomScrollView(
                  key: PageStorageKey(_section),
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (error != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(error)),
                              TextButton(
                                onPressed: ref
                                    .read(roadmapProvider.notifier)
                                    .refresh,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (items.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptySection(section: _section),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        sliver: SliverList.builder(
                          itemCount: items.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: _PathwayCard(
                              pathway: items[index],
                              busy: state.isMutating,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusTab extends StatelessWidget {
  const _StatusTab({
    required this.section,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final _Section section;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('tab_${section.name}'),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.all(AppSpacing.xs),
            alignment: Alignment.center,
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.xs,
              children: [
                SizedBox(
                  // Stack all counters together at larger text sizes.
                  width: MediaQuery.textScalerOf(context).scale(12) > 14
                      ? double.infinity
                      : null,
                  child: Text(
                    section.label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: ShapeDecoration(
                    color: foreground.withValues(alpha: 0.12),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    '$count',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptySection extends ConsumerWidget {
  const _EmptySection({required this.section});

  final _Section section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, title, body) = switch (section) {
      _Section.active => (
        Icons.spa_outlined,
        'No active pathways',
        'Start a routine in Explore or resume a paused pathway.',
      ),
      _Section.paused => (
        Icons.pause_circle_outline,
        'No paused pathways',
        'When you need a break, pause an active pathway without losing your progress.',
      ),
      _Section.history => (
        Icons.inventory_2_outlined,
        'No completed or archived pathways',
        'You can revisit past plans and their milestones here.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: colors.primaryContainer,
            child: Icon(icon, size: 36, color: colors.onPrimaryContainer),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (section == _Section.active) ...[
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              key: const Key('empty_pathways_explore_button'),
              onPressed: () {
                ref.read(selectedTabIndexProvider.notifier).setIndex(1);
                GoRouter.maybeOf(context)?.go('/explore');
              },
              icon: const Icon(Icons.explore_outlined),
              label: const Text('Browse Explore'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PathwayCard extends ConsumerWidget {
  const _PathwayCard({required this.pathway, required this.busy});

  final PersistedPathway pathway;
  final bool busy;

  void _open(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/pathways/${Uri.encodeComponent(pathway.id)}');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RoadmapDetailScreen(pathwayId: pathway.id),
        ),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final colors = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: Theme.of(context).cardTheme.color,
        scrollable: true,
        icon: Icon(Icons.delete_outline_rounded, color: colors.error),
        title: const Text('Delete pathway?'),
        content: Text(
          '“${pathway.roadmap.title}” and all its tasks and progress will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_delete'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await runPathwayAction(
      context,
      () => ref.read(roadmapProvider.notifier).deletePathway(pathway.id),
      success: 'Pathway deleted.',
      failure: 'Could not delete pathway.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final roadmap = pathway.roadmap;
    final weeks = roadmap.estimatedDurationWeeks;
    final category =
        exploreCategoryLabels[roadmap.categoryType] ?? roadmap.category;
    final progress = pathway.progress;
    final percent = progressPercent(progress);
    final icon = switch (roadmap.categoryType) {
      RoadmapCategory.fitness => Icons.directions_run_rounded,
      RoadmapCategory.hydration => Icons.water_drop_outlined,
      RoadmapCategory.sleep => Icons.dark_mode_outlined,
      RoadmapCategory.study => Icons.menu_book_rounded,
      RoadmapCategory.nutrition => Icons.restaurant_rounded,
      RoadmapCategory.mental => Icons.self_improvement_rounded,
      RoadmapCategory.eyecare => Icons.visibility_outlined,
      _ => Icons.spa_outlined,
    };
    return Card(
      key: Key('persisted_pathway_${pathway.id}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: AppSpacing.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      icon,
                      color: colors.onPrimaryContainer,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm + 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category,
                          style: text.labelLarge?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        Text(
                          '${pathway.isAiGenerated ? 'Personalized AI' : 'Curated'} · $weeks ${weeks == 1 ? 'week' : 'weeks'}',
                          style: text.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!pathway.status.isEditable)
                    Text(
                      pathway.statusLabel,
                      style: text.labelMedium?.copyWith(color: colors.primary),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm + 4),
              Text(
                roadmap.title,
                style: text.headlineSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (roadmap.description.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  roadmap.description.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      pathway.taskSummary,
                      style: text.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    percent,
                    style: text.labelLarge?.copyWith(color: colors.primary),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              LinearProgressIndicator(
                value: progress,
                semanticsLabel: 'Pathway progress',
                semanticsValue: percent,
                minHeight: 6,
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                backgroundColor: colors.surfaceContainerHigh,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    key: Key('view_plan_${pathway.id}'),
                    onPressed: () => _open(context),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('View Plan'),
                  ),
                  if (pathway.status.isEditable)
                    PathwayPauseButton(pathway: pathway),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (pathway.status != PathwayStatus.archived)
                        IconButton(
                          key: Key('archive_pathway_${pathway.id}'),
                          tooltip: 'Archive',
                          color: colors.onSurfaceVariant,
                          icon: const Icon(Icons.archive_outlined),
                          onPressed: busy
                              ? null
                              : () => runPathwayAction(
                                  context,
                                  () => ref
                                      .read(roadmapProvider.notifier)
                                      .archivePathway(pathway.id),
                                  success: 'Pathway archived.',
                                  failure: 'Could not archive pathway.',
                                ),
                        ),
                      IconButton(
                        key: Key('delete_pathway_${pathway.id}'),
                        tooltip: 'Delete',
                        color: colors.error,
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: busy
                            ? null
                            : () => _confirmDelete(context, ref),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
