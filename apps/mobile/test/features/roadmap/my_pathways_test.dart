import 'package:bloompath/core/app_router.dart';
import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/roadmap/widgets/progress_sprig.dart';
import 'package:bloompath/features/roadmap/widgets/task_detail_sheet.dart';
import 'package:bloompath/models/milestone.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/theme_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('status tabs, pause and resume, and delete confirmation', (
    tester,
  ) async {
    final fixture = await _showPathways(tester);
    final pathway = fixture.active;
    final container = fixture.container;
    final toggle = find.byKey(Key('pause_resume_pathway_${pathway.id}'));
    final delete = find.byKey(Key('delete_pathway_${pathway.id}'));

    expect(find.text('Morning Mobility'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(container.read(roadmapProvider).activeTasks, isEmpty);
    expect(find.text('No active pathways'), findsOneWidget);

    await tester.tap(find.text('Paused'));
    await tester.pumpAndSettle();
    expect(find.text('Morning Mobility'), findsOneWidget);
    expect(find.text('Evening Reset'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Completed & Archived'));
    await tester.pumpAndSettle();
    expect(find.text('Archived Routine'), findsOneWidget);
    expect(find.text('Morning Mobility'), findsNothing);

    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(container.read(roadmapProvider).activeTasks, hasLength(2));

    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Delete pathway?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      container.read(roadmapProvider).activePathways.single.id,
      pathway.id,
    );

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete pathway'));
    await tester.pumpAndSettle();
    expect(container.read(roadmapProvider).activePathways, isEmpty);
    expect(find.text('No active pathways'), findsOneWidget);
  });

  testWidgets(
    'View Plan opens the timeline and task changes update its progress',
    (tester) async {
      await _showPathways(tester);
      await tester.tap(find.text('View Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Pathway details'), findsOneWidget);
      expect(find.text('0 of 2 tasks complete'), findsWidgets);

      final tile = find.text('Breathing reset');
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byType(TaskDetailSheet), findsOneWidget);
      expect(find.text('Breathe at a steady pace.'), findsOneWidget);
      expect(find.text('Variations & progression'), findsNothing);

      await tester.tap(find.text('Complete'));
      await tester.pumpAndSettle();
      expect(find.text('Undo complete'), findsOneWidget);
      Navigator.of(tester.element(find.byType(TaskDetailSheet))).pop();
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 tasks complete'), findsWidgets);

      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Undo skip'), findsOneWidget);

      final editReminder = find.text('Edit Reminder Time');
      await tester.ensureVisible(editReminder);
      await tester.tap(editReminder);
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      final picker = tester.widget<TimePickerDialog>(
        find.byType(TimePickerDialog),
      );
      expect(picker.initialTime, const TimeOfDay(hour: 8, minute: 30));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final localizedTime = const TimeOfDay(
        hour: 8,
        minute: 30,
      ).format(tester.element(find.byType(TaskDetailSheet)));
      expect(find.text(localizedTime), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the pathway URL expands the matching phase and opens the highlighted task',
    (tester) async {
      final fixture = await _showPathways(tester, initialTaskId: 'mobility');
      expect(
        fixture
            .router
            .routeInformationProvider
            .value
            .uri
            .queryParameters['task'],
        'mobility',
      );
      expect(find.byType(TaskDetailSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TaskDetailSheet),
          matching: find.text('Shoulder mobility'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Keep the movement within a comfortable range.'),
        findsOneWidget,
      );
      expect(
        find.text('Easier variation: Try smaller circles.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [360.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.3]) {
        testWidgets(
          'fits ${width.toInt()}×844 in ${brightness.name} at ${scale}x',
          (tester) async {
            final fixture = await _showPathways(
              tester,
              width: width,
              brightness: brightness,
              scale: scale,
            );
            expect(find.text('Completed & Archived'), findsOneWidget);
            expect(tester.takeException(), isNull);

            await tester.tap(find.text('View Plan'));
            await tester.pumpAndSettle();
            expect(find.byType(ProgressSprig), findsOneWidget);
            expect(tester.takeException(), isNull);

            fixture.router.go('/pathways/${fixture.active.id}?task=mobility');
            await tester.pumpAndSettle();
            expect(find.byType(TaskDetailSheet), findsOneWidget);
            expect(find.text('Complete').hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}

const _plan = Roadmap(
  id: 'mobility-plan',
  title: 'Morning Mobility',
  description: 'A short routine for an easier start to your day.',
  safetyDisclaimer: 'Use slow, comfortable movements.',
  milestones: [Milestone(weekNumber: 1, title: 'Start gently')],
  phases: [
    Phase(
      phaseNumber: 1,
      title: 'Build a routine',
      tasks: [
        Task(
          taskId: 'breathing',
          title: 'Breathing reset',
          description: 'Breathe at a steady pace.',
          recommendedTime: '08:30',
          durationMinutes: 4,
        ),
      ],
    ),
    Phase(
      phaseNumber: 2,
      title: 'Make room to move',
      tasks: [
        Task(
          taskId: 'mobility',
          title: 'Shoulder mobility',
          description:
              'Sit tall and gently roll your shoulders forward and back.',
          recommendedTime: '07:30 AM',
          durationMinutes: 8,
          frequency: 'specific_days',
          dayOfWeek: ['Mon', 'Wed', 'Fri'],
          equipmentNeeded: ['Chair with a sturdy back', 'Water bottle'],
          safetyNote: 'Keep the movement within a comfortable range.',
          easierVariation: 'Try smaller circles.',
          progressionTip: 'Build up by one minute each week.',
        ),
      ],
    ),
  ],
);

Future<
  ({ProviderContainer container, GoRouter router, PersistedPathway active})
>
_showPathways(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  Brightness brightness = Brightness.light,
  String? initialTaskId,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    OnboardingCompleteNotifier.storageKey: true,
  });
  final prefs = await SharedPreferences.getInstance();
  final service = MockFirestoreService(prefs: prefs);
  addTearDown(service.dispose);
  final active = await service.saveRoadmap('tester', _plan);
  final paused = await service.saveRoadmap(
    'tester',
    _plan.copyWith(id: 'evening', title: 'Evening Reset'),
  );
  final archived = await service.saveRoadmap(
    'tester',
    _plan.copyWith(id: 'older', title: 'Archived Routine'),
  );
  await service.setPathwayPaused('tester', paused.id, paused: true);
  await service.archivePathway('tester', archived.id);

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      firestoreServiceProvider.overrideWithValue(service),
      authStateProvider.overrideWith(
        (ref) => Stream.value(const AuthUser(id: 'tester')),
      ),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(appRouterProvider);
  addTearDown(router.dispose);
  router.go(
    initialTaskId == null
        ? '/pathways'
        : '/pathways/${active.id}?task=$initialTaskId',
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: brightness == Brightness.light ? AppTheme.light : AppTheme.dark,
        routerConfig: router,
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
  if (initialTaskId == null &&
      router.routerDelegate.currentConfiguration.uri.path != '/pathways') {
    router.go('/pathways');
    await tester.pumpAndSettle();
  }
  return (container: container, router: router, active: active);
}
