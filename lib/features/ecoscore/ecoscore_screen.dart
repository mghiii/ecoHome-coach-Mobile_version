import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/state/auth_controller.dart';

class EcoScoreScreen extends ConsumerStatefulWidget {
  const EcoScoreScreen({super.key});

  @override
  ConsumerState<EcoScoreScreen> createState() => _EcoScoreScreenState();
}

class _EcoScoreScreenState extends ConsumerState<EcoScoreScreen> {
  late Future<_EcoScoreData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_EcoScoreData> _load() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) {
      return const _EcoScoreData(
        score: null,
        series: <_ScorePoint>[],
        breakdown: _ScoreBreakdown(consumption: null, actions: null),
      );
    }

    final client = ref.read(supabaseClientProvider);
    final profileScore = await _loadProfileEcoScore(client: client, userId: user.id);
    final consumptionRows = await _loadConsumptions(client: client, userId: user.id);
    final actionMonths = await _loadActionMonths(client: client, userId: user.id);

    final months = _lastMonths(6);
    final monthKwh = <DateTime, double?>{
      for (final m in months) m: _findConsumptionKwhForMonth(consumptionRows, m),
    };
    final actionsCountByMonth = <DateTime, int>{
      for (final m in months) m: _countActionsInMonth(actionMonths, m),
    };

    final allKwh = monthKwh.values.whereType<double>().toList();
    final minKwh = allKwh.isEmpty ? null : allKwh.reduce(math.min);
    final maxKwh = allKwh.isEmpty ? null : allKwh.reduce(math.max);

    double? consumptionScoreForMonth(DateTime m) {
      final v = monthKwh[m];
      if (v == null) return null;
      if (minKwh == null || maxKwh == null) return null;
      if ((maxKwh - minKwh).abs() < 0.0001) return 70; // stable consumption
      final normalized = (maxKwh - v) / (maxKwh - minKwh); // lower kWh => higher score
      return (normalized * 100).clamp(0, 100);
    }

    double actionsScoreForMonth(DateTime m) {
      final count = actionsCountByMonth[m] ?? 0;
      return (count * 12).clamp(0, 100).toDouble();
    }

    final series = <_ScorePoint>[];
    for (final m in months) {
      final c = consumptionScoreForMonth(m);
      final a = actionsScoreForMonth(m);
      final score = c == null ? a : (0.65 * c + 0.35 * a);
      series.add(_ScorePoint(month: m, score: score.round()));
    }

    final latest = series.isEmpty ? null : series.last.score;
    final fallbackActionsScore =
        (actionMonths.length * 5).clamp(0, 100); // overall fallback
    final finalScore = profileScore ?? latest ?? fallbackActionsScore;

    final latestMonth = months.isEmpty ? null : months.last;
    final breakdown = latestMonth == null
        ? const _ScoreBreakdown(consumption: null, actions: null)
        : _ScoreBreakdown(
            consumption: consumptionScoreForMonth(latestMonth)?.round(),
            actions: actionsScoreForMonth(latestMonth).round(),
          );

    return _EcoScoreData(score: finalScore, series: series, breakdown: breakdown);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() {
            _future = _load();
          });
          await _future;
        },
        child: FutureBuilder<_EcoScoreData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('Erreur: ${snapshot.error}'));
            }
            final data = snapshot.data ??
                const _EcoScoreData(
                  score: null,
                  series: <_ScorePoint>[],
                  breakdown: _ScoreBreakdown(consumption: null, actions: null),
                );
            final score = data.score;

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                _HeroHeader(
                  title: 'EcoScore',
                  subtitle:
                      'Basé sur tes actions et ta consommation (quand disponible).',
                  trailing: IconButton(
                    onPressed: () {
                      setState(() {
                        _future = _load();
                      });
                    },
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Actualiser',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    children: [
                      _ScoreCard(score: score),
                      const SizedBox(height: 12),
                      _BreakdownCard(
                        consumption: data.breakdown.consumption,
                        actions: data.breakdown.actions,
                      ),
                      const SizedBox(height: 12),
                      _TrendCard(series: data.series),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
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
                              Expanded(
                                child: Text(
                                  'Astuce: complète des actions et ajoute tes consommations mensuelles pour améliorer le score et voir une courbe plus précise.',
                                  style: Theme.of(context).textTheme.bodySmall,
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
          },
        ),
      ),
    );
  }
}

class _EcoScoreData {
  const _EcoScoreData({
    required this.score,
    required this.series,
    required this.breakdown,
  });

  final int? score;
  final List<_ScorePoint> series;
  final _ScoreBreakdown breakdown;
}

class _ScorePoint {
  const _ScorePoint({required this.month, required this.score});
  final DateTime month;
  final int score;
}

class _ScoreBreakdown {
  const _ScoreBreakdown({required this.consumption, required this.actions});
  final int? consumption;
  final int? actions;
}

Future<int?> _loadProfileEcoScore({
  required SupabaseClient client,
  required String userId,
}) async {
  try {
    final row = await client
        .from('profiles')
        .select('eco_score')
        .eq('id', userId)
        .maybeSingle();
    final v = row?['eco_score'];
    if (v is int) return v;
    if (v is num) return v.toInt();
  } catch (_) {}
  return null;
}

