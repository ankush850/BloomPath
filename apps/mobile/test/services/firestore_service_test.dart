import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/services/firestore_service.dart';

class _DelayedInitialRead extends MockFirestoreService {
  final initial = Completer<List<PersistedPathway>>();

  @override
  Future<List<PersistedPathway>> fetchPathways(String uid) => initial.future;
}

Roadmap _sampleRoadmap({
  String id = 'sleep-reset-v1',
  String title = '2-Week Circadian Reset',
  bool duplicateTaskIds = false,
}) {
  return Roadmap(
    id: id,
    title: title,
    category: 'sleep',
    description: 'Build a calmer wind-down routine and consistent wake anchor.',
    targetAudience: 'Adults with irregular sleep schedules',
    estimatedDurationWeeks: 2,
    safetyDisclaimer: 'General wellness sleep guidance only.',
    milestones: const <Milestone>[
      Milestone(
        weekNumber: 1,
        title: 'Consistent Wake Anchor',
        rewardBadge: 'Dawn Anchor',
        goal: 'Wake up within 30 minutes of target 5 days',
      ),
    ],
    phases: <Phase>[
      Phase(
        phaseNumber: 1,
        title: 'Morning Anchor',
        description: 'Reset circadian cues early in the day.',
        durationWeeks: 1,
        tasks: <Task>[
          Task(
            taskId: duplicateTaskIds ? 'dup-id' : 'task-light',
            title: '10-Minute Morning Daylight',
            description: 'Step outside within 30 minutes of waking.',
            durationMinutes: 10,
            frequency: 'daily',
            dayOfWeek: const <String>['Mon', 'Tue', 'Wed'],
          ),
          Task(
            taskId: duplicateTaskIds ? 'dup-id' : '',
            title: 'Evening Screen Dimming',
            durationMinutes: 15,
            safetyNote: 'Avoid bright overhead lights before bed.',
          ),
        ],
      ),
      const Phase(
        phaseNumber: 2,
        title: 'Steady Wind-Down',
        durationWeeks: 1,
        tasks: <Task>[
          Task(
            taskId: 'task-breath',
            title: '5-Minute Box Breathing',
            durationMinutes: 5,
          ),
        ],
      ),
    ],
  );
}

