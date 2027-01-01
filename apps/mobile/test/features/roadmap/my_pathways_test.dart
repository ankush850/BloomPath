import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bloompath/core/app_router.dart';
import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/core/utils/progress.dart';
import 'package:bloompath/features/dashboard/daily_tasks.dart'
    show todayFor, TaskState;
import 'package:bloompath/features/explore/roadmap_preview_screen.dart';
import 'package:bloompath/features/roadmap/roadmap_detail_screen.dart';
import 'package:bloompath/features/roadmap/widgets/task_detail_sheet.dart';
import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/providers/theme_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:bloompath/widgets/task_card.dart';

const _walk = Task(
  taskId: 'walk',
  title: 'Walk to the garden',
  description: 'Follow the shaded path and pause at the gate.',
  durationMinutes: 12,
  frequency: 'specific_days',
  dayOfWeek: ['Mon', 'Wed'],
  recommendedTime: '07:15',
  equipmentNeeded: ['Water bottle', 'Hat'],
  safetyNote: 'Watch for uneven paving.',
  easierVariation: 'Walk to the first bench.',
  progressionTip: 'Try the longer loop.',
);

const _plan = Roadmap(
  id: 'garden',
  title: 'Morning walks',
  safetyDisclaimer: 'Choose a familiar route.\nCheck the weather first.',
  milestones: [Milestone(weekNumber: 1, title: 'First outing')],
  phases: [
    Phase(phaseNumber: 1, title: 'Starting out', tasks: [_walk]),
    Phase(
      phaseNumber: 2,
      title: 'Building a habit',
      tasks: [
        Task(
          taskId: 'loop',
          title: 'Around the pond',
          frequency: ' ',
          equipmentNeeded: ['   '],
          progressionTip: '  ',
        ),
      ],
    ),
  ],
);

