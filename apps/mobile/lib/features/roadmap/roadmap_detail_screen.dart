import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/core/utils/progress.dart';
import 'package:bloompath/features/explore/roadmap_preview_screen.dart';
import 'package:bloompath/features/roadmap/widgets/pathway_controls.dart';
import 'package:bloompath/features/roadmap/widgets/phase_timeline.dart';
import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

/// Resolves the saved plan by ID so that deep links work without a route extra.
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
    final pathway = state.pathwayById(pathwayId);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Pathway details')),
      body: SafeArea(
        child: Align(
          alignment: pathway == null ? Alignment.center : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: pathway == null
                ? state.isLoading
                      ? const CircularProgressIndicator()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(state.loadError ?? 'Pathway unavailable.'),
                            TextButton(
                              onPressed: ref
                                  .read(roadmapProvider.notifier)
                                  .refresh,
                              child: const Text('Retry'),
                            ),
                          ],
                        )
                : SingleChildScrollView(
                    key: ValueKey((pathwayId, highlightTaskId)),
                    padding: AppSpacing.screenPadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Overview(pathway: pathway),
                        const SizedBox(height: AppSpacing.md),
                        _SafetyNotes(
                          notes: pathway.roadmap.safetyDisclaimer.trim(),
                        ),
                        if (pathway.roadmap.milestones.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.lg),
                          Text('Weekly milestones', style: text.titleLarge),
                          const SizedBox(height: AppSpacing.sm),
                          _Milestones(items: pathway.roadmap.milestones),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        Text('Phase timeline', style: text.titleLarge),
                        const SizedBox(height: AppSpacing.sm),
                        PhaseTimeline(
                          pathway: pathway,
                          highlightTaskId: highlightTaskId,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.pathway});

  final PersistedPathway pathway;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final dark = theme.brightness == Brightness.dark;
    final progress = pathway.progress;
    final percent = progressPercent(progress);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [
                  AppColors.darkPrimaryContainer,
                  AppColors.darkSecondaryContainer,
                ]
              : const [AppColors.emeraldHover, AppColors.emerald],
        ),
      ),
      padding: AppSpacing.cardPadding,
      child: Column(
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 78,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      key: const Key('pathway_progress'),
                      value: progress,
                      semanticsLabel: 'Pathway progress',
                      semanticsValue: percent,
                      strokeWidth: 7,
                      strokeCap: StrokeCap.round,
                      backgroundColor: AppColors.cream.withValues(alpha: 0.18),
                      color: AppColors.tealSoft,
                    ),
                    Center(
                      child: ExcludeSemantics(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            percent,
                            style: text.headlineSmall?.copyWith(
                              color: AppColors.cream,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pathway.roadmap.title,
                      style: text.headlineSmall?.copyWith(
                        color: AppColors.cream,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${pathway.taskSummary} complete',
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.lightPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (pathway.roadmap.description.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                pathway.roadmap.description.trim(),
                style: text.bodyMedium?.copyWith(color: AppColors.cream),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Divider(color: AppColors.cream.withValues(alpha: 0.18)),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(
                Icons.spa_outlined,
                color: AppColors.tealSoft,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  pathway.statusLabel,
                  style: text.titleSmall?.copyWith(color: AppColors.cream),
                ),
              ),
              if (pathway.status.isEditable)
                PathwayPauseButton(pathway: pathway, onDark: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _SafetyNotes extends StatelessWidget {
  const _SafetyNotes({required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? AppColors.warningDark : const Color(0xFF92400E);
    return Card(
      color: dark
          ? AppColors.warningContainerDark
          : AppColors.warningContainerLight,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        side: BorderSide(color: accent.withValues(alpha: 0.3)),
      ),
      child: ExpansionTile(
        shape: const Border(),
        leading: Icon(Icons.health_and_safety_outlined, color: accent),
        title: Text(
          'Safety Notes & Limitations',
          style: theme.textTheme.titleSmall,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            notes.isEmpty
                ? RoadmapPreviewScreen.defaultNonMedicalNotice
                : notes,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _Milestones extends StatelessWidget {
  const _Milestones({required this.items});

  final List<Milestone> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Column(
        children: [
          for (final (index, milestone) in items.indexed) ...[
            if (index > 0)
              const Divider(indent: AppSpacing.md, endIndent: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 12,
              ),
              child: Row(
                children: [
                  Icon(
                    milestone.isAchieved
                        ? Icons.check_circle_rounded
                        : Icons.flag_outlined,
                    semanticLabel: milestone.isAchieved
                        ? 'Achieved'
                        : 'Upcoming',
                    size: 20,
                    color: colors.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      'Week ${milestone.weekNumber}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (milestone.title.trim().isNotEmpty)
                          Text(
                            milestone.title.trim(),
                            style: theme.textTheme.titleSmall,
                          ),
                        if (milestone.goal?.trim().isNotEmpty ?? false)
                          Text(
                            milestone.goal!.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        if (milestone.rewardBadge.trim().isNotEmpty)
                          Text(
                            'Badge · ${milestone.rewardBadge.trim()}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