List<DateTime> _lastMonths(int count) {
  final now = DateTime.now();
  final base = DateTime(now.year, now.month, 1);
  return List.generate(count, (i) {
    final m = DateTime(base.year, base.month - (count - 1 - i), 1);
    return DateTime(m.year, m.month, 1);
  });
}

DateTime? _parseAnyDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

DateTime? _extractConsumptionMonth(Map<String, dynamic> row) {
  const candidates = [
    'month',
    'date',
    'period',
    'period_start',
    'billing_month',
    'created_at',
  ];
  for (final k in candidates) {
    final d = _parseAnyDate(row[k]);
    if (d != null) return DateTime(d.year, d.month, 1);
  }
  return null;
}

double? _extractKwh(Map<String, dynamic> row) {
  final raw = row['electricity_kwh'] ?? row['electricity'];
  if (raw is num) return raw.toDouble();
  return double.tryParse(raw?.toString() ?? '');
}

double? _findConsumptionKwhForMonth(List<Map<String, dynamic>> rows, DateTime m) {
  for (final r in rows) {
    final dm = _extractConsumptionMonth(r);
    if (dm != null && dm.year == m.year && dm.month == m.month) {
      final v = _extractKwh(r);
      if (v != null) return v;
    }
  }
  return null;
}

Future<List<Map<String, dynamic>>> _loadConsumptions({
  required SupabaseClient client,
  required String userId,
}) async {
  final orderCandidates = <String>[
    'month',
    'date',
    'period',
    'period_start',
    'billing_month',
    'created_at',
  ];

  PostgrestException? last;
  for (final col in orderCandidates) {
    try {
      final rows = await client
          .from('consumptions')
          .select('*')
          .or('user_id.eq.$userId,id.eq.$userId')
          .order(col, ascending: true);
      return (rows as List).cast<Map<String, dynamic>>();
    } on PostgrestException catch (e) {
      last = e;
      if (e.code == '42703') continue; // undefined_column
    }
  }
  if (last != null && last.code != '42703') throw last;
  final rows = await client
      .from('consumptions')
      .select('*')
      .or('user_id.eq.$userId,id.eq.$userId');
  return (rows as List).cast<Map<String, dynamic>>();
}

Future<List<DateTime>> _loadActionMonths({
  required SupabaseClient client,
  required String userId,
}) async {
  final candidates = <String>[
    'created_at',
    'completed_at',
    'done_at',
    'date',
  ];

  PostgrestException? last;
  for (final c in candidates) {
    try {
      final rows = await client
          .from('user_actions')
          .select('id,$c')
          .eq('user_id', userId);
      final list = (rows as List).cast<Map<String, dynamic>>();
      final out = <DateTime>[];
      for (final r in list) {
        final d = _parseAnyDate(r[c]) ?? _parseAnyDate(r['created_at']);
        if (d == null) continue;
        out.add(DateTime(d.year, d.month, 1));
      }
      return out;
    } on PostgrestException catch (e) {
      last = e;
      if (e.code == '42703') continue;
    }
  }

  // Last resort: just count actions without dates.
  if (last != null && last.code != '42703') throw last;
  try {
    final rows = await client
        .from('user_actions')
        .select('id')
        .eq('user_id', userId);
    final count = (rows as List).length;
    final now = DateTime.now();
    final month = DateTime(now.year, now.month, 1);
    return List.generate(count, (_) => month);
  } catch (_) {
    return const [];
  }
}

