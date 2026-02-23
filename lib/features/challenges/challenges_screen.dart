import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/state/auth_controller.dart';
import '../../app/state/app_settings_controller.dart';
import '../../app/utils/week_key.dart';

class ChallengesScreen extends ConsumerStatefulWidget {
  const ChallengesScreen({super.key});

  @override
  ConsumerState<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends ConsumerState<ChallengesScreen> {
  late Future<List<_ChallengeStart>> _startedFuture;
  String? _categoryFilter;

  @override
  void initState() {
    super.initState();
    _startedFuture = _loadStarted();
  }

  String _storageKey(String? userId) => 'challenges.started.${userId ?? 'anon'}';

  Future<List<_ChallengeStart>> _loadStarted() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = ref.read(authControllerProvider).user?.id;
    final raw = prefs.getString(_storageKey(userId));
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map((e) => _ChallengeStart.fromJson(e))
          .where((e) => e != null)
          .cast<_ChallengeStart>()
          .toList()
        ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveStarted(List<_ChallengeStart> items) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = ref.read(authControllerProvider).user?.id;
    final payload = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey(userId), payload);
  }

  Future<void> _startChallenge(_Challenge c) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connecte-toi pour lancer un challenge.')),
      );
      return;
    }

    final started = await _startedFuture;
    final next = [
      ...started,
      _ChallengeStart(
        challengeId: c.id,
        title: c.title,
        startedAt: DateTime.now(),
      ),
    ];
    await _saveStarted(next);
    if (!mounted) return;
    setState(() {
      _startedFuture = Future.value(next);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Défi démarré: ${c.title}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _challengeSeed();
    final categories = <String>{for (final c in items) c.category}.toList()
      ..sort();

    List<_Challenge> filtered() {
      final selected = _categoryFilter;
      if (selected == null) return items;
      return items.where((c) => c.category == selected).toList();
    }

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _HeroHeader(
          title: 'Challenges',
          subtitle: "De petits objectifs, un vrai impact.",
          trailing: IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Bientôt: challenges personnalisés par IA.'),
                ),
              );
            },
            icon: const Icon(Icons.auto_awesome),
            tooltip: 'Bientôt: challenges IA',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CategoryFilterBar(
                categories: categories,
                selected: _categoryFilter,
                onSelected: (v) => setState(() => _categoryFilter = v),
              ),
              const SizedBox(height: 16),
              if (_categoryFilter != null) ...[
                _SectionTitle(
                  icon: Icons.tune,
                  title: 'Résultats: ${_categoryFilter!}',
                  subtitle: 'Challenges disponibles pour cette catégorie.',
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Column(
                    key: ValueKey(_categoryFilter),
                    children: [
                      for (final c in filtered())
                        _ChallengeCard(challenge: c),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
              ] else ...[
              _SectionTitle(
                icon: Icons.local_fire_department_outlined,
                title: 'Challenges populaires',
                subtitle: 'Démarre un défi et suis ta progression.',
              ),
              const SizedBox(height: 12),
              ...items.take(6).map((c) => _ChallengeCard(challenge: c)),
              const SizedBox(height: 18),
              _SectionTitle(
                icon: Icons.upcoming_outlined,
                title: 'Autres challenges',
                subtitle: 'Énergie, eau, déchets, mobilité.',
              ),
              const SizedBox(height: 12),
              ...items.skip(6).map((c) => _ChallengeCard(challenge: c)),
              const SizedBox(height: 18),
              ],
              _SectionTitle(
                icon: Icons.bar_chart,
                title: 'Challenges lancés',
                subtitle: 'Ton activité récente (par semaine).',
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<_ChallengeStart>>(
                future: _startedFuture,
                builder: (context, snapshot) {
                  final list = snapshot.data ?? const <_ChallengeStart>[];
                  return _StartedChallengesCard(starts: list);
                },
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.lightbulb_outline,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Bientôt: challenges reliés aux actions + suivi consommation et personnalisés par IA.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primary.withValues(alpha: 0.16),
            scheme.secondary.withValues(alpha: 0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.72),
                        ),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: scheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.65),
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Challenge {
  const _Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.durationLabel,
    required this.category,
    required this.difficulty,
    required this.impactLabel,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final String durationLabel;
  final String category;
  final String difficulty;
  final String impactLabel;
  final IconData icon;
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<String> categories;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.filter_alt_outlined, color: scheme.primary),
            const SizedBox(width: 10),
            Text('Filtrer', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            if (selected != null)
              TextButton(
                onPressed: () => onSelected(null),
                child: const Text('Reset'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _FilterChip(
                label: 'Tous',
                selected: selected == null,
                onTap: () => onSelected(null),
              ),
              const SizedBox(width: 10),
              for (final c in categories) ...[
                _FilterChip(
                  label: c,
                  selected: selected == c,
                  onTap: () => onSelected(selected == c ? null : c),
                ),
                const SizedBox(width: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected ? scheme.primary : scheme.surface;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    final border = selected
        ? scheme.primary.withValues(alpha: 0.6)
        : scheme.onSurface.withValues(alpha: 0.12);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w800,
              ),
        ),
      ),
    );
  }
}

List<_Challenge> _challengeSeed() {
  return const [
    _Challenge(
      id: 'no-standby-7d',
      title: '7 jours sans veille',
      description: 'Éteins complètement TV/console et multiprises chaque soir.',
      durationLabel: '7 jours',
      category: 'Énergie',
      difficulty: 'Facile',
      impactLabel: '~10–25 kWh/mois',
      icon: Icons.power_settings_new,
    ),
    _Challenge(
      id: 'shower-5min',
      title: 'Douche 5 minutes',
      description: 'Réduis la durée de douche et garde une température stable.',
      durationLabel: '14 jours',
      category: 'Eau',
      difficulty: 'Moyen',
      impactLabel: '~200–400 L/sem',
      icon: Icons.shower_outlined,
    ),
    _Challenge(
      id: 'heat-minus-1c',
      title: 'Chauffage -1°C',
      description: 'Baisse le thermostat et mets un pull en soirée.',
      durationLabel: '10 jours',
      category: 'Chauffage',
      difficulty: 'Moyen',
      impactLabel: '~5–8% énergie',
      icon: Icons.thermostat_outlined,
    ),
    _Challenge(
      id: 'cold-laundry',
      title: 'Lessive à froid',
      description: 'Passe à 30°C (ou froid) et remplis la machine au max.',
      durationLabel: '8 lavages',
      category: 'Énergie',
      difficulty: 'Facile',
      impactLabel: '~15–30%/cycle',
      icon: Icons.local_laundry_service_outlined,
    ),
    _Challenge(
      id: 'eco-cooking',
      title: 'Cuisine éco',
      description: 'Couvercle + feu adapté + cuisson groupée sur 3 jours.',
      durationLabel: '7 jours',
      category: 'Cuisine',
      difficulty: 'Facile',
      impactLabel: '~5–15 kWh/mois',
      icon: Icons.soup_kitchen_outlined,
    ),
    _Challenge(
      id: 'lights-no-waste',
      title: 'Zéro gaspillage lumière',
      description: 'Une pièce = une lumière. Utilise la lumière naturelle.',
      durationLabel: '7 jours',
      category: 'Énergie',
      difficulty: 'Facile',
      impactLabel: '~5–12 kWh/mois',
      icon: Icons.lightbulb_outline,
    ),
    _Challenge(
      id: 'eco-modes',
      title: 'Mode éco sur appareils',
      description: 'Active les modes éco sur lave-vaisselle/linge.',
      durationLabel: '1 semaine',
      category: 'Énergie',
      difficulty: 'Facile',
      impactLabel: '~5–10%',
      icon: Icons.eco_outlined,
    ),
    _Challenge(
      id: 'no-preheat',
      title: 'Stop au préchauffage inutile',
      description: 'Sauf recettes spécifiques, évite de préchauffer le four.',
      durationLabel: '10 usages',
      category: 'Cuisine',
      difficulty: 'Facile',
      impactLabel: '~1–2 kWh/usage',
      icon: Icons.local_pizza_outlined,
    ),
    _Challenge(
      id: 'fridge-4c',
      title: 'Frigo à la bonne température',
      description: 'Régle à 4°C et dégivre si besoin pour mieux consommer.',
      durationLabel: '1 fois',
      category: 'Maison',
      difficulty: 'Facile',
      impactLabel: '~5–10%',
      icon: Icons.kitchen_outlined,
    ),
    _Challenge(
      id: 'less-waste-14d',
      title: 'Réduction déchets',
      description: 'Planifie tes repas et limite les achats emballés.',
      durationLabel: '14 jours',
      category: 'Déchets',
      difficulty: 'Moyen',
      impactLabel: 'Moins de CO₂',
      icon: Icons.delete_outline,
    ),
    _Challenge(
      id: 'walk-bike-3x',
      title: 'Marche / vélo 3x',
      description: 'Remplace 3 trajets courts par marche ou vélo.',
      durationLabel: '1 semaine',
      category: 'Mobilité',
      difficulty: 'Moyen',
      impactLabel: 'Moins de CO₂',
      icon: Icons.directions_bike_outlined,
    ),
    _Challenge(
      id: 'water-off',
      title: 'Eau: fermer le robinet',
      description: 'Brossage dents + vaisselle: coupe l’eau quand possible.',
      durationLabel: '7 jours',
      category: 'Eau',
      difficulty: 'Facile',
      impactLabel: '~50–120 L/sem',
      icon: Icons.water_drop_outlined,
    ),
  ];
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.challenge});

  final _Challenge challenge;

  Color _categoryColor(String category) {
    final c = category.toLowerCase();
    if (c.contains('eau')) return const Color(0xFF60A5FA);
    if (c.contains('chauff')) return const Color(0xFFF97316);
    if (c.contains('déchet') || c.contains('dechet')) return const Color(0xFF8B5CF6);
    if (c.contains('mobil')) return const Color(0xFF10B981);
    if (c.contains('cuis')) return const Color(0xFFF59E0B);
    return const Color(0xFF22C55E);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final catColor = _categoryColor(challenge.category);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: catColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(challenge.icon, color: catColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          challenge.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _Chip(
                              text: challenge.category,
                              color: catColor,
                            ),
                            _Chip(
                              text: challenge.durationLabel,
                              color: scheme.primary,
                            ),
                            _Chip(
                              text: challenge.difficulty,
                              color: const Color(0xFF64748B),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _StartButton(challenge: challenge),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                challenge.description,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.insights_outlined, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Impact: ${challenge.impactLabel}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.75),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartButton extends ConsumerWidget {
  const _StartButton({required this.challenge});
  final _Challenge challenge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Delegate start to the nearest state above.
    final state = context.findAncestorStateOfType<_ChallengesScreenState>();
    return FilledButton(
      onPressed: state == null ? null : () => state._startChallenge(challenge),
      child: const Text('Démarrer'),
    );
  }
}

class _ChallengeStart {
  const _ChallengeStart({
    required this.challengeId,
    required this.title,
    required this.startedAt,
  });

  final String challengeId;
  final String title;
  final DateTime startedAt;

  Map<String, dynamic> toJson() => {
        'challengeId': challengeId,
        'title': title,
        'startedAt': startedAt.toIso8601String(),
      };

  static _ChallengeStart? fromJson(dynamic v) {
    if (v is! Map) return null;
    final m = v.map((k, v) => MapEntry(k.toString(), v));
    final id = (m['challengeId'] ?? '').toString();
    final title = (m['title'] ?? '').toString();
    final startedAtRaw = (m['startedAt'] ?? '').toString();
    final d = DateTime.tryParse(startedAtRaw);
    if (id.isEmpty || title.isEmpty || d == null) return null;
    return _ChallengeStart(challengeId: id, title: title, startedAt: d);
  }
}

class _StartedChallengesCard extends StatelessWidget {
  const _StartedChallengesCard({required this.starts});

  final List<_ChallengeStart> starts;

  List<String> _lastWeekKeys(int count) {
    final now = DateTime.now();
    // Start from this week and go backwards.
    return List.generate(count, (i) {
      final d = now.subtract(Duration(days: 7 * (count - 1 - i)));
      return WeekKey.fromDate(d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final keys = _lastWeekKeys(8);
    final counts = <String, int>{for (final k in keys) k: 0};

    for (final s in starts) {
      final k = WeekKey.fromDate(s.startedAt);
      if (counts.containsKey(k)) counts[k] = (counts[k] ?? 0) + 1;
    }

    final maxV = counts.values.isEmpty ? 1 : counts.values.reduce(math.max);
    final bars = <BarChartGroupData>[];
    for (var i = 0; i < keys.length; i++) {
      final v = (counts[keys[i]] ?? 0).toDouble();
      bars.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: v,
              width: 14,
              borderRadius: BorderRadius.circular(8),
              color: scheme.primary,
              backDrawRodData: BackgroundBarChartRodData(
                show: true,
                toY: maxV.toDouble(),
                color: scheme.onSurface.withValues(alpha: 0.06),
              ),
            ),
          ],
        ),
      );
    }

    final recent = [...starts]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${starts.length} lancé(s)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const Spacer(),
                Text(
                  '8 dernières semaines',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.65),
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 170,
              child: BarChart(
                BarChartData(
                  maxY: maxV.toDouble(),
                  minY: 0,
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (group) => scheme.surface,
                      tooltipBorder: BorderSide(
                        color: scheme.onSurface.withValues(alpha: 0.12),
                      ),
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final k = keys[group.x.toInt()];
                        final w = k.split('-W').last;
                        return BarTooltipItem(
                          'Semaine W$w\n',
                          TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w900,
                          ),
                          children: [
                            TextSpan(
                              text: '${rod.toY.toInt()} challenge(s)',
                              style: TextStyle(
                                color:
                                    scheme.onSurface.withValues(alpha: 0.8),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  gridData: FlGridData(
                    show: true,
                    horizontalInterval: 1,
                    getDrawingHorizontalLine: (v) => FlLine(
                      color: scheme.onSurface.withValues(alpha: 0.08),
                      strokeWidth: 1,
                    ),
                    drawVerticalLine: false,
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: 1,
                        getTitlesWidget: (v, meta) => Text(
                          v.toInt().toString(),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color:
                                    scheme.onSurface.withValues(alpha: 0.55),
                              ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        getTitlesWidget: (v, meta) {
                          final i = v.round();
                          if (i < 0 || i >= keys.length) return const SizedBox.shrink();
                          // Show Wxx
                          final k = keys[i];
                          final w = k.split('-W').last;
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'W$w',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: bars,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (starts.isEmpty)
              Text(
                'Aucun challenge lancé pour le moment. Clique sur “Démarrer” pour commencer.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.7),
                    ),
              )
            else ...[
              Text(
                'Derniers lancés',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              for (final s in recent.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.title,
                          style: Theme.of(context).textTheme.bodyMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${s.startedAt.day.toString().padLeft(2, '0')}/${s.startedAt.month.toString().padLeft(2, '0')}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color:
                                  scheme.onSurface.withValues(alpha: 0.65),
                            ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}
