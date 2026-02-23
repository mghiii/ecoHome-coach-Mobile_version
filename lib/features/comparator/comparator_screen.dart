import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class ComparatorScreen extends ConsumerStatefulWidget {
  const ComparatorScreen({super.key});

  @override
  ConsumerState<ComparatorScreen> createState() => _ComparatorScreenState();
}

class _ComparatorScreenState extends ConsumerState<ComparatorScreen> {
  bool _loading = false;
  Map<String, dynamic>? _result;

  dynamic _maybeJsonDecode(dynamic v) {
    if (v is! String) return v;
    final s = v.trim();
    if (s.isEmpty) return v;
    if (!(s.startsWith('{') || s.startsWith('['))) return v;
    try {
      return jsonDecode(s);
    } catch (_) {
      return v;
    }
  }

  Map<String, dynamic> _asMap(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.map((k, v) => MapEntry(k.toString(), v));
    final decoded = _maybeJsonDecode(v);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.map((k, v) => MapEntry(k.toString(), v));
    return const {};
  }

  List<Map<String, dynamic>> _asListOfMaps(dynamic v) {
    final decoded = _maybeJsonDecode(v);
    if (decoded is List) {
      return decoded.map(_asMap).where((m) => m.isNotEmpty).toList();
    }
    return const [];
  }

  Map<String, dynamic> _extractPayload(Map<String, dynamic> res) {
    // Edge functions might return {data: {...}} or {data: "json-string"}.
    final direct = _asMap(res);
    final nested = direct['data'] ?? direct['result'] ?? direct['response'] ?? direct['output'];
    final nestedMap = _asMap(nested);
    return nestedMap.isNotEmpty ? nestedMap : direct;
  }

  Future<void> _run() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final res = await edge.invokeJson('ai-housing-comparator');
      final payload = _extractPayload(res);
      setState(() => _result = payload);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _HeroHeader(
          title: 'Comparateur IA',
          subtitle: 'Comparer ton logement à des profils similaires.',
          trailing: FilledButton.icon(
            onPressed: _loading ? null : _run,
            icon: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.compare_arrows),
            label: Text(_loading ? '…' : 'Comparer'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            children: [
              if (_result == null)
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
                          child: Icon(Icons.insights, color: scheme.primary),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Clique sur “Comparer” pour obtenir ton score, ton rang, et des recommandations prioritaires.',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                _ScoreComparisonCard(payload: _result!),
                const SizedBox(height: 12),
                _SummaryCard(payload: _result!),
                const SizedBox(height: 12),
                _RecommendationsCard(
                  recommendations: _asListOfMaps(_result!['recommendations']),
                ),
                const SizedBox(height: 12),
                _CategoriesCard(categories: _result!['categories']),
              ],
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 360;
            return isNarrow
                ? Column(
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
                      const SizedBox(height: 12),
                      trailing,
                    ],
                  )
                : Row(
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
                  );
          },
        ),
      ),
    );
  }
}

class _ScoreComparisonCard extends StatelessWidget {
  const _ScoreComparisonCard({required this.payload});

  final Map<String, dynamic> payload;

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  Color _scoreColor(int s) {
    if (s >= 75) return const Color(0xFF22C55E);
    if (s >= 45) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final your = _asInt(payload['your_score']) ?? 0;
    final best = _asInt(payload['best_score']) ?? 0;
    final average = _asInt(payload['average_score']);
    final rank = (payload['rank'] ?? '').toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.leaderboard, color: scheme.primary),
                ),
                const SizedBox(width: 12),
                Text(
                  'Résultat',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            if (rank.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
                ),
                child: Text(
                  rank,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 340;
                if (isNarrow) {
                  return Column(
                    children: [
                      _ScoreRing(label: 'Ton score', score: your, color: _scoreColor(your)),
                      const SizedBox(height: 10),
                      _ScoreRing(label: 'Meilleur', score: best, color: _scoreColor(best)),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(
                      child: _ScoreRing(
                        label: 'Ton score',
                        score: your,
                        color: _scoreColor(your),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ScoreRing(
                        label: 'Meilleur',
                        score: best,
                        color: _scoreColor(best),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (average != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.insights_outlined, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Moyenne profils similaires: $average/100',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.75),
                            fontWeight: FontWeight.w700,
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing({
    required this.label,
    required this.score,
    required this.color,
  });

  final String label;
  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = score.clamp(0, 100);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: 1,
                  strokeWidth: 8,
                  color: scheme.onSurface.withValues(alpha: 0.08),
                ),
                CircularProgressIndicator(
                  value: s / 100,
                  strokeWidth: 8,
                  color: color,
                  strokeCap: StrokeCap.round,
                ),
                Text(
                  '$s',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '/100',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.payload});

  final Map<String, dynamic> payload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final summary = (payload['summary'] ?? payload['analysis'] ?? '').toString().trim();
    if (summary.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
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
              child: Icon(Icons.article_outlined, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Résumé', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(summary),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecommendationsCard extends StatelessWidget {
  const _RecommendationsCard({required this.recommendations});

  final List<Map<String, dynamic>> recommendations;

  Color _priorityColor(String p) {
    final pr = p.toLowerCase();
    if (pr.contains('haut') || pr.contains('high')) return const Color(0xFFEF4444);
    if (pr.contains('moy') || pr.contains('medium')) return const Color(0xFFF59E0B);
    if (pr.contains('bas') || pr.contains('low')) return const Color(0xFF22C55E);
    return const Color(0xFF64748B);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.auto_awesome, color: scheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Recommandations',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (recommendations.isEmpty)
              Text(
                'Aucune recommandation disponible pour le moment.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.7),
                    ),
              )
            else
              ...recommendations.map((r) {
                final title = (r['title'] ?? r['name'] ?? 'Action').toString();
                final priority = (r['priority'] ?? '').toString();
                final savings = (r['potential_savings'] ??
                        r['estimated_savings'] ??
                        r['savings'])
                    ?.toString();
                final pc = _priorityColor(priority);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: scheme.onSurface.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            if (priority.trim().isNotEmpty)
                              _Chip(text: priority, color: pc),
                          ],
                        ),
                        if (savings != null && savings.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.savings_outlined,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Économies: $savings',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurface
                                          .withValues(alpha: 0.75),
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _CategoriesCard extends StatelessWidget {
  const _CategoriesCard({required this.categories});

  final dynamic categories;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = categories is List ? categories : const [];
    if (list is! List || list.isEmpty) return const SizedBox.shrink();

    final chips = <Widget>[];
    for (final c in list) {
      final s = c.toString().trim();
      if (s.isEmpty) continue;
      chips.add(_Chip(text: s, color: scheme.primary));
    }
    if (chips.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.category_outlined, color: scheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Catégories',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: chips),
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
