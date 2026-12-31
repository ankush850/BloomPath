import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bloompath/main.dart';
import 'package:bloompath/models/phase.dart';
import 'package:bloompath/models/roadmap.dart';
import 'package:bloompath/models/task.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/providers/theme_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/services/firestore_service.dart';

void main() {
  testWidgets('5-tab shell renders and preserves state across tab switches', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      OnboardingCompleteNotifier.storageKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    final persistence = MockFirestoreService(prefs: prefs);
    addTearDown(persistence.dispose);
    await persistence.saveRoadmap(
      'test-user',
      const Roadmap(
        id: 'daily-reset',
        title: 'Daily reset',
        phases: [
          Phase(
            phaseNumber: 1,
            title: 'First week',
            tasks: [Task(taskId: 'walk', title: 'Morning walk')],
          ),
        ],
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authStateProvider.overrideWith(
            (ref) => Stream.value(
              const AuthUser(id: 'test-user', email: 'test@bloompath.dev'),
            ),
          ),
        ],
        child: const BloomPathApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('My Pathways'), findsOneWidget);
    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    final toggle = find.byKey(const Key('task_card_toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('1/1 done'), findsOneWidget);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Create Custom AI Pathway'), findsOneWidget);

    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    expect(find.text('1/1 done'), findsOneWidget);
  });
}
