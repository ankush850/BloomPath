import 'package:bloompath/models/task.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';

// Match the editor's location even for two tasks with the same template ID.
typedef TaskKey = ({String pathway, int phase, int task});

enum TaskState { pending, done, skipped }

typedef TaskEdit = ({TaskState? state, String? title, String? reminder});

class DailyTask {
  const DailyTask(this.key, this.task, this.path, this.state, this.edit);
  final TaskKey key;
  final Task task;
  final PersistedPathway path;
  final TaskState state;
  final TaskEdit? edit;

  String get title => edit?.title ?? task.title;
  String get reminder =>
      edit?.reminder ??
      task.customReminderTime ??
      task.recommendedTime ??
      'Anytime';
}

const _days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

List<DailyTask> todayFor(
  PersistedPathway path,
  DateTime date,
  Map<TaskKey, TaskEdit> edits,
) {
  final tasks = <DailyTask>[];
  final weekday = _days[date.weekday - 1];
  final start = path.createdAt.toLocal();
  // Count calendar days rather than elapsed hours across daylight saving changes.
  final days = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  final week = days ~/ 7 + 1;
  int nextWeek = 1;
  for (final (i, phase) in path.roadmap.phases.indexed) {
    final bounds = phase.weeks?.split('-');
    final first = int.tryParse(bounds?.first.trim() ?? '') ?? nextWeek;
    final last =
        int.tryParse(bounds?.last.trim() ?? '') ??
        (phase.durationWeeks == null ? null : first + phase.durationWeeks! - 1);
    if (last != null) {
      nextWeek = last + 1;
      if (week < first || week > last) continue;
    }
    for (final (j, task) in phase.tasks.indexed) {
      if (task.dayOfWeek.isNotEmpty &&
          !task.dayOfWeek.any(
            (s) => s.trim().toLowerCase().startsWith(weekday),
          )) {
        continue;
      }
      final key = (pathway: path.id, phase: i, task: j);
      final edit = edits[key];
      final done =
          task.isCompleted &&
          (task.completedAt == null ||
              DateUtils.isSameDay(task.completedAt!.toLocal(), date));
      final skipped =
          task.isSkipped &&
          DateUtils.isSameDay(task.skippedAt?.toLocal(), date);
      final saved = done
          ? TaskState.done
          : skipped
          ? TaskState.skipped
          : TaskState.pending;
      tasks.add(DailyTask(key, task, path, edit?.state ?? saved, edit));
    }
  }
  return tasks;
}
