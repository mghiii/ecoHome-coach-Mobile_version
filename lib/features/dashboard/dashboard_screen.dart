import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/i18n/strings.dart';
import '../../app/services/weekly_tips_service.dart';
import '../../app/state/app_settings_controller.dart';
import '../../app/state/auth_controller.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Future<Map<String, dynamic>>? _weeklyFuture;

  Future<Map<String, dynamic>> _loadWeekly({bool force = false}) async {
    final auth = ref.read(authControllerProvider);
    final uid = auth.user?.id;
    if (uid == null) return const {};
    final prefs = ref.read(sharedPreferencesProvider);
    final settings = ref.read(appSettingsProvider);
    final client = ref.read(supabaseClientProvider);
    final service = WeeklyTipsService(client: client, prefs: prefs);
    return service.getWeeklyTips(
      userId: uid,
      locale: settings.locale.languageCode,
      forceRefresh: force,
    );
  }

  @override
  void initState() {
    super.initState();
    _weeklyFuture = _loadWeekly();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final auth = ref.watch(authControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final name = auth.user?.email ?? '';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _HeroHeader(
          title: 'Bonjour',
          subtitle: name.isEmpty ? 'Bienvenue sur EcoHome.' : name,
        ),
        const SizedBox(height: 14),
        Text(
          s.t('dashboard.quickActions'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final crossAxisCount = c.maxWidth >= 680 ? 4 : 2;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.35,
              children: [
                _QuickCard(
                  title: s.t('dashboard.consumption'),
                  icon: Icons.bolt,
                  accent: scheme.primary,
                  onTap: () => context.go('/app/consumption'),
                ),
                _QuickCard(
                  title: 'Étiquettes',
                  icon: Icons.local_offer,
                  accent: scheme.tertiary,
                  onTap: () => context.go('/app/audits'),
                ),
                _QuickCard(
                  title: s.t('dashboard.notifications'),
                  icon: Icons.notifications_active,
                  accent: scheme.secondary,
                  onTap: () => context.go('/app/notifications'),
                ),
                _QuickCard(
                  title: s.t('dashboard.colocation'),
                  icon: Icons.groups,
                  accent: const Color(0xFF60A5FA),
                  onTap: () => context.go('/app/colocation'),
                ),
                _QuickCard(
                  title: s.t('bills.title'),
                  icon: Icons.receipt_long,
                  accent: const Color(0xFFF59E0B),
                  onTap: () => context.go('/app/bills'),
                ),
                _QuickCard(
                  title: 'EcoScore',
                  icon: Icons.emoji_nature,
                  accent: const Color(0xFF34D399),
                  onTap: () => context.go('/app/ecoscore'),
                ),
                _QuickCard(
                  title: 'Défis',
                  icon: Icons.emoji_events,
                  accent: const Color(0xFFA78BFA),
                  onTap: () => context.go('/app/challenges'),
                ),
                _QuickCard(
                  title: s.t('settings.admin'),
                  icon: Icons.admin_panel_settings,
                  accent: const Color(0xFFFB7185),
                  onTap: () => context.go('/app/admin'),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Conseils de la semaine',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Personnalisés par IA (profil + consommations) et mis en cache par utilisateur: pas de régénération au refresh.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                FutureBuilder(
                  future: _weeklyFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(),
                      );
                    }
                    if (snapshot.hasError) {
                      return Text('Erreur IA: ${snapshot.error}');
                    }
                    final data = snapshot.data ?? const <String, dynamic>{};
                    final tips = _extractTips(data);
                    if (tips.isEmpty) {
                      return const Text(
                        'Aucun conseil disponible pour le moment.',
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...tips
                            .take(5)
                            .map(
                              (t) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '• ',
                                      style: TextStyle(
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Expanded(child: Text(t)),
                                  ],
                                ),
                              ),
                            ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: () => context.go('/app/actions'),
                      icon: const Icon(Icons.check_circle),
                      label: const Text('Voir mes actions'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        setState(() {
                          _weeklyFuture = _loadWeekly(force: true);
                        });
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Régénérer'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<String> _extractTips(Map<String, dynamic> data) {
    final direct = data['tips'];
    if (direct is List) {
      return direct
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }
    final nested = data['data'];
    if (nested is Map && nested['tips'] is List) {
      return (nested['tips'] as List)
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }
    final text = data['summary'] ?? data['content'] ?? data['message'];
    if (text is String && text.trim().isNotEmpty) {
      return text
          .split('\n')
          .map((l) => l.replaceFirst(RegExp(r'^[\s•\-]+'), '').trim())
          .where((l) => l.isNotEmpty)
          .toList();
    }
    return const [];
  }
}

class _QuickCard extends StatelessWidget {
  const _QuickCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accent),
              ),
              const Spacer(),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(
                'Voir',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [
            scheme.primary.withValues(alpha: 0.18),
            scheme.tertiary.withValues(alpha: 0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.eco, color: scheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.75),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
