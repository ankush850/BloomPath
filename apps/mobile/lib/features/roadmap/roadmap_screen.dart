import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'pathway_task_edits.dart';
import 'roadmap_detail_screen.dart';
import 'widgets/pathway_pause_button.dart';

class RoadmapScreen extends ConsumerWidget {
  const RoadmapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(roadmapProvider);
    final refresh = ref.read(roadmapProvider.notifier).refresh;
    return DefaultTabController(
      length: 3,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Active'),
                Tab(text: 'Paused'),
                Tab(
                  child: Text(
                    'Completed & Archived',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                  ),
                ),
              ],
            ),
            if (state.errorMessage case final message?)
              Padding(
                padding: AppSpacing.screenPadding,
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(message),
                    TextButton(onPressed: refresh, child: const Text('Retry')),
                  ],
                ),
              ),
            Expanded(
              child: state.isLoading && state.pathways.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      children: [
                        _PathwayList(
                          key: const PageStorageKey('active-pathways'),
                          pathways: state.activePathways,
                          emptyTitle: state.pathways.isEmpty
                              ? 'No pathways started yet'
                              : 'No active pathways',
                          emptyDetail:
                              'Find a routine in Explore or resume a paused pathway.',
                          showExplore: true,
                        ),
                        _PathwayList(
                          key: const PageStorageKey('paused-pathways'),
                          pathways: state.pausedPathways,
                          emptyTitle: 'No paused pathways',
                          emptyDetail:
                              'Pathways you pause will appear here until you’re ready to resume.',
                        ),
                        _PathwayList(
                          key: const PageStorageKey('finished-pathways'),
                          pathways: [
                            ...state.completedPathways,
                            ...state.archivedPathways,
                          ],
                          emptyTitle: 'No completed or archived pathways',
                          emptyDetail:
                              'Finished and archived plans will appear here.',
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

class _PathwayList extends ConsumerWidget {
  const _PathwayList({
    super.key,
    required this.pathways,
    required this.emptyTitle,
    required this.emptyDetail,
    this.showExplore = false,
  });

  final List<PersistedPathway> pathways;
  final String emptyTitle;
  final String emptyDetail;
  final bool showExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: ref.read(roadmapProvider.notifier).refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        itemCount: pathways.isEmpty ? 1 : pathways.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          if (pathways.isNotEmpty) {
            final pathway = pathways[index];
            return _PathwayCard(
              key: Key('persisted_pathway_${pathway.id}'),
              pathway: pathway,
            );
          }
          return Card(
            child: Padding(
              padding: AppSpacing.cardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.route_outlined, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(emptyTitle, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(emptyDetail),
                  if (showExplore) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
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
            ),
          );
        },
      ),
    );
  }
}

class _PathwayCard extends ConsumerWidget {
  const _PathwayCard({super.key, required this.pathway});

  final PersistedPathway pathway;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final roadmap = pathway.roadmap;
    final busy = ref.watch(roadmapProvider.select((state) => state.isMutating));
    final archived = pathway.status == PathwayStatus.archived;
    final completed = pathway.status == PathwayStatus.completed;
    final status = archived
        ? 'Archived'
        : completed
        ? 'Completed'
        : null;
    final origin = pathway.isAiGenerated
        ? 'Personalized AI'
        : 'Curated Template';
    final total = pathway.taskCount;
    final done = ref.watch(
      pathwayTaskEditsProvider.select(
        (edits) => pathwayCompletedTasks(pathway, edits),
      ),
    );

    void viewPlan() {
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.goNamed(
          'pathway-detail',
          pathParameters: {'pathwayId': pathway.id},
        );
      } else {
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => RoadmapDetailScreen(pathwayId: pathway.id),
          ),
        );
      }
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: viewPlan,
            child: Padding(
              padding: AppSpacing.cardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status == null ? origin : '$origin · $status',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          roadmap.title,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  if (roadmap.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      roadmap.description.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: total == 0 ? 0 : done / total,
                    borderRadius: BorderRadius.circular(4),
                    semanticsLabel: 'Pathway progress',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$done of $total tasks complete · ${roadmap.estimatedDurationWeeks} wk',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                FilledButton.tonal(
                  onPressed: viewPlan,
                  child: const Text('View Plan'),
                ),
                PathwayPauseButton(pathway: pathway),
                if (!archived)
                  TextButton(
                    key: Key('archive_pathway_${pathway.id}'),
                    onPressed: busy
                        ? null
                        : () => _change(context, ref, delete: false),
                    child: const Text('Archive'),
                  ),
                TextButton(
                  key: Key('delete_pathway_${pathway.id}'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: busy
                      ? null
                      : () => _change(context, ref, delete: true),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _change(
    BuildContext context,
    WidgetRef ref, {
    required bool delete,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(roadmapProvider.notifier);
    if (delete) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete pathway?'),
          content: Text(
            '“${pathway.roadmap.title}” and its task history will be permanently removed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete pathway'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }

    try {
      if (delete) {
        await notifier.deletePathway(pathway.id);
      } else {
        await notifier.archivePathway(pathway.id);
      }
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(delete ? 'Pathway deleted' : 'Pathway archived'),
          ),
        );
      }
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              delete
                  ? 'Could not delete pathway.'
                  : 'Could not archive pathway.',
            ),
          ),
        );
      }
    }
  }
}
