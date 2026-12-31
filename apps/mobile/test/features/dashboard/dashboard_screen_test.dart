import 'package:bloompath/core/app_router.dart';
import 'package:bloompath/core/app_theme.dart';
import 'package:bloompath/features/dashboard/dashboard_checklist.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/models/user_profile.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/navigation_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/providers/roadmap_provider.dart';
import 'package:bloompath/providers/template_provider.dart';
import 'package:bloompath/providers/user_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';
import 'package:bloompath/widgets/task_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('empty dashboard links to Explore and selects its tab', (
    tester,
  ) async {
    final container = await _showDashboard(tester);
    await tester.tap(find.text('Explore pathways'));
    await tester.pumpAndSettle();

    expect(_location(container), '/explore');
    expect(container.read(selectedTabIndexProvider), 1);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('pathway cards link to My Pathways', (tester) async {
    final container = await _showDashboard(tester, pathways: [_morningPathway]);
    expect(find.text('Hi, Sam'), findsOneWidget);
    expect(find.text('4 Day Streak'), findsOneWidget);

    await tester.tap(find.text('Morning mobility').first);
    await tester.pumpAndSettle();

    expect(_location(container), '/pathways');
    expect(container.read(selectedTabIndexProvider), 2);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('complete, skip and undo update today’s ring and celebration', (
    tester,
  ) async {
    await _showDashboard(tester, pathways: [_morningPathway, _pausedPathway]);
    final ring = find.byType(CircularProgressIndicator);
    final toggle = find.byKey(const Key('task_card_toggle')).first;

    expect(find.text('0/2 done'), findsOneWidget);
    expect(find.text('Saturday stretch'), findsNothing);
    expect(find.text('Paused pathway'), findsNothing);
    expect(tester.widget<CircularProgressIndicator>(ring).value, 0);

    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(find.text('1/2 done'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(tester.widget<CircularProgressIndicator>(ring).value, 0.5);

    final menu = find.byTooltip('Actions for Shoulder release');
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('1/2 done'), findsOneWidget);
    expect(find.text('1 skipped'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(tester.widget<CircularProgressIndicator>(ring).value, 1);
    expect(find.text('All set for today'), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget);

    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo skip'));
    await tester.pumpAndSettle();

    expect(find.text('All set for today'), findsNothing);
    expect(tester.widget<CircularProgressIndicator>(ring).value, 0.5);
    final secondToggle = find.byKey(const Key('task_card_toggle')).last;
    await tester.ensureVisible(secondToggle);
    await tester.tap(secondToggle);
    await tester.pumpAndSettle();

    expect(find.text('2/2 done'), findsOneWidget);
    expect(find.text('All set for today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('local checks reset on the next day', (tester) async {
    final day = StateProvider((ref) => DateTime(2026, 12, 31));
    final container = await _showDashboard(
      tester,
      pathways: [_morningPathway],
      day: day,
    );
    final toggle = find.byKey(const Key('task_card_toggle')).first;
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(find.text('1/2 done'), findsOneWidget);

    container.read(day.notifier).state = DateTime(2027, 1, 1);
    await tester.pumpAndSettle();
    expect(find.text('0/2 done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.3]) {
        testWidgets(
          'fits ${width.toInt()}×844, ${brightness.name}, text scale $scale',
          (tester) async {
            await _showDashboard(
              tester,
              width: width,
              brightness: brightness,
              scale: scale,
              pathways: [_morningPathway, _narrowLayoutPathway],
            );
            expect(find.text('Today’s progress'), findsOneWidget);
            final taskMenu = find.byTooltip(
              'Actions for A longer title for the evening routine',
            );
            await tester.scrollUntilVisible(
              taskMenu,
              120,
              scrollable: find.byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              ),
            );
            await tester.pumpAndSettle();
            expect(taskMenu.hitTestable(), findsOneWidget);
            expect(find.byType(TaskCard), findsWidgets);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}

String _location(ProviderContainer container) => container
    .read(appRouterProvider)
    .routerDelegate
    .currentConfiguration
    .uri
    .path;

Future<ProviderContainer> _showDashboard(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  Brightness brightness = Brightness.light,
  List<PersistedPathway> pathways = const [],
  StateProvider<DateTime>? day,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      authStateProvider.overrideWith(
        (ref) => Stream.value(
          const AuthUser(id: 'test-user', displayName: 'Auth name'),
        ),
      ),
      onboardingCompleteProvider.overrideWith(_CompletedOnboarding.new),
      userProfileProvider.overrideWith(_TestProfile.new),
      roadmapProvider.overrideWith(() => _TestRoadmaps(pathways)),
      curatedTemplatesProvider.overrideWith((ref) => const <Roadmap>[]),
      dashboardDayProvider.overrideWith(
        (ref) => day == null ? DateTime(2026, 12, 31) : ref.watch(day),
      ),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(appRouterProvider);
  addTearDown(router.dispose);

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
  return container;
}

class _CompletedOnboarding extends OnboardingCompleteNotifier {
  @override
  bool build() => true;
}

class _TestProfile extends UserProfileNotifier {
  @override
  UserProfile build() =>
      const UserProfile(id: 'test-user', displayName: 'Sam', streakDays: 4);
}

class _TestRoadmaps extends RoadmapNotifier {
  _TestRoadmaps(this.pathways);

  final List<PersistedPathway> pathways;

  @override
  RoadmapState build() => RoadmapState(pathways: pathways);
}

final _morningPathway = _pathway('morning', 'Morning mobility', [
  const Task(
    taskId: 'walk',
    title: 'Morning walk',
    durationMinutes: 12,
    dayOfWeek: ['Thu', 'Fri'],
  ),
  const Task(taskId: 'release', title: 'Shoulder release', durationMinutes: 5),
  const Task(taskId: 'stretch', title: 'Saturday stretch', dayOfWeek: ['Sat']),
]);

final _pausedPathway = _pathway('paused', 'Paused pathway', [
  const Task(taskId: 'off', title: 'Paused task'),
]).copyWith(status: PathwayStatus.paused);

final _narrowLayoutPathway =
    _pathway('evening', 'An evening pathway with a longer title', [
      const Task(
        taskId: 'walk',
        title: 'A longer title for the evening routine',
        durationMinutes: 20,
        customReminderTime:
            'In the evening after putting away the kitchen supplies',
        isCompleted: true,
      ),
    ]);

PersistedPathway _pathway(String id, String title, List<Task> tasks) {
  final date = DateTime.utc(2026, 12, 30);
  return PersistedPathway(
    id: id,
    uid: 'test-user',
    roadmap: Roadmap(
      id: id,
      title: title,
      category: 'wellness',
      phases: [Phase(phaseNumber: 1, title: 'First week', tasks: tasks)],
    ),
    source: 'template',
    status: PathwayStatus.active,
    createdAt: date,
    updatedAt: date,
  );
}
