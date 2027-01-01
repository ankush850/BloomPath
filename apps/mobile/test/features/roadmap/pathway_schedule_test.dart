import 'package:bloompath/features/roadmap/pathway_schedule.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _daily = Task(taskId: 'daily', title: 'Daily movement');
const _monday = Task(
  taskId: 'mon',
  title: 'Monday walk',
  dayOfWeek: ['Monday'],
);

PersistedPathway _pathway(Roadmap roadmap) {
  final start = DateTime(2026, 12, 28, 19);
  return PersistedPathway(
    id: 'plan',
    uid: 'test-user',
    roadmap: roadmap,
    source: 'template',
    status: PathwayStatus.active,
    createdAt: start,
    updatedAt: start,
  );
}

void main() {
  test(
    'explicit week ranges respect the start date and exclude other phases',
    () {
      final pathway = _pathway(
        const Roadmap(
          id: 'plan',
          title: 'Test plan',
          phases: [
            Phase(phaseNumber: 1, title: 'Foundation', weeks: '1–2'),
            Phase(phaseNumber: 2, title: 'Progression', weeks: '3-4'),
          ],
        ),
      );
      expect(
        PathwaySchedule(pathway, DateTime(2026, 12, 27)).phaseIndex,
        isNull,
      );
      final schedule = PathwaySchedule(pathway, DateTime(2027, 1, 11));
      expect(schedule.week, 3);
      expect(schedule.phaseIndex, 1);
      expect(schedule.isDue(0, _daily), isFalse);
      expect(schedule.isDue(1, _monday), isTrue);
      expect(
        PathwaySchedule(pathway, DateTime(2027, 1, 25)).phaseIndex,
        isNull,
      );
    },
  );

  test('rest, workout and optional days follow the weekly schedule', () {
    final pathway = _pathway(
      const Roadmap(
        id: 'plan',
        title: 'Test plan',
        phases: [Phase(phaseNumber: 1, title: 'Foundation')],
        weeklySchedule: {
          'workoutDays': ['Mon', 'Wed'],
          'restDays': ['Tuesday', 'Sunday'],
          'optionalActivityDay': {'day': 'Sat', 'activity': 'A gentle walk.'},
        },
      ),
    );
    final rest = PathwaySchedule(pathway, DateTime(2026, 12, 29));
    expect(rest.isRestDay, isTrue);
    expect(rest.isDue(0, _daily), isFalse);
    final workout = PathwaySchedule(pathway, DateTime(2026, 12, 30));
    expect(workout.isDue(0, _daily), isTrue);
    expect(workout.isDue(0, _monday), isFalse);
    final optional = PathwaySchedule(pathway, DateTime(2027, 1, 2));
    expect(optional.optionalActivity, 'A gentle walk.');
    expect(optional.isDue(0, _daily), isFalse);
  });

  test('duration and legacy phases both use elapsed calendar weeks', () {
    final pathway = _pathway(
      const Roadmap(
        id: 'plan',
        title: 'Test plan',
        estimatedDurationWeeks: 4,
        phases: [
          Phase(phaseNumber: 1, title: 'Foundation', durationWeeks: 2),
          Phase(phaseNumber: 2, title: 'Legacy progression'),
        ],
      ),
    );
    expect(PathwaySchedule(pathway, DateTime(2027, 1, 10, 23)).phaseIndex, 0);
    final progression = PathwaySchedule(pathway, DateTime(2027, 1, 11));
    expect(progression.phaseIndex, 1);
    expect(progression.isDue(1, _daily), isTrue);
    expect(PathwaySchedule(pathway, DateTime(2027, 1, 18)).phaseIndex, 1);
    expect(PathwaySchedule(pathway, DateTime(2027, 1, 25)).phaseIndex, isNull);
  });
}
