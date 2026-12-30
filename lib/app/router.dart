import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/about/presentation/about_screen.dart';
import '../features/auth/presentation/cgpa_pin_setup_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/bus/presentation/bus_screen.dart';
import '../features/clubs/domain/club_models.dart';
import '../features/clubs/presentation/club_post_detail_screen.dart';
import '../features/clubs/presentation/clubs_screen.dart';
import '../features/clubs/presentation/coordinator_hub_screen.dart';
import '../features/clubs/presentation/follow_clubs_screen.dart';
import '../features/clubs/presentation/join_coordinator_screen.dart';
import '../features/clubs/presentation/post_composer_screen.dart';
import '../features/exams/presentation/exams_screen.dart';
import '../features/feedback/presentation/feedback_screen.dart';
import '../features/holidays/presentation/holidays_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/more/presentation/more_screen.dart';
import '../features/notices/presentation/notices_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/notifications/presentation/whats_new_screen.dart';
import '../features/payments/presentation/payments_screen.dart';
import '../features/portal/presentation/iums_portal_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/results/presentation/results_screen.dart';
import '../features/routine/presentation/all_routines_screen.dart';
import '../features/routine/presentation/routine_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/splash/presentation/splash_screen.dart';
import 'app_shell.dart';
import 'providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

class _SessionRefreshListenable extends ChangeNotifier {
  _SessionRefreshListenable(this.ref) {
    _sub = ref.listen<AppSessionState>(
      appSessionProvider,
      (prev, next) {
        if (prev?.isAuthenticated != next.isAuthenticated) {
          notifyListeners();
        }
      },
    );
    _pinSub = ref.listen<bool>(
      needsCgpaPinSetupProvider,
      (prev, next) {
        if (prev != next) {
          notifyListeners();
        }
      },
    );
  }

  final Ref ref;
  late final ProviderSubscription<AppSessionState> _sub;
  late final ProviderSubscription<bool> _pinSub;

  @override
  void dispose() {
    _sub.close();
    _pinSub.close();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _SessionRefreshListenable(ref);
  final skipSplash = ref.watch(skipSplashProvider);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: skipSplash ? '/home' : '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final isAuthenticated = ref.read(appSessionProvider).isAuthenticated;
      final needsPinSetup = ref.read(needsCgpaPinSetupProvider);
      final location = state.matchedLocation;

      if (location == '/splash') return null;

      final isPublicRoute = location == '/login' || location == '/signin';

      if (!isAuthenticated && !isPublicRoute) {
        return '/login';
      }
      if (isAuthenticated && needsPinSetup) {
        return location == '/setup-pin' ? null : '/setup-pin';
      }
      if (isAuthenticated &&
          !needsPinSetup &&
          (isPublicRoute || location == '/setup-pin')) {
        return '/home';
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: const LoginScreen(),
          transitionsBuilder: (context, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
      GoRoute(
        path: '/setup-pin',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CgpaPinSetupScreen(),
      ),
      GoRoute(
        path: '/signin',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const IumsPortalScreen(
          captureSessionMode: true,
        ),
      ),
      GoRoute(
        path: '/portal',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => IumsPortalScreen(
          captureSessionMode: false,
          initialUrl: state.uri.queryParameters['url'],
          customTitle: state.uri.queryParameters['title'],
        ),
      ),
      GoRoute(
        path: '/profile',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/payments',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PaymentsScreen(),
      ),
      GoRoute(
        path: '/notices',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NoticesScreen(),
      ),
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/whats-new',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const WhatsNewScreen(),
      ),
      GoRoute(
        path: '/results',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ResultsScreen(showBackButton: true),
      ),
      GoRoute(
        path: '/bus',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => MaterialPage<void>(
          key: state.pageKey,
          name: '/bus',
          child: const BusScreen(),
        ),
      ),
      GoRoute(
        path: '/clubs',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final clubId = state.uri.queryParameters['club'];
          return ClubsScreen(key: ValueKey(clubId), initialClubId: clubId);
        },
      ),
      GoRoute(
        path: '/clubs/follow',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const FollowClubsScreen(),
      ),
      GoRoute(
        path: '/clubs/join',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const JoinCoordinatorScreen(),
      ),
      GoRoute(
        path: '/clubs/coordinator',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CoordinatorHubScreen(),
      ),
      GoRoute(
        path: '/clubs/post/new',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PostComposerScreen(),
      ),
      GoRoute(
        path: '/clubs/post/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => PostComposerScreen(
          editingPost: state.extra is ClubPost ? state.extra! as ClubPost : null,
        ),
      ),
      GoRoute(
        path: '/clubs/:clubId/posts/:postId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ClubPostDetailScreen(
          clubId: state.pathParameters['clubId'] ?? '',
          postId: state.pathParameters['postId'] ?? '',
          initialPost: state.extra is ClubPost ? state.extra! as ClubPost : null,
        ),
      ),
      GoRoute(
        path: '/feedback',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const FeedbackScreen(),
      ),
      GoRoute(
        path: '/all-routines',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AllRoutinesScreen(),
      ),
      GoRoute(
        path: '/exams',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ExamsScreen(),
      ),
      GoRoute(
        path: '/holidays',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const HolidaysScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/about',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AboutScreen(),
      ),
      StatefulShellRoute(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        navigatorContainerBuilder: (context, navigationShell, children) {
          return AnimatedTabBranchContainer(
            currentIndex: navigationShell.currentIndex,
            children: children,
          );
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/routine',
                builder: (context, state) => const RoutineScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/quizzes',
                builder: (context, state) => const ExamsScreen(isTab: true),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/more',
                builder: (context, state) => const MoreScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