int _countActionsInMonth(List<DateTime> months, DateTime m) {
  var c = 0;
  for (final d in months) {
    if (d.year == m.year && d.month == m.month) c++;
  }
  return c;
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

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.score});

  final int? score;

  Color _scoreColor(ColorScheme scheme, int s) {
    if (s >= 75) return const Color(0xFF22C55E);
    if (s >= 45) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }

  String _label(int s) {
    if (s >= 75) return 'Excellent';
    if (s >= 45) return 'Correct';
    return 'À améliorer';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = (score ?? 0).clamp(0, 100);
    final color = _scoreColor(scheme, s);

    int nextTarget(int score) {
      if (score < 45) return 45;
      if (score < 75) return 75;
      return 100;
    }

    final target = nextTarget(s);
    final progressToTarget = target == 0 ? 1.0 : (s / target).clamp(0.0, 1.0);
    final subtitle = score == null
        ? "On n'a pas assez de données pour un score exact."
        : 'Ton EcoScore se met à jour automatiquement.';

    Widget badge() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 8, color: color),
            const SizedBox(width: 8),
            Text(
              _label(s),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                scheme.primary.withValues(alpha: 0.10),
                scheme.surface,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final isVeryNarrow = w < 340;
                final isNarrow = w < 420;

                // Compact card: keep the circle visible without making the card too tall.
                final circleSize = (w * (isVeryNarrow ? 0.46 : (isNarrow ? 0.38 : 0.28)))
                    .clamp(150.0, isVeryNarrow ? 190.0 : 220.0);
                final stroke = (circleSize * 0.08).clamp(13.0, 20.0);

                Widget circle() {
                  return SizedBox(
                    width: circleSize,
                    height: circleSize,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: s / 100),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) {
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: 1,
                              strokeWidth: stroke,
                              color: scheme.onSurface.withValues(alpha: 0.08),
                            ),
                            CircularProgressIndicator(
                              value: v,
                              strokeWidth: stroke,
                              color: color,
                              strokeCap: StrokeCap.round,
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$s',
                                  style: Theme.of(context)
                                      .textTheme
                                      .displaySmall
                                      ?.copyWith(fontWeight: FontWeight.w900),
                                ),
                                Text(
                                  '/100',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: scheme.onSurface
                                            .withValues(alpha: 0.6),
                                      ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  );
                }

                Widget details(CrossAxisAlignment align) {
                  return Column(
                    crossAxisAlignment: align,
                    children: [
                      Text(
                        'Prochain palier: $target',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color:
                                  scheme.onSurface.withValues(alpha: 0.72),
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progressToTarget,
                          minHeight: 10,
                          backgroundColor:
                              scheme.onSurface.withValues(alpha: 0.08),
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        subtitle,
                        textAlign: isNarrow ? TextAlign.center : TextAlign.start,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color:
                                  scheme.onSurface.withValues(alpha: 0.70),
                            ),
                      ),
                    ],
                  );
                }

                final header = Row(
                  children: [
                    Text(
                      'Score global',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    badge(),
                  ],
                );

                if (isVeryNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      header,
                      const SizedBox(height: 12),
                      Center(child: circle()),
                      const SizedBox(height: 12),
                      details(CrossAxisAlignment.center),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    header,
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        circle(),
                        const SizedBox(width: 14),
                        Expanded(child: details(CrossAxisAlignment.start)),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.consumption, required this.actions});

  final int? consumption;
  final int? actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = consumption?.clamp(0, 100);
    final a = actions?.clamp(0, 100);
    final hasPie = c != null && a != null && (c + a) > 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.pie_chart_outline, color: scheme.primary),
                const SizedBox(width: 10),
                Text(
                  'Répartition (fonctionnalités)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (hasPie) ...[
              SizedBox(
                height: 160,
                child: Row(
                  children: [
                    SizedBox(
                      width: 160,
                      child: PieChart(
                        PieChartData(
                          centerSpaceRadius: 42,
                          sectionsSpace: 2,
                          sections: [
                            PieChartSectionData(
                              value: c.toDouble(),
                              color: const Color(0xFF60A5FA),
                              title: '',
                              radius: 46,
                            ),
                            PieChartSectionData(
                              value: a.toDouble(),
                              color: const Color(0xFF22C55E),
                              title: '',
                              radius: 46,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _LegendRow(
                            color: const Color(0xFF60A5FA),
                            label: 'Consommation',
                            value: '$c/100',
                          ),
                          const SizedBox(height: 10),
                          _LegendRow(
                            color: const Color(0xFF22C55E),
                            label: 'Actions',
                            value: '$a/100',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    icon: Icons.bolt_outlined,
                    title: 'Consommation',
                    value: c == null ? '—' : '$c/100',
                    subtitle:
                        c == null ? 'Ajoute tes consommations' : 'Basé sur kWh',
                    color: const Color(0xFF60A5FA),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.check_circle_outline,
                    title: 'Actions',
                    value: a == null ? '—' : '$a/100',
                    subtitle: a == null ? 'Aucune donnée' : 'Actions complétées',
                    color: const Color(0xFF22C55E),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface.withValues(alpha: 0.8),
              ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.65),
                ),
          ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.series});

  final List<_ScorePoint> series;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasData = series.isNotEmpty;

    final spots = <FlSpot>[];
    for (var i = 0; i < series.length; i++) {
      spots.add(FlSpot(i.toDouble(), series[i].score.toDouble()));
    }

    String bottomTitle(double v) {
      final i = v.round();
      if (i < 0 || i >= series.length) return '';
      final m = series[i].month;
      return DateFormat.MMM('fr').format(m);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.show_chart, color: scheme.primary),
                const SizedBox(width: 10),
                Text(
                  'Évolution (6 mois)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!hasData)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Pas assez de données pour afficher la courbe.'),
              )
            else
              SizedBox(
                height: 220,
                child: LineChart(
                  LineChartData(
                    minY: 0,
                    maxY: 100,
                    gridData: FlGridData(
                      show: true,
                      horizontalInterval: 20,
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
                          reservedSize: 34,
                          interval: 20,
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
                            if (series.length > 6) return const SizedBox.shrink();
                            if (v % 2 != 0) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                bottomTitle(v),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        color: scheme.primary,
                        barWidth: 3,
                        dotData: FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, index) =>
                              FlDotCirclePainter(
                            radius: 3.5,
                            color: scheme.primary,
                            strokeWidth: 2,
                            strokeColor: scheme.surface,
                          ),
                        ),
                        belowBarData: BarAreaData(
                          show: true,
                          color: scheme.primary.withValues(alpha: 0.14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
