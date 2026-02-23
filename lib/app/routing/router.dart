import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/housing_profile_repository.dart';
import '../data/user_role_repository.dart';
import '../state/auth_controller.dart';
import '../../features/admin/admin_screen.dart';
import '../../features/auth/reset_password_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/auth/sign_up_screen.dart';
import '../../features/audits/audits_screen.dart';
import '../../features/bills/bills_screen.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/colocation/colocation_screen.dart';
import '../../features/consumption/consumption_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/goals/goals_screen.dart';
import '../../features/leaderboard/leaderboard_screen.dart';
import '../../features/ecoscore/ecoscore_screen.dart';
import '../../features/challenges/challenges_screen.dart';
import '../../features/predictions/predictions_screen.dart';
import '../../features/comparator/comparator_screen.dart';
import '../../features/export/export_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/app_shell.dart';
import '../../features/tips/actions_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authControllerProvider);
  final client = ref.watch(supabaseClientProvider);
  final housingRepo = HousingProfileRepository(client);
  final roleRepo = UserRoleRepository(client);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/app/dashboard',
    refreshListenable: auth,
    redirect: (context, state) async {
      final isAuthRoute =
          state.matchedLocation == '/sign-in' ||
          state.matchedLocation == '/sign-up' ||
          state.matchedLocation == '/reset-password';

      if (!auth.isSignedIn) {
        return isAuthRoute ? null : '/sign-in';
      }

      if (isAuthRoute) return '/app/dashboard';

      final uid = auth.user!.id;
      final hasProfile = await housingRepo.existsForUser(uid);

      if (!hasProfile && state.matchedLocation != '/onboarding') {
        return '/onboarding';
      }

      if (hasProfile && state.matchedLocation == '/onboarding') {
        return '/app/dashboard';
      }

      if (state.matchedLocation.startsWith('/app/admin')) {
        final isAdmin = await roleRepo.isAdmin(uid);
        if (!isAdmin) return '/app/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: '/sign-up',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/app/dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/app/consumption',
            builder: (context, state) => const ConsumptionScreen(),
          ),
          GoRoute(
            path: '/app/actions',
            builder: (context, state) => const ActionsScreen(),
          ),
          GoRoute(
            path: '/app/goals',
            builder: (context, state) => const GoalsScreen(),
          ),
          GoRoute(
            path: '/app/leaderboard',
            builder: (context, state) => const LeaderboardScreen(),
          ),
          GoRoute(
            path: '/app/audits',
            builder: (context, state) => const AuditsScreen(),
          ),
          GoRoute(
            path: '/app/predictions',
            builder: (context, state) => const PredictionsScreen(),
          ),
          GoRoute(
            path: '/app/chat',
            builder: (context, state) => const ChatScreen(),
          ),
          GoRoute(
            path: '/app/comparator',
            builder: (context, state) => const ComparatorScreen(),
          ),
          GoRoute(
            path: '/app/notifications',
            builder: (context, state) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/app/colocation',
            builder: (context, state) => const ColocationScreen(),
          ),
          GoRoute(
            path: '/app/bills',
            builder: (context, state) => const BillsScreen(),
          ),
          GoRoute(
            path: '/app/ecoscore',
            builder: (context, state) => const EcoScoreScreen(),
          ),
          GoRoute(
            path: '/app/challenges',
            builder: (context, state) => const ChallengesScreen(),
          ),
          GoRoute(
            path: '/app/export',
            builder: (context, state) => const ExportScreen(),
          ),
          GoRoute(
            path: '/app/admin',
            builder: (context, state) => const AdminScreen(),
          ),
          GoRoute(
            path: '/app/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
  );
});