Future<ProviderContainer> _pumpPathways(
  WidgetTester tester, {
  Roadmap? plan = _plan,
  Size size = const Size(390, 844),
  ThemeMode mode = ThemeMode.light,
  double scale = 1,
  MockFirestoreService? service,
  String? initialTask,
  Stream<AuthUser?>? auth,
  bool onboarded = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    OnboardingCompleteNotifier.storageKey: onboarded,
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      curatedTemplatesProvider.overrideWith((ref) async => [_plan]),
      authStateProvider.overrideWith(
        (ref) => auth ?? Stream.value(const AuthUser(id: 'maya')),
      ),
      if (service != null) firestoreServiceProvider.overrideWithValue(service),
    ],
  );
  addTearDown(container.dispose);
  final saved = plan == null
      ? null
      : await container
            .read(firestoreServiceProvider)
            .saveRoadmap('maya', plan);
  // A task link must survive auth resolution on cold start.
  if (initialTask == null) await container.read(authStateProvider.future);
  final router = container.read(appRouterProvider);
  router.go(
    initialTask == null
        ? '/pathways'
        : '/pathways/${saved!.id}?highlightTaskId=$initialTask',
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder _key(String key) => find.byKey(Key(key));

extension on WidgetTester {
  Future<void> tapAndSettle(Finder target) async {
    await ensureVisible(target);
    await pumpAndSettle();
    await tap(target.hitTestable());
    await pumpAndSettle();
  }

  Future<void> back() async {
    await binding.handlePopRoute();
    await pumpAndSettle();
  }

  double? get progress =>
      widget<CircularProgressIndicator>(_key('pathway_progress')).value;
}

// Simulate a previously completed plan from the persistence stream.
class _CompletedService extends MockFirestoreService {
  @override
  Stream<List<PersistedPathway>> watchPathways(String uid) => super
      .watchPathways(uid)
      .map(
        (items) => [
          for (final item in items)
            item.copyWith(status: PathwayStatus.completed),
        ],
      );
}

class _FailingService extends MockFirestoreService {
  bool offline = false;

  @override
  Future<List<PersistedPathway>> fetchPathways(String uid) async {
    if (offline) throw Exception('Offline');
    return super.fetchPathways(uid);
  }

  @override
  Future<Task> editTask(
    String uid,
    String pathwayId,
    int phaseIndex,
    int taskIndex,
    TaskEdit edit,
  ) async {
    throw StateError('Offline');
  }

  @override
  Future<void> pausePathway(String uid, String pathwayId) async {
    throw StateError('Offline');
  }
}

void main() {
  test('only a finished plan or checklist reads 100%', () {
    expect(progressPercent(0), '0%');
    expect(progressPercent(2 / 3), '67%');
    expect(progressPercent(199 / 200), '99%');
    expect(progressPercent(1), '100%');
  });

  testWidgets('a linked task survives sign-in and onboarding once', (
    tester,
  ) async {
    final auth = StreamController<AuthUser?>()..add(null);
    addTearDown(auth.close);
    final container = await _pumpPathways(
      tester,
      auth: auth.stream,
      onboarded: false,
      initialTask: 'loop',
    );
    final router = container.read(appRouterProvider);
    expect(router.state.uri.path, '/auth');
    auth.add(const AuthUser(id: 'maya'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/onboarding');
    await container.read(onboardingCompleteProvider.notifier).complete();
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailSheet), findsOneWidget);
    expect(router.state.uri.queryParameters['highlightTaskId'], 'loop');
    await tester.back();
    auth.add(null);
    await tester.pumpAndSettle();
    auth.add(const AuthUser(id: 'another'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/dashboard');
    expect(find.byType(TaskDetailSheet), findsNothing);
  });

  testWidgets(
    'Dashboard reflects saved task edits, pause and resume for duplicate IDs',
    (tester) async {
      final walk = _walk.copyWith(dayOfWeek: [], frequency: 'daily');
      final container = await _pumpPathways(
        tester,
        size: const Size(360, 800),
        plan: _plan.copyWith(
          phases: [
            _plan.phases.first.copyWith(
              tasks: [
                walk,
                walk.copyWith(title: 'Back home'),
              ],
            ),
          ],
        ),
      );
      final id = container.read(roadmapProvider).activePathways.single.id;
      await tester.tapAndSettle(find.byIcon(Icons.dashboard_outlined));
      await tester.tapAndSettle(_key('task_card_toggle').first);
      expect(find.text('50%'), findsOneWidget);
      expect(
        container.read(roadmapProvider).activeTasks.first.isCompleted,
        isFalse,
      );
      await tester.tapAndSettle(find.text('View all'));
      await tester.tapAndSettle(_key('view_plan_$id'));
      await tester.tapAndSettle(_key('task_0_0'));
      await tester.tapAndSettle(_key('task_skip'));
      await tester.back();
      await tester.tapAndSettle(_key('task_0_1'));
      await tester.tapAndSettle(_key('task_complete'));
      await tester.tapAndSettle(_key('task_reminder'));
      await tester.tapAndSettle(find.byIcon(Icons.keyboard_outlined));
      await tester.enterText(find.byType(TextField).last, '35');
      await tester.tapAndSettle(find.text('OK'));
      await tester.back();
      expect(tester.progress, 0.5);
      await tester.tapAndSettle(_key('pause_pathway_$id'));
      await tester.back();
      await tester.tapAndSettle(find.byIcon(Icons.dashboard_outlined));
      expect(find.text('Your pathways are paused'), findsOneWidget);
      expect(find.byType(TaskCard), findsNothing);
      await tester.tapAndSettle(find.text('View paused pathways'));
      await tester.tapAndSettle(_key('resume_pathway_$id'));
      await container.read(roadmapProvider.notifier).refresh();
      await tester.tapAndSettle(find.byIcon(Icons.dashboard_outlined));
      expect(find.text('1/2 done'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Back home'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      final cards = tester.widgetList<TaskCard>(find.byType(TaskCard)).toList();
      expect(cards, hasLength(2));
      expect(cards.first.isSkipped, isTrue);
      expect(cards.last.isCompleted, isTrue);
      expect(cards.last.reminderTime, '07:35');
      final saved = container.read(roadmapProvider).activePathways.single;
      final tomorrow = DateUtils.addDaysToDate(
        saved.allTasks.first.skippedAt!.toLocal(),
        1,
      );
      expect(
        todayFor(saved, tomorrow, {}).map((t) => t.state),
        everyElement(TaskState.pending),
      );
      await tester.scrollUntilVisible(
        find.text('View all'),
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tapAndSettle(find.text('View all'));
      expect(_key('view_plan_$id'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'refresh failure keeps the cached plan visible with a working retry',
    (tester) async {
      final service = _FailingService();
      addTearDown(service.dispose);
      final container = await _pumpPathways(tester, service: service);
      service.offline = true;
      await container.read(roadmapProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.text(_plan.title), findsOneWidget);
      expect(find.text('Could not refresh pathways.'), findsOneWidget);
      service.offline = false;
      await tester.tapAndSettle(find.text('Retry'));
      expect(find.text('Retry'), findsNothing);
      expect(find.text(_plan.title), findsOneWidget);
    },
  );

  testWidgets(
    'phase timing, milestone reward and full exercise details are visible',
    (tester) async {
      final exercise = _walk.copyWith(
        sets: 2,
        repetitions: 8,
        holdDurationSeconds: 30,
        restBetweenSets: '60 seconds',
        mainVariation: 'Standing',
        recommendedTime: '7:15 pm',
      );
      await _pumpPathways(
        tester,
        plan: _plan.copyWith(
          milestones: [
            _plan.milestones.first.copyWith(rewardBadge: 'First steps'),
          ],
          phases: [
            _plan.phases.first.copyWith(weeks: '1-4', tasks: [exercise]),
          ],
        ),
      );
      await tester.tapAndSettle(find.text(_plan.title));
      expect(find.textContaining('First steps'), findsOneWidget);
      expect(find.text('Weeks 1-4 · 0 / 1'), findsOneWidget);
      await tester.tapAndSettle(_key('task_0_0'));
      expect(
        find.text('2 sets · 8 reps · 30 sec hold · 60 seconds rest'),
        findsOneWidget,
      );
      expect(find.text('Standing'), findsOneWidget);
      await tester.tapAndSettle(_key('task_reminder'));
      expect(
        tester
            .widget<TimePickerDialog>(find.byType(TimePickerDialog))
            .initialTime,
        const TimeOfDay(hour: 19, minute: 15),
      );
    },
  );

  testWidgets('each status has an empty state and Active links to Explore', (
    tester,
  ) async {
    final container = await _pumpPathways(tester, plan: null);
    expect(find.text('No active pathways'), findsOneWidget);
    await tester.tapAndSettle(_key('tab_paused'));
    expect(find.text('No paused pathways'), findsOneWidget);
    await tester.tapAndSettle(_key('tab_history'));
    expect(find.text('No completed or archived pathways'), findsOneWidget);
    await tester.tapAndSettle(_key('tab_active'));
    await tester.tapAndSettle(_key('empty_pathways_explore_button'));
    expect(container.read(appRouterProvider).state.uri.path, '/explore');
  });

  testWidgets('pause, resume and archive move the card between tabs', (
    tester,
  ) async {
    final container = await _pumpPathways(tester);
    final id = container.read(roadmapProvider).activePathways.single.id;
    final card = _key('persisted_pathway_$id');
    Finder count(String tab) =>
        find.descendant(of: _key('tab_$tab'), matching: find.text('1'));
    expect(find.text('Active'), findsWidgets);
    expect(count('active'), findsOneWidget);
    expect(_key('archive_pathway_$id').hitTestable(), findsOneWidget);

    await tester.tapAndSettle(_key('pause_pathway_$id'));
    expect(card, findsNothing);
    expect(container.read(roadmapProvider).activeTasks, isEmpty);
    expect(count('paused'), findsOneWidget);
    await tester.tapAndSettle(_key('tab_paused'));
    expect(card, findsOneWidget);
    await tester.tapAndSettle(_key('resume_pathway_$id'));
    expect(card, findsNothing);
    await tester.tapAndSettle(_key('tab_active'));
    expect(container.read(roadmapProvider).activeTasks, hasLength(2));
    await tester.tapAndSettle(_key('archive_pathway_$id'));
    expect(card, findsNothing);
    expect(count('history'), findsOneWidget);
    await tester.tapAndSettle(_key('tab_history'));
    expect(card, findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);
    await tester.tapAndSettle(find.text(_plan.title));
    expect(find.byType(RoadmapDetailScreen), findsOneWidget);
    expect(_key('resume_pathway_$id'), findsNothing);
    await tester.tapAndSettle(_key('task_0_0'));
    expect(find.text(_walk.description), findsOneWidget);
    expect(_key('task_complete'), findsNothing);
  });

  testWidgets(
    'starting a plan from Explore returns to Active even after browsing history',
    (tester) async {
      final container = await _pumpPathways(tester);
      await tester.tapAndSettle(_key('tab_history'));
      final router = container.read(appRouterProvider);
      router.go('/explore');
      await tester.pumpAndSettle();
      await container
          .read(roadmapProvider.notifier)
          .startPathway(_plan.copyWith(title: 'A newly started pathway'));
      router.go('/pathways');
      await tester.pumpAndSettle();
      expect(find.text('A newly started pathway'), findsOneWidget);
    },
  );

  testWidgets(
    'a failed task edit leaves the open sheet and progress unchanged',
    (tester) async {
      final service = _FailingService();
      addTearDown(service.dispose);
      final container = await _pumpPathways(
        tester,
        service: service,
        initialTask: 'walk',
      );
      await tester.tapAndSettle(_key('task_complete'));
      expect(find.textContaining('Could not save this change'), findsOneWidget);
      expect(find.text('Complete'), findsOneWidget);
      expect(container.read(roadmapProvider).isMutating, isFalse);
      await tester.back();
      expect(tester.progress, 0);
    },
  );

  testWidgets(
    'a repeated task ID opens once and row edits only affect the selected task',
    (tester) async {
      final second = _walk.copyWith(
        title: 'Afternoon walk',
        recommendedTime: 'After warm-up',
      );
      final container = await _pumpPathways(
        tester,
        initialTask: 'walk',
        plan: _plan.copyWith(
          phases: [
            _plan.phases.first.copyWith(tasks: [_walk, second]),
          ],
        ),
      );
      expect(find.byType(TaskDetailSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TaskDetailSheet),
          matching: find.text(_walk.title),
        ),
        findsOneWidget,
      );
      await tester.back();
      await tester.tapAndSettle(_key('task_0_1'));
      await tester.tapAndSettle(_key('task_reminder'));
      await tester.tapAndSettle(find.text('Cancel'));
      await tester.tapAndSettle(_key('task_complete'));
      final tasks = container.read(roadmapProvider).activeTasks;
      expect(tasks.first, _walk);
      expect(tasks.last.isCompleted, isTrue);
      expect(tasks.last.recommendedTime, 'After warm-up');
      expect(tasks.last.customReminderTime, isNull);
    },
  );

  testWidgets('a failed pause shows feedback and keeps the card active', (
    tester,
  ) async {
    final service = _FailingService();
    addTearDown(service.dispose);
    final container = await _pumpPathways(tester, service: service);
    final saved = container.read(roadmapProvider).activePathways.single;
    await tester.tapAndSettle(_key('pause_pathway_${saved.id}'));
    expect(find.text('Could not pause pathway.'), findsOneWidget);
    expect(find.text(_plan.title), findsOneWidget);
    expect(container.read(roadmapProvider).activePathways.single, saved);
  });

  testWidgets('cancel preserves the plan and tasks, confirm deletes both', (
    tester,
  ) async {
    final container = await _pumpPathways(tester);
    final saved = container.read(roadmapProvider).pathways.single;
    final delete = _key('delete_pathway_${saved.id}');
    await tester.tapAndSettle(delete);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tapAndSettle(find.text('Cancel'));
    expect(container.read(roadmapProvider).pathways.single, saved);
    await tester.tapAndSettle(delete);
    await tester.tapAndSettle(_key('confirm_delete'));
    expect(container.read(roadmapProvider).pathways, isEmpty);
    expect(
      await container.read(firestoreServiceProvider).fetchPathways('maya'),
      isEmpty,
    );
  });

  testWidgets(
    'completed history opens without a toggle and handles an empty roadmap',
    (tester) async {
      final service = _CompletedService();
      addTearDown(service.dispose);
      final container = await _pumpPathways(
        tester,
        service: service,
        plan: const Roadmap(id: 'old', title: 'Early walks'),
      );
      final id = container.read(roadmapProvider).completedPathways.single.id;
      expect(find.text('Early walks'), findsNothing);
      await tester.tapAndSettle(_key('tab_history'));
      await tester.tapAndSettle(_key('view_plan_$id'));
      expect(tester.progress, 0);
      expect(_key('pause_pathway_$id'), findsNothing);
      expect(_key('resume_pathway_$id'), findsNothing);
      await tester.tapAndSettle(find.text('Safety Notes & Limitations'));
      expect(
        find.text(RoadmapPreviewScreen.defaultNonMedicalNotice),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'View Plan shows progress, milestones, safety notes and collapsible phases',
    (tester) async {
      final container = await _pumpPathways(tester);
      final id = container.read(roadmapProvider).pathways.single.id;
      await tester.tapAndSettle(_key('view_plan_$id'));
      expect(tester.progress, 0);
      expect(find.text('Weekly milestones'), findsOneWidget);
      expect(find.text('First outing'), findsOneWidget);
      expect(find.text(_plan.safetyDisclaimer), findsNothing);
      await tester.tapAndSettle(find.text('Safety Notes & Limitations'));
      expect(find.text(_plan.safetyDisclaimer), findsOneWidget);
      await tester.tapAndSettle(find.text('Safety Notes & Limitations'));
      expect(find.text(_plan.safetyDisclaimer), findsNothing);
      await tester.tapAndSettle(_key('pause_pathway_$id'));
      expect(container.read(roadmapProvider).pausedPathways.single.id, id);
      await tester.tapAndSettle(_key('resume_pathway_$id'));
      expect(container.read(roadmapProvider).activePathways.single.id, id);
      expect(find.text('Phase timeline'), findsOneWidget);
      expect(_key('task_0_0'), findsOneWidget);
      await tester.tapAndSettle(find.text('Starting out'));
      expect(_key('task_0_0'), findsNothing);
      expect(_key('task_1_0'), findsNothing);
      await tester.tapAndSettle(find.text('Building a habit'));
      expect(_key('task_1_0'), findsOneWidget);
    },
  );

  testWidgets(
    'query opens a distant task once, ignores a missing task and follows a new pathway',
    (tester) async {
      final container = await _pumpPathways(
        tester,
        initialTask: 'loop',
        plan: _plan.copyWith(
          milestones: List.generate(
            14,
            (i) => Milestone(weekNumber: i + 1, title: 'Walk ${i + 1}'),
          ),
        ),
      );
      final router = container.read(appRouterProvider);
      final id = container.read(roadmapProvider).pathways.single.id;
      expect(find.byType(TaskDetailSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TaskDetailSheet),
          matching: find.text('Around the pond'),
        ),
        findsOneWidget,
      );
      await tester.back();
      expect(_key('task_1_0').hitTestable(), findsOneWidget);
      await container.read(roadmapProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.byType(TaskDetailSheet), findsNothing);

      router.go('/pathways/$id?highlightTaskId=absent');
      await tester.pumpAndSettle();
      expect(find.byType(RoadmapDetailScreen), findsOneWidget);
      expect(find.byType(TaskDetailSheet), findsNothing);
      final next = await container
          .read(roadmapProvider.notifier)
          .startPathway(_plan.copyWith(title: 'Evening walks'));
      router.go('/pathways/${next.id}', extra: {'highlightTaskId': 'walk'});
      await tester.pumpAndSettle();
      expect(find.text('Evening walks'), findsOneWidget);
      expect(find.byType(TaskDetailSheet), findsOneWidget);
    },
  );

  testWidgets(
    'Complete and Skip are reversible and stay in sync with the timeline',
    (tester) async {
      final container = await _pumpPathways(tester);
      Task task() =>
          container.read(roadmapProvider).pathways.single.allTasks.first;
      await tester.tapAndSettle(find.text(_plan.title));
      await tester.tapAndSettle(_key('task_0_0'));
      for (final text in [
        _walk.description,
        ..._walk.equipmentNeeded,
        _walk.safetyNote!,
        _walk.easierVariation!,
        _walk.progressionTip!,
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('Specific days'), findsOneWidget);
      expect(find.textContaining('Mon, Wed'), findsOneWidget);
      await tester.tapAndSettle(find.text('Complete'));
      expect(task().isCompleted, isTrue);
      expect(find.text('Undo completion'), findsOneWidget);
      await tester.back();
      expect(tester.progress, 0.5);
      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.text('1 of 2 tasks complete'), findsOneWidget);
      await tester.tapAndSettle(_key('task_0_0'));
      await tester.tapAndSettle(find.text('Skip'));
      expect(task().isSkipped, isTrue);
      expect(task().isCompleted, isFalse);
      await tester.back();
      expect(tester.progress, 0);
      expect(find.text('1 / 1'), findsNothing);
      expect(find.text('Skipped'), findsOneWidget);
      await tester.tapAndSettle(_key('task_0_0'));
      await tester.tapAndSettle(find.text('Undo skip'));
      expect(task().isSkipped, isFalse);
      await tester.tapAndSettle(find.text('Complete'));
      await tester.tapAndSettle(find.text('Undo completion'));
      expect(task().completedAt, isNull);
      expect(task().isCompleted, isFalse);
    },
  );

  testWidgets(
    'picker cancel is a no-op, a new reminder survives reopen and Adapt has feedback',
    (tester) async {
      final container = await _pumpPathways(tester);
      Task task() =>
          container.read(roadmapProvider).pathways.single.allTasks.first;
      await tester.tapAndSettle(find.text(_plan.title));
      await tester.tapAndSettle(_key('task_0_0'));
      await tester.tapAndSettle(find.text('Edit Reminder Time'));
      expect(
        tester
            .widget<TimePickerDialog>(find.byType(TimePickerDialog))
            .initialTime,
        const TimeOfDay(hour: 7, minute: 15),
      );
      await tester.tapAndSettle(find.text('Cancel'));
      expect(task().customReminderTime, isNull);

      await tester.tapAndSettle(find.text('Edit Reminder Time'));
      await tester.tapAndSettle(find.byIcon(Icons.keyboard_outlined));
      await tester.enterText(find.byType(TextField).last, '45');
      await tester.tapAndSettle(find.text('OK'));
      expect(task().customReminderTime, '07:45');
      await tester.back();
      expect(find.textContaining('07:45'), findsOneWidget);
      await tester.tapAndSettle(_key('task_0_0'));
      await tester.tapAndSettle(find.text('Edit Reminder Time'));
      expect(
        tester
            .widget<TimePickerDialog>(find.byType(TimePickerDialog))
            .initialTime,
        const TimeOfDay(hour: 7, minute: 45),
      );
      await tester.tapAndSettle(find.text('Cancel'));
      await tester.tapAndSettle(find.text('Modify / Adapt Task'));
      expect(find.text('Adapt this task'), findsOneWidget);
    },
  );

  testWidgets(
    'empty fields are hidden and the Adapt callback receives current state',
    (tester) async {
      final container = await _pumpPathways(tester);
      final id = container.read(roadmapProvider).pathways.single.id;
      Task? adapted;
      final sheet = showModalBottomSheet<void>(
        context: tester.element(find.text(_plan.title)),
        isScrollControlled: true,
        builder: (_) => TaskDetailSheet(
          pathwayId: id,
          phaseIndex: 1,
          taskIndex: 0,
          onAdapt: (task) => adapted = task,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Equipment'), findsNothing);
      expect(find.text('Easier variation'), findsNothing);
      expect(find.text('Progression tip'), findsNothing);
      expect(find.bySemanticsLabel('Safety note'), findsNothing);
      await tester.tapAndSettle(_key('task_skip'));
      await tester.tapAndSettle(_key('task_adapt'));
      expect(adapted?.taskId, 'loop');
      expect(adapted?.isSkipped, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.back();
      await sheet;
    },
  );

  for (final size in [const Size(360, 800), const Size(390, 844)]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('long content at $size, ${mode.name}, ${scale}x', (
          tester,
        ) async {
          final long = 'A walk around the garden with a friend ' * 4;
          final plan = _plan.copyWith(
            title: long,
            description: long,
            safetyDisclaimer: long,
            milestones: [Milestone(weekNumber: 1, title: long, goal: long)],
            phases: [
              Phase(
                phaseNumber: 1,
                title: long,
                tasks: [
                  _walk.copyWith(
                    title: long,
                    description: long,
                    equipmentNeeded: [long],
                  ),
                ],
              ),
            ],
          );
          final container = await _pumpPathways(
            tester,
            plan: plan,
            size: size,
            mode: mode,
            scale: scale,
          );
          final id = container.read(roadmapProvider).pathways.single.id;
          await tester.tapAndSettle(_key('delete_pathway_$id'));
          await tester.tapAndSettle(find.text('Cancel'));
          await tester.tapAndSettle(_key('view_plan_$id'));
          await tester.tapAndSettle(find.text('Safety Notes & Limitations'));
          await tester.tapAndSettle(_key('task_0_0'));
          await tester.tapAndSettle(_key('task_complete'));
          await tester.tapAndSettle(_key('task_reminder'));
          await tester.tapAndSettle(find.text('Cancel'));
          await tester.tapAndSettle(_key('task_adapt'));
          expect(find.text('Adapt this task'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
