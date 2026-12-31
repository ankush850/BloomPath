import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/services/firestore_service.dart';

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
      'watchPathways emits save, pause, resume, archive and delete updates',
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
        final persistedTasks = emissions.last.single.allTasks;

        await service.setPathwayPaused('alice', saved.id, paused: true);
        await pumpEventQueue();
        expect(emissions.last.single.status, PathwayStatus.paused);
        expect(emissions.last.single.allTasks, persistedTasks);

        await service.setPathwayPaused('alice', saved.id, paused: false);
        await pumpEventQueue();
        expect(emissions.last.single.status, PathwayStatus.active);
        expect(emissions.last.single.allTasks, persistedTasks);

        await service.archivePathway('alice', saved.id);
        await pumpEventQueue();

        expect(emissions.last.first.status, PathwayStatus.archived);
        expect(emissions.last.first.taskCount, 3);
        await expectLater(
          service.setPathwayPaused('alice', saved.id, paused: false),
          throwsStateError,
        );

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
