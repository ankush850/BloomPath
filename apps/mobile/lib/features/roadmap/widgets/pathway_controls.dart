import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bloompath/core/constants/app_colors.dart';
import 'package:bloompath/core/constants/app_spacing.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';

/// Show a single, current result even when the originating card moves tabs.
Future<void> runPathwayAction(
  BuildContext context,
  Future<void> Function() action, {
  required String success,
  required String failure,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  var message = success;
  try {
    await action();
  } catch (_) {
    message = failure;
  }
  if (!messenger.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}

extension PathwayPresentation on PersistedPathway {
  String get taskSummary =>
      '$completedTaskCount of $taskCount ${taskCount == 1 ? 'task' : 'tasks'}';

  String get statusLabel => switch (status) {
    PathwayStatus.active => 'Active',
    PathwayStatus.paused => 'Paused',
    PathwayStatus.completed => 'Completed',
    PathwayStatus.archived => 'Archived',
  };

  double get progress => taskCount == 0 ? 0 : completedTaskCount / taskCount;
}

/// Shared by the pathway card and the detail header.
class PathwayPauseButton extends ConsumerWidget {
  const PathwayPauseButton({
    super.key,
    required this.pathway,
    this.onDark = false,
  });

  final PersistedPathway pathway;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!pathway.status.isEditable) return const SizedBox.shrink();
    final busy = ref.watch(roadmapProvider.select((state) => state.isMutating));
    final paused = pathway.status == PathwayStatus.paused;
    final id = pathway.id;
    return TextButton.icon(
      key: Key(paused ? 'resume_pathway_$id' : 'pause_pathway_$id'),
      style: TextButton.styleFrom(
        foregroundColor: onDark ? AppColors.cream : null,
        backgroundColor: onDark
            ? AppColors.cream.withValues(alpha: 0.12)
            : null,
        padding: EdgeInsets.symmetric(
          horizontal: onDark ? AppSpacing.md : AppSpacing.sm,
        ),
      ),
      icon: onDark || MediaQuery.textScalerOf(context).scale(14) <= 16
          ? Icon(
              paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              size: 20,
            )
          : null,
      label: Text(paused ? 'Resume' : 'Pause'),
      onPressed: busy
          ? null
          : () {
              final notifier = ref.read(roadmapProvider.notifier);
              runPathwayAction(
                context,
                () => paused
                    ? notifier.resumePathway(id)
                    : notifier.pausePathway(id),
                success: paused
                    ? 'Pathway resumed.'
                    : 'Pathway paused. Your progress is saved.',
                failure: paused
                    ? 'Could not resume pathway.'
                    : 'Could not pause pathway.',
              );
            },
    );
  }
}
