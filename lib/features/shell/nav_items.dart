import 'package:flutter/material.dart';

enum NavItemKey {
  dashboard,
  actions,
  ecoscore,
  challenges,
  goals,
  leaderboard,
  consumption,
  predictions,
  chat,
  comparator,
  colocation,
  alerts,
  audits,
  export,
  settings,
}

class NavItem {
  const NavItem({
    required this.key,
    required this.label,
    required this.icon,
    required this.route,
  });

  final NavItemKey key;
  final String label;
  final IconData icon;
  final String route;
}

List<NavItem> buildNavItems({required bool isFr}) {
  return [
    NavItem(
      key: NavItemKey.dashboard,
      label: isFr ? 'Dashboard' : 'Dashboard',
      icon: Icons.home_outlined,
      route: '/app/dashboard',
    ),
    NavItem(
      key: NavItemKey.actions,
      label: isFr ? 'Mes Actions' : 'My Actions',
      icon: Icons.check_circle_outline,
      route: '/app/actions',
    ),
    NavItem(
      key: NavItemKey.ecoscore,
      label: isFr ? 'Éco-Score' : 'Eco-Score',
      icon: Icons.emoji_nature_outlined,
      route: '/app/ecoscore',
    ),
    NavItem(
      key: NavItemKey.challenges,
      label: isFr ? 'Défis' : 'Challenges',
      icon: Icons.emoji_events_outlined,
      route: '/app/challenges',
    ),
    NavItem(
      key: NavItemKey.goals,
      label: isFr ? 'Objectifs' : 'Goals',
      icon: Icons.track_changes_outlined,
      route: '/app/goals',
    ),
    NavItem(
      key: NavItemKey.leaderboard,
      label: isFr ? 'Classement' : 'Leaderboard',
      icon: Icons.leaderboard_outlined,
      route: '/app/leaderboard',
    ),
    NavItem(
      key: NavItemKey.consumption,
      label: isFr ? 'Consommation' : 'Consumption',
      icon: Icons.show_chart_outlined,
      route: '/app/consumption',
    ),
    NavItem(
      key: NavItemKey.predictions,
      label: isFr ? 'Prédictions IA' : 'AI predictions',
      icon: Icons.auto_graph_outlined,
      route: '/app/predictions',
    ),
    NavItem(
      key: NavItemKey.chat,
      label: isFr ? 'Coach IA' : 'AI coach',
      icon: Icons.smart_toy_outlined,
      route: '/app/chat',
    ),
    NavItem(
      key: NavItemKey.comparator,
      label: isFr ? 'Comparateur IA' : 'AI comparator',
      icon: Icons.compare_arrows_outlined,
      route: '/app/comparator',
    ),
    NavItem(
      key: NavItemKey.colocation,
      label: isFr ? 'Colocation' : 'Colocation',
      icon: Icons.groups_outlined,
      route: '/app/colocation',
    ),
    NavItem(
      key: NavItemKey.alerts,
      label: isFr ? 'Alertes IA' : 'AI alerts',
      icon: Icons.notifications_active_outlined,
      route: '/app/notifications',
    ),
    NavItem(
      key: NavItemKey.audits,
      label: isFr ? 'Étiquettes' : 'Labels',
      icon: Icons.local_offer_outlined,
      route: '/app/audits',
    ),
    NavItem(
      key: NavItemKey.export,
      label: isFr ? 'Exporter' : 'Export',
      icon: Icons.download_outlined,
      route: '/app/export',
    ),
    NavItem(
      key: NavItemKey.settings,
      label: isFr ? 'Paramètres' : 'Settings',
      icon: Icons.settings_outlined,
      route: '/app/settings',
    ),
  ];
}