void main() {
  group('MockFirestoreService persistence & reload', () {
    test(
      'shouldUseMockPersistence returns true when Firebase is uninitialized',
      () {
        expect(shouldUseMockPersistence(), isTrue);
      },
    );

    test(
      'saveRoadmap stores pathway metadata, tasks, and survives reload',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();

        var now = DateTime.utc(2026, 3, 1, 9, 0);
        final service = MockFirestoreService(prefs: prefs, clock: () => now);
        addTearDown(service.dispose);

        final saved = await service.saveRoadmap(
          'alice',
          _sampleRoadmap(duplicateTaskIds: true),
          source: 'ai',
        );

        expect(saved.uid, 'alice');
        expect(saved.source, 'ai');
        expect(saved.isAiGenerated, isTrue);
        expect(saved.status, PathwayStatus.active);
        expect(saved.taskCount, 3);
        expect(saved.allTasks.map((t) => t.title), <String>[
          '10-Minute Morning Daylight',
          'Evening Screen Dimming',
          '5-Minute Box Breathing',
        ]);
        expect(saved.roadmap.phases.length, 2);
        expect(saved.roadmap.milestones.length, 1);

        // Simulate browser/app restart using fresh MockFirestoreService on same prefs.
        final reloaded = MockFirestoreService(prefs: prefs);
        addTearDown(reloaded.dispose);

        final fetched = await reloaded.fetchPathways('alice');
        expect(fetched, hasLength(1));
        expect(fetched.first.id, saved.id);
        expect(fetched.first.source, 'ai');
        expect(fetched.first.status, PathwayStatus.active);
        expect(fetched.first.taskCount, 3);
        expect(
          fetched.first.roadmap.phases.first.tasks.last.safetyNote,
          'Avoid bright overhead lights before bed.',
        );
      },
    );

    test(
      'pause and resume preserve duplicate tasks, edits and milestone history across reload',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        var now = DateTime.utc(2026, 12, 12);
        final service = MockFirestoreService(prefs: prefs, clock: () => now);
        final reloaded = MockFirestoreService(prefs: prefs);
        addTearDown(service.dispose);
        addTearDown(reloaded.dispose);
        final original = _sampleRoadmap(duplicateTaskIds: true);
        final saved = await service.saveRoadmap(
          'alice',
          original.copyWith(
            milestones: [
              original.milestones.single.copyWith(
                isAchieved: true,
                achievedAt: now,
              ),
            ],
          ),
          source: 'ai',
        );

        now = now.add(const Duration(days: 1));
        final completed = TaskEdit.status(completed: true, skipped: false);
        final skipped = TaskEdit.status(completed: false, skipped: true);
        // Simulate simultaneous writes to different fields of the same task.
        await Future.wait([
          service.editTask('alice', saved.id, 0, 1, completed),
          service.editTask('alice', saved.id, 1, 0, skipped),
          service.editTask('alice', saved.id, 0, 1, TaskEdit.reminder('19:15')),
        ]);
        final before = (await service.fetchPathways('alice')).single;
        expect(before.completedTaskCount, 1);
        expect(before.allTasks.first, saved.allTasks.first);
        expect(before.allTasks[1].completedAt, now);
        expect(before.allTasks[1].customReminderTime, '19:15');
        expect(before.allTasks.last.isSkipped, isTrue);

        now = now.add(const Duration(days: 1));
        await service.pausePathway('alice', saved.id);
        expect(
          (await reloaded.fetchPathways('alice')).single,
          before.copyWith(status: PathwayStatus.paused, updatedAt: now),
        );
        await expectLater(
          service.resumePathway('bob', saved.id),
          throwsStateError,
        );
        now = now.add(const Duration(days: 1));
        await service.resumePathway('alice', saved.id);
        expect(
          (await reloaded.fetchPathways('alice')).single,
          before.copyWith(updatedAt: now),
        );

        await service.archivePathway('alice', saved.id);
        await expectLater(
          service.resumePathway('alice', saved.id),
          throwsStateError,
        );
        await expectLater(
          service.pausePathway('alice', saved.id),
          throwsStateError,
        );
        await expectLater(
          service.editTask('alice', saved.id, 0, 1, TaskEdit.reminder('20:45')),
          throwsStateError,
        );
        expect(
          (await reloaded.fetchPathways('alice')).single,
          before.copyWith(status: PathwayStatus.archived, updatedAt: now),
        );
      },
    );

    test(
      'repeated phase numbers keep task locations stable after reload',
      () async {
        SharedPreferences.setMockInitialValues({});
        final service = MockFirestoreService();
        addTearDown(service.dispose);
        final original = _sampleRoadmap(duplicateTaskIds: true);
        final plan = original.copyWith(
          phases: [
            original.phases.first,
            original.phases.last.copyWith(phaseNumber: 1),
          ],
        );
        final saved = await service.saveRoadmap('maya', plan);
        await service.editTask(
          'maya',
          saved.id,
          1,
          0,
          TaskEdit.reminder('08:45'),
        );
        final phases = (await service.fetchPathways(
          'maya',
        )).single.roadmap.phases;
        expect(phases.first, plan.phases.first);
        expect(
          phases.last.tasks.single,
          plan.phases.last.tasks.single.copyWith(customReminderTime: '08:45'),
        );
      },
    );

    test('a skip keeps its date through reminder edits until undone', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime.utc(2026, 12, 12);
      final service = MockFirestoreService(clock: () => now);
      addTearDown(service.dispose);
      final saved = await service.saveRoadmap('alice', _sampleRoadmap());
      Future<Task> edit(TaskEdit change) =>
          service.editTask('alice', saved.id, 0, 0, change);

      final skipped = await edit(
        TaskEdit.status(completed: false, skipped: true),
      );
      expect(skipped.skippedAt, now);
      expect(Task.fromJson(skipped.toJson()), skipped);
      now = now.add(const Duration(days: 1));
      await edit(TaskEdit.reminder('19:15'));
      final reloaded = (await service.fetchPathways(
        'alice',
      )).single.allTasks.first;
      expect(reloaded, skipped.copyWith(customReminderTime: '19:15'));

      final undone = await edit(
        TaskEdit.status(completed: false, skipped: false),
      );
      expect(undone.isSkipped, isFalse);
      expect(undone.skippedAt, isNull);
    });

    test('a live save supersedes a delayed initial snapshot', () async {
      SharedPreferences.setMockInitialValues({});
      final service = _DelayedInitialRead();
      addTearDown(service.dispose);
      final snapshots = <List<PersistedPathway>>[];
      final sub = service.watchPathways('alice').listen(snapshots.add);
      addTearDown(sub.cancel);
      final saved = await service.saveRoadmap('alice', _sampleRoadmap());
      await pumpEventQueue();
      service.initial.complete([]);
      await pumpEventQueue();
      expect(snapshots.single.single.id, saved.id);
    });

    test(
      'disposal closes a watch even while its first read is pending',
      () async {
        final service = _DelayedInitialRead();
        final snapshots = <List<PersistedPathway>>[];
        var closed = false;
        final sub = service
            .watchPathways('alice')
            .listen(snapshots.add, onDone: () => closed = true);
        addTearDown(sub.cancel);
        service.dispose();
        await pumpEventQueue();
        expect(closed, isTrue);
        service.initial.complete([]);
        await pumpEventQueue();
        expect(snapshots, isEmpty);
      },
    );

    test(
      'watchPathways emits initial snapshot and live save/pause/resume/archive/delete updates',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final service = MockFirestoreService(prefs: prefs);
        addTearDown(service.dispose);

        final emissions = <List<PersistedPathway>>[];
        final sub = service.watchPathways('alice').listen(emissions.add);
        addTearDown(sub.cancel);

        await pumpEventQueue();
        expect(emissions, hasLength(1));
        expect(emissions.last, isEmpty);

        final saved = await service.saveRoadmap(
          'alice',
          _sampleRoadmap(),
          source: 'template',
        );
        await pumpEventQueue();

        expect(emissions.last, hasLength(1));
        expect(emissions.last.first.source, 'template');
        expect(emissions.last.first.isAiGenerated, isFalse);

        await service.pausePathway('alice', saved.id);
        await pumpEventQueue();
        expect(emissions.last.single.status, PathwayStatus.paused);
        await service.resumePathway('alice', saved.id);
        await pumpEventQueue();
        expect(emissions.last.single.status, PathwayStatus.active);

        await service.archivePathway('alice', saved.id);
        await pumpEventQueue();

        expect(emissions.last.first.status, PathwayStatus.archived);
        expect(emissions.last.first.taskCount, 3);

        await service.deletePathway('alice', saved.id);
        await pumpEventQueue();

        expect(emissions.last, isEmpty);
        expect(await service.fetchPathways('alice'), isEmpty);
      },
    );

    test(
      'isolates persisted pathways per user without cross-user leakage',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final service = MockFirestoreService(prefs: prefs);
        addTearDown(service.dispose);

        final alicePathway = await service.saveRoadmap(
          'alice',
          _sampleRoadmap(id: 'alice-plan', title: 'Alice Sleep Plan'),
          source: 'ai',
        );
        final bobPathway = await service.saveRoadmap(
          'bob',
          _sampleRoadmap(id: 'bob-plan', title: 'Bob Hydration Plan'),
          source: 'template',
        );

        final aliceList = await service.fetchPathways('alice');
        final bobList = await service.fetchPathways('bob');

        expect(aliceList.map((p) => p.roadmap.title), <String>[
          'Alice Sleep Plan',
        ]);
        expect(bobList.map((p) => p.roadmap.title), <String>[
          'Bob Hydration Plan',
        ]);

        await service.deletePathway('alice', alicePathway.id);
        expect(await service.fetchPathways('alice'), isEmpty);
        expect(
          (await service.fetchPathways('bob')).single.id,
          equals(bobPathway.id),
        );
      },
    );

    test(
      'rejects invalid empty uid, title, or missing pathway archive',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final service = MockFirestoreService(prefs: prefs);
        addTearDown(service.dispose);

        await expectLater(
          () => service.saveRoadmap('   ', _sampleRoadmap()),
          throwsArgumentError,
        );
        await expectLater(
          () => service.saveRoadmap(
            'alice',
            const Roadmap(id: 'empty', title: '   '),
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => service.archivePathway('alice', 'non-existent-id'),
          throwsStateError,
        );
      },
    );
  });
}
