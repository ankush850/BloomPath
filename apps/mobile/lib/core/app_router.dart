import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bloompath/features/auth/auth_screen.dart';
import 'package:bloompath/features/dashboard/dashboard_screen.dart';
import 'package:bloompath/features/explore/explore_screen.dart';
import 'package:bloompath/features/onboarding/onboarding_screen.dart';
import 'package:bloompath/features/profile/profile_screen.dart';
import 'package:bloompath/features/progress/progress_screen.dart';
import 'package:bloompath/features/roadmap/roadmap_detail_screen.dart';
import 'package:bloompath/features/roadmap/roadmap_screen.dart';
import 'package:bloompath/features/splash/splash_screen.dart';
import 'package:bloompath/providers/auth_provider.dart';
import 'package:bloompath/providers/onboarding_provider.dart';
import 'package:bloompath/services/auth_service.dart';
import 'package:bloompath/widgets/app_shell.dart';

String? authRedirect(
  String location,
  AsyncValue<AuthUser?> authState,
  bool onboardingComplete,
) {
  if (authState.isLoading) {
    return location == '/splash' ? null : '/splash';
  }

  final isAuthenticated = authState.valueOrNull != null;

  if (!isAuthenticated) {
    return location == '/auth' ? null : '/auth';
  }

  if (!onboardingComplete) {
    return location == '/onboarding' ? null : '/onboarding';
  }

  if (location == '/splash' ||
      location == '/auth' ||
      location == '/onboarding') {
    return '/dashboard';
  }

  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);

  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.listen(onboardingCompleteProvider, (_, _) => refresh.value++);

  // A cold link can pass through splash, sign-in and onboarding. Never carry
  // the current user's open plan into another session on sign-out.
  Uri? pendingPathway;
  bool signedIn = false;
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final onboardingComplete = ref.read(onboardingCompleteProvider);
      final redirect = authRedirect(
        state.matchedLocation,
        authState,
        onboardingComplete,
      );
      final signingOut = signedIn && authState.valueOrNull == null;
      signedIn = authState.valueOrNull != null;
      if (signingOut) {
        pendingPathway = null;
      } else if (redirect != null &&
          state.matchedLocation.startsWith('/pathways/')) {
        pendingPathway = state.uri;
      } else if (redirect == '/dashboard' && pendingPathway != null) {
        final pending = pendingPathway;
        pendingPathway = null;
        return pending.toString();
      }
      return redirect;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(path: '/auth', builder: (context, state) => const AuthScreen()),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pathways',
                builder: (context, state) => const RoadmapScreen(),
                routes: [
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: ':pathwayId',
                    builder: (context, state) {
                      final extra = state.extra;
                      final taskId =
                          state.uri.queryParameters['highlightTaskId'] ??
                          (extra is Map ? extra['highlightTaskId'] : extra);
                      return RoadmapDetailScreen(
                        pathwayId: state.pathParameters['pathwayId']!,
                        highlightTaskId: taskId is String ? taskId : null,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/progress',
                builder: (context, state) => const ProgressScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
