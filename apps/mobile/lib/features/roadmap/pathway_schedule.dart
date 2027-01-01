import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/services/firestore_service.dart';

const _weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
final _weekRange = RegExp(r'^(\d+)\s*(?:[-–]\s*(\d+))?$');

class PathwaySchedule {
  factory PathwaySchedule(PersistedPathway pathway, DateTime date) {
    final today = date.toLocal();
    final week = _weekNumber(pathway.createdAt.toLocal(), today);
    return PathwaySchedule._(
      week,
      _findPhase(pathway, week),
      _weekdays[today.weekday - 1],
      pathway.roadmap.weeklySchedule,
    );
  }

  PathwaySchedule._(
    this.week,
    this.phaseIndex,
    this._day,
    this._weeklySchedule,
  );

  final int week;
  final int? phaseIndex;
  final String _day;
  final Map<String, dynamic>? _weeklySchedule;

  bool get isRestDay => _containsDay(_weeklySchedule?['restDays']);

  String? get optionalActivity {
    final optional = _weeklySchedule?['optionalActivityDay'];
    if (isRestDay || optional is! Map || _dayKey(optional['day']) != _day) {
      return null;
    }
    final rawActivity = optional['activity'];
    final activity = rawActivity is String ? rawActivity.trim() : '';
    return activity.isEmpty ? null : activity;
  }

  bool isDue(int phase, Task task) {
    if (phase != phaseIndex || isRestDay) return false;
    if (task.dayOfWeek.isNotEmpty) return _containsDay(task.dayOfWeek);
    final workoutDays = _weeklySchedule?['workoutDays'];
    return workoutDays is! List ||
        workoutDays.isEmpty ||
        _containsDay(workoutDays);
  }

  bool _containsDay(Object? days) =>
      days is Iterable && days.any((day) => _dayKey(day) == _day);

  static String? _dayKey(Object? value) {
    if (value is! String) return null;
    final day = value.trim().toLowerCase();
    return day.length < 3 ? null : day.substring(0, 3);
  }

  static int _weekNumber(DateTime start, DateTime today) {
    final startDate = DateTime.utc(start.year, start.month, start.day);
    final todayDate = DateTime.utc(today.year, today.month, today.day);
    final elapsed = todayDate.difference(startDate).inDays;
    return elapsed < 0 ? 0 : elapsed ~/ 7 + 1;
  }

  static int? _findPhase(PersistedPathway pathway, int week) {
    final roadmap = pathway.roadmap;
    var nextWeek = 1;
    for (final (index, phase) in roadmap.phases.indexed) {
      final range = _phaseRange(
        phase,
        nextWeek,
        index == roadmap.phases.length - 1
            ? roadmap.estimatedDurationWeeks
            : nextWeek,
      );
      if (week >= range.start && week <= range.end) return index;
      nextWeek = range.end + 1;
    }
    return null;
  }

  static ({int start, int end}) _phaseRange(
    Phase phase,
    int nextWeek,
    int fallbackEnd,
  ) {
    final match = _weekRange.firstMatch(phase.weeks?.trim() ?? '');
    if (match != null) {
      final start = int.tryParse(match[1]!);
      final end = match[2] == null ? start : int.tryParse(match[2]!);
      if (start != null && end != null && start > 0 && end >= start) {
        return (start: start, end: end);
      }
    }
    final duration = phase.durationWeeks;
    final end = duration != null && duration > 0
        ? nextWeek + duration - 1
        : (fallbackEnd < nextWeek ? nextWeek : fallbackEnd);
    return (start: nextWeek, end: end);
  }
}
