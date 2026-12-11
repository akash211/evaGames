import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_log.dart';
import 'core/theme.dart';
import 'data/app_state.dart';
import 'features/challenge/challenge_screen.dart';
import 'features/looks/my_looks_screen.dart';
import 'features/makeme/make_me_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/photo/photo_shoot_screen.dart';
import 'features/shell/shell_screen.dart';
import 'features/studio/studio_screen.dart';

/// Routes (ARCHITECTURE 2): onboarding only while there is no profile, then the tab shell.
final routerProvider = Provider<GoRouter>((ref) {
  final hasProfile = ref.read(bootProvider).profile != null;
  return GoRouter(
    initialLocation: hasProfile ? '/studio' : '/onboarding',
    observers: [_ScreenLog()],
    redirect: (context, state) {
      final noProfile = ref.read(profileProvider) == null;
      if (noProfile && state.matchedLocation != '/onboarding') return '/onboarding';
      if (!noProfile && state.matchedLocation == '/onboarding') return '/studio';
      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/studio'),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      ShellRoute(
        builder: (_, state, child) => ShellScreen(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/studio', builder: (_, _) => const StudioScreen()),
          GoRoute(path: '/challenge', builder: (_, _) => const ChallengeScreen()),
          GoRoute(path: '/looks', builder: (_, _) => const MyLooksScreen()),
        ],
      ),
      GoRoute(path: '/makeme', builder: (_, _) => const MakeMeScreen()),
      // full screen, above the tab shell (pushed from the studio's Done button)
      GoRoute(
        path: '/photoshoot',
        builder: (_, state) => PhotoShootScreen(itemImages: (state.extra as Map<String, ui.Image>?) ?? const {}),
      ),
    ],
  );
});

class FashionStudioApp extends ConsumerWidget {
  const FashionStudioApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Fashion Studio',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}

/// Logs screen changes (route paths only, never arguments).
class _ScreenLog extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      AppLog.log('screen', 'open ${route.settings.name ?? route.runtimeType}');

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      AppLog.log('screen', 'open ${newRoute?.settings.name ?? newRoute.runtimeType}');
}
