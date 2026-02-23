import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/state/auth_controller.dart';

class ActionsScreen extends ConsumerStatefulWidget {
  const ActionsScreen({super.key});

  @override
  ConsumerState<ActionsScreen> createState() => _ActionsScreenState();
}

class _ActionsScreenState extends ConsumerState<ActionsScreen> {
  late Future<List<Map<String, dynamic>>> _tipsFuture = _loadTips();

  Future<List<Map<String, dynamic>>> _loadTips() async {
    final client = ref.read(supabaseClientProvider);
    final rows = await client.from('tips').select('*').limit(50);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> _refresh() async {
    setState(() => _tipsFuture = _loadTips());
    await _tipsFuture;
  }

  Future<void> _markDone(String tipId) async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;

    final client = ref.read(supabaseClientProvider);
    final payloads = <Map<String, dynamic>>[
      {'user_id': user.id, 'tip_id': tipId, 'completed': true},
      {'user_id': user.id, 'tip_id': tipId, 'status': 'done'},
      {
        'user_id': user.id,
        'tip_id': tipId,
        'completed_at': DateTime.now().toIso8601String(),
      },
    ];

    for (final p in payloads) {
      try {
        await client.from('user_actions').insert(p);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Action enregistrée ✅')),
        );
        return;
      } on PostgrestException catch (_) {
        continue;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Erreur lors de l\'enregistrement')),
    );
  }

  IconData _iconForCategory(String category) {
    final c = category.toLowerCase();
    if (c.contains('chauffage') || c.contains('chauffe')) return Icons.thermostat_rounded;
    if (c.contains('isolation') || c.contains('isol')) return Icons.home_repair_service_rounded;
    if (c.contains('eau')) return Icons.water_drop_rounded;
    if (c.contains('éclairage') || c.contains('lumiere')) return Icons.lightbulb_rounded;
    if (c.contains('électro') || c.contains('appareil')) return Icons.power_rounded;
    return Icons.eco_rounded;
  }

  Color _colorForDifficulty(String difficulty, ColorScheme scheme) {
    final d = difficulty.toLowerCase();
    if (d.contains('facile') || d.contains('easy')) return const Color(0xFF22C55E);
    if (d.contains('moyen') || d.contains('medium')) return const Color(0xFFF59E0B);
    if (d.contains('difficile') || d.contains('hard')) return const Color(0xFFEF4444);
    return scheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _tipsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: scheme.primary),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Chargement…',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                        ),
                  ),
                ],
              ),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 48, color: scheme.error),
                    const SizedBox(height: 16),
                    Text(
                      'Erreur: ${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            );
          }
          final tips = snapshot.data ?? const <Map<String, dynamic>>[];
          if (tips.isEmpty) {
            return ListView(
              padding: EdgeInsets.zero,
              children: [
                _HeroHeader(scheme: scheme),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const SizedBox(height: 40),
                      Icon(Icons.check_circle_outline_rounded, size: 64, color: scheme.onSurface.withValues(alpha: 0.4)),
                      const SizedBox(height: 16),
                      Text(
                        'Aucun conseil disponible.',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.7),
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          return ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _HeroHeader(scheme: scheme),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${tips.length} action${tips.length > 1 ? 's' : ''} recommandée${tips.length > 1 ? 's' : ''}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                    ),
                    const SizedBox(height: 16),
                    ...tips.map((t) => _ActionCard(
                          scheme: scheme,
                          id: (t['id'] ?? t['tip_id'] ?? '').toString(),
                          title: (t['title'] ?? t['name'] ?? 'Conseil').toString(),
                          category: (t['category'] ?? '').toString(),
                          difficulty: (t['difficulty'] ?? '').toString(),
                          description: (t['description'] ?? t['details'] ?? '').toString(),
                          iconForCategory: _iconForCategory,
                          colorForDifficulty: _colorForDifficulty,
                          onMarkDone: _markDone,
                        )),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primary.withValues(alpha: 0.2),
            scheme.secondary.withValues(alpha: 0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.2),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(Icons.checklist_rounded, color: scheme.primary, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Actions',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Des gestes simples pour réduire ta consommation.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                          height: 1.3,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.scheme,
    required this.id,
    required this.title,
    required this.category,
    required this.difficulty,
    required this.description,
    required this.iconForCategory,
    required this.colorForDifficulty,
    required this.onMarkDone,
  });

  final ColorScheme scheme;
  final String id;
  final String title;
  final String category;
  final String difficulty;
  final String description;
  final IconData Function(String) iconForCategory;
  final Color Function(String, ColorScheme) colorForDifficulty;
  final Future<void> Function(String) onMarkDone;

  @override
  Widget build(BuildContext context) {
    final icon = iconForCategory(category);
    final diffColor = colorForDifficulty(difficulty, scheme);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {},
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: scheme.primary, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                ),
                          ),
                          const SizedBox(height: 10),
                          if (category.isNotEmpty || difficulty.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (category.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: scheme.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      category,
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: scheme.primary,
                                          ),
                                    ),
                                  ),
                                if (difficulty.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: diffColor.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Niveau: $difficulty',
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: diffColor,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (id.isNotEmpty)
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => onMarkDone(id),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_outline_rounded, size: 18, color: scheme.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'Fait',
                                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.85),
                          height: 1.45,
                        ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 14, color: scheme.tertiary.withValues(alpha: 0.8)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Personnalisable par IA selon ton profil.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.55),
                              fontStyle: FontStyle.italic,
                            ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
