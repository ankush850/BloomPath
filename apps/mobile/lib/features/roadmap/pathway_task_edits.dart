import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef PathwayTaskKey = ({
  String pathwayId,
  int phaseIndex,
  int taskIndex,
  String taskId,
});

enum PathwayTaskStatus { pending, completed, skipped }

typedef PathwayTaskEdit = ({PathwayTaskStatus? status, TimeOfDay? reminder});

final pathwayTaskEditsProvider =
    NotifierProvider<PathwayTaskEdits, Map<PathwayTaskKey, PathwayTaskEdit>>(
      PathwayTaskEdits.new,
    );

/// Session-only task changes. Pause and resume are persisted separately.
class PathwayTaskEdits extends Notifier<Map<PathwayTaskKey, PathwayTaskEdit>> {
  @override
  Map<PathwayTaskKey, PathwayTaskEdit> build() {
    ref.watch(authStateProvider.select((auth) => auth.valueOrNull?.id));
    return const {};
  }

  void setStatus(PathwayTaskKey key, PathwayTaskStatus status) {
    state = {...state, key: (status: status, reminder: state[key]?.reminder)};
  }

  void setReminder(PathwayTaskKey key, TimeOfDay reminder) {
    state = {...state, key: (status: state[key]?.status, reminder: reminder)};
  }
}

PathwayTaskStatus pathwayTaskStatus(Task task, PathwayTaskEdit? edit) =>
    edit?.status ??
    (task.isCompleted
        ? PathwayTaskStatus.completed
        : PathwayTaskStatus.pending);

String? pathwayTaskReminder(
  BuildContext context,
  Task task,
  PathwayTaskEdit? edit,
) =>
    edit?.reminder?.format(context) ??
    task.customReminderTime ??
    task.recommendedTime;

PathwayTaskKey pathwayTaskKey(
  String pathwayId,
  int phaseIndex,
  int taskIndex,
  Task task,
) => (
  pathwayId: pathwayId,
  phaseIndex: phaseIndex,
  taskIndex: taskIndex,
  taskId: task.taskId,
);

int pathwayCompletedTasks(
  PersistedPathway pathway,
  Map<PathwayTaskKey, PathwayTaskEdit> edits,
) {
  var completed = 0;
  for (final (phaseIndex, phase) in pathway.roadmap.phases.indexed) {
    for (final (taskIndex, task) in phase.tasks.indexed) {
      final key = pathwayTaskKey(pathway.id, phaseIndex, taskIndex, task);
      if (pathwayTaskStatus(task, edits[key]) == PathwayTaskStatus.completed) {
        completed++;
      }
    }
  }
  return completed;
}
