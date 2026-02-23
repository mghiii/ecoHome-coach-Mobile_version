import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/state/app_settings_controller.dart';
import '../../app/state/auth_controller.dart';
import 'nav_items.dart';

class AppSidebar extends ConsumerWidget {
  const AppSidebar({
    super.key,
    required this.currentLocation,
    required this.onNavigate,
    required this.compact,
  });

  final String currentLocation;
  final void Function(String route) onNavigate;
  final bool compact; // true for Drawer; false for permanent rail

  int _selectedIndex(List<NavItem> items) {
    for (var i = 0; i < items.length; i++) {
      if (currentLocation.startsWith(items[i].route)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final isFr = settings.locale.languageCode == 'fr';
    final items = buildNavItems(isFr: isFr);
    final selected = _selectedIndex(items);
    final supabase = ref.read(supabaseClientProvider);

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.tertiary,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(Icons.eco, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'EcoHome',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  isFr ? 'Coach énergie' : 'Energy coach',
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final navList = ListView(
      padding: EdgeInsets.zero,
      children: [
        header,
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(
            'Navigation',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        ...items.asMap().entries.map((entry) {
          final i = entry.key;
          final item = entry.value;
          final selectedHere = i == selected;
          final scheme = Theme.of(context).colorScheme;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Material(
              color: selectedHere
                  ? scheme.primary.withValues(alpha: 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                dense: true,
                leading: Icon(
                  item.icon,
                  color: selectedHere
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.75),
                ),
                title: Text(
                  item.label,
                  style: TextStyle(
                    fontWeight: selectedHere ? FontWeight.w800 : FontWeight.w600,
                    color: selectedHere
                        ? scheme.onSurface
                        : scheme.onSurface.withValues(alpha: 0.9),
                  ),
                ),
                onTap: () => onNavigate(item.route),
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
          child: Material(
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(14),
            child: SwitchListTile(
              value: settings.themeMode == ThemeMode.dark,
              onChanged: (v) {
                settingsCtrl.setThemeMode(v ? ThemeMode.dark : ThemeMode.light);
              },
              secondary: const Icon(Icons.dark_mode_outlined),
              title: Text(isFr ? 'Mode sombre' : 'Dark mode'),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: Text(isFr ? 'Déconnexion' : 'Sign out'),
          onTap: () async {
            await supabase.auth.signOut();
            if (context.mounted) context.go('/sign-in');
          },
        ),
        const SizedBox(height: 10),
      ],
    );

    if (compact) {
      return Drawer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.surface,
                Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.20),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(child: navList),
        ),
      );
    }

    // Permanent rail-like sidebar
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SizedBox(
        width: 290,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.surface,
                Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.18),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(child: navList),
        ),
      ),
    );
  }
}
