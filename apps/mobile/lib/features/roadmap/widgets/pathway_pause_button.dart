import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PathwayPauseButton extends ConsumerWidget {
  const PathwayPauseButton({super.key, required this.pathway});

  final PersistedPathway pathway;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paused = pathway.status == PathwayStatus.paused;
    if (!paused && pathway.status != PathwayStatus.active) {
      return const SizedBox.shrink();
    }

    final busy = ref.watch(roadmapProvider.select((state) => state.isMutating));
    return OutlinedButton.icon(
      key: Key('pause_resume_pathway_${pathway.id}'),
      onPressed: busy
          ? null
          : () async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref
                    .read(roadmapProvider.notifier)
                    .setPathwayPaused(pathway.id, paused: !paused);
                if (messenger.mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        paused ? 'Pathway resumed' : 'Pathway paused',
                      ),
                    ),
                  );
                }
              } catch (_) {
                if (messenger.mounted) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        paused
                            ? 'Could not resume pathway.'
                            : 'Could not pause pathway.',
                      ),
                    ),
                  );
                }
              }
            },
      icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
      label: Text(paused ? 'Resume' : 'Pause'),
    );
  }
}
