import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final dashboardDayProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

typedef ChecklistTaskId = ({String pathwayId, String taskId, int position});

enum ChecklistStatus { pending, completed, skipped }

final dashboardChecklistProvider =
    NotifierProvider<DashboardChecklist, Map<ChecklistTaskId, ChecklistStatus>>(
      DashboardChecklist.new,
    );

class DashboardChecklist
    extends Notifier<Map<ChecklistTaskId, ChecklistStatus>> {
  @override
  Map<ChecklistTaskId, ChecklistStatus> build() {
    ref.watch(dashboardDayProvider);
    ref.watch(authStateProvider.select((auth) => auth.valueOrNull?.id));
    return const {};
  }

  void setStatus(ChecklistTaskId id, ChecklistStatus status) {
    state = {...state, id: status};
  }
}

bool isScheduledToday(Task task, DateTime today) {
  // Existing tasks without weekday metadata remain visible.
  if (task.dayOfWeek.isEmpty) return true;
  const weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  final weekday = weekdays[today.weekday - DateTime.monday];
  return task.dayOfWeek.any(
    (day) => day.trim().toLowerCase().startsWith(weekday),
  );
}

ChecklistStatus savedStatusForToday(Task task, DateTime today) {
  if (!task.isCompleted) return ChecklistStatus.pending;
  final completed = task.completedAt?.toLocal();
  if (completed != null &&
      (completed.year != today.year ||
          completed.month != today.month ||
          completed.day != today.day)) {
    return ChecklistStatus.pending;
  }
  return ChecklistStatus.completed;
}
