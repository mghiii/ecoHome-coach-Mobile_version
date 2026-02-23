import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/i18n/strings.dart';
import 'app_sidebar.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  String _titleForLocation(BuildContext context, String location) {
    final s = AppStrings.of(context);
    if (location.startsWith('/app/actions')) return s.t('nav.actions');
    if (location.startsWith('/app/chat')) return s.t('nav.chat');
    if (location.startsWith('/app/settings')) return s.t('nav.settings');
    if (location.startsWith('/app/consumption')) {
      return s.t('dashboard.consumption');
    }
    if (location.startsWith('/app/audits')) return 'Étiquettes';
    if (location.startsWith('/app/notifications')) return 'Notifications';
    if (location.startsWith('/app/colocation')) {
      return s.t('dashboard.colocation');
    }
    if (location.startsWith('/app/bills')) return s.t('bills.title');
    if (location.startsWith('/app/ecoscore')) return 'EcoScore';
    if (location.startsWith('/app/challenges')) return 'Challenges';
    if (location.startsWith('/app/goals')) return 'Objectifs';
    if (location.startsWith('/app/leaderboard')) return 'Classement';
    if (location.startsWith('/app/predictions')) return 'Prédictions IA';
    if (location.startsWith('/app/comparator')) return 'Comparateur IA';
    if (location.startsWith('/app/export')) return 'Exporter';
    if (location.startsWith('/app/admin')) return s.t('admin.title');
    return s.t('nav.dashboard');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).matchedLocation;
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(title: Text(_titleForLocation(context, location))),
      drawer: isWide
          ? null
          : AppSidebar(
              currentLocation: location,
              compact: true,
              onNavigate: (route) {
                Navigator.of(context).maybePop();
                context.go(route);
              },
            ),
      body: isWide
          ? Row(
              children: [
                AppSidebar(
                  currentLocation: location,
                  compact: false,
                  onNavigate: (route) => context.go(route),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
    );
  }
}
