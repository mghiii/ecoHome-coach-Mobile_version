import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/state/auth_controller.dart';

class ConsumptionScreen extends ConsumerStatefulWidget {
  const ConsumptionScreen({super.key});

  @override
  ConsumerState<ConsumptionScreen> createState() => _ConsumptionScreenState();
}

class _ConsumptionScreenState extends ConsumerState<ConsumptionScreen> {
  late Future<List<Map<String, dynamic>>> _future = _load();

  bool _isMissingColumn(PostgrestException e) {
    if (e.code == '42703' || e.code == 'PGRST204') return true;
    final msg = e.message.toLowerCase();
    return msg.contains("could not find") && msg.contains("column");
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return [];
    final client = ref.read(supabaseClientProvider);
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
            .or('user_id.eq.${user.id},id.eq.${user.id}')
            .order(col, ascending: true);
        return (rows as List).cast<Map<String, dynamic>>();
      } on PostgrestException catch (e) {
        last = e;
        if (_isMissingColumn(e)) continue; // undefined_column / schema cache
      }
    }

    // Fallback: no ordering if we can't find a date column.
    if (last != null && !_isMissingColumn(last)) throw last;
    final rows = await client
        .from('consumptions')
        .select('*')
        .or('user_id.eq.${user.id},id.eq.${user.id}');
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> _add() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;

    DateTime month = DateTime(DateTime.now().year, DateTime.now().month, 1);
    final elecCtrl = TextEditingController();
    final gasCtrl = TextEditingController();
    final waterCtrl = TextEditingController();
    final costCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Ajouter une consommation'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mois'),
                  subtitle: Text(DateFormat.yMMMM('fr').format(month)),
                  trailing: const Icon(Icons.calendar_month),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020, 1, 1),
                      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
                      initialDate: month,
                    );
                    if (picked != null && context.mounted) {
                      month = DateTime(picked.year, picked.month, 1);
                      (context as Element).markNeedsBuild();
                    }
                  },
                ),
                TextField(
                  controller: elecCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Électricité (kWh)',
                  ),
                ),
                TextField(
                  controller: gasCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Gaz (kWh)'),
                ),
                TextField(
                  controller: waterCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Eau (L)'),
                ),
                TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Coût (€)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );

    if (ok != true) return;

    final elec = double.tryParse(elecCtrl.text.trim());
    final gas = double.tryParse(gasCtrl.text.trim());
    final water = double.tryParse(waterCtrl.text.trim());
    final cost = double.tryParse(costCtrl.text.trim());

    final client = ref.read(supabaseClientProvider);
    final dateValue = month.toIso8601String();
    final dateKeys = [
      'month',
      'date',
      'period',
      'period_start',
      'billing_month',
    ];
    final payloads = <Map<String, dynamic>>[
      for (final k in dateKeys)
        {
          'user_id': user.id,
          k: dateValue,
          if (elec != null) 'electricity_kwh': elec,
          if (gas != null) 'gas_kwh': gas,
          if (water != null) 'water_liters': water,
          if (cost != null) 'cost_eur': cost,
        },
      for (final k in dateKeys)
        {
          'user_id': user.id,
          k: dateValue,
          if (elec != null) 'electricity': elec,
          if (gas != null) 'gas': gas,
          if (water != null) 'water': water,
          if (cost != null) 'cost': cost,
        },
      // Fallback: if the table has no explicit period/month column,
      // rely on server defaults (created_at) and just store values.
      {
        'user_id': user.id,
        if (elec != null) 'electricity_kwh': elec,
        if (gas != null) 'gas_kwh': gas,
        if (water != null) 'water_liters': water,
        if (cost != null) 'cost_eur': cost,
      },
      {
        'user_id': user.id,
        if (elec != null) 'electricity': elec,
        if (gas != null) 'gas': gas,
        if (water != null) 'water': water,
        if (cost != null) 'cost': cost,
      },
    ];

    PostgrestException? last;
    for (final p in payloads) {
      try {
        // Prefer insert (works even without unique constraints).
        await client.from('consumptions').insert(p);
        setState(() {
          _future = _load();
        });
        return;
      } on PostgrestException catch (e) {
        last = e;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Erreur: ${last?.message ?? 'inconnue'}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _add,
        child: const Icon(Icons.add),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() => _future = _load());
          await _future;
        },
        child: FutureBuilder(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('Erreur: ${snapshot.error}'));
            }
            final rows = (snapshot.data ?? const <Map<String, dynamic>>[])
                .toList()
                .cast<Map<String, dynamic>>();

            final sorted = [...rows];
            sorted.sort((a, b) {
              final ad = _parseMonth(
                a['month'] ??
                    a['date'] ??
                    a['period'] ??
                    a['period_start'] ??
                    a['billing_month'] ??
                    a['created_at'],
              );
              final bd = _parseMonth(
                b['month'] ??
                    b['date'] ??
                    b['period'] ??
                    b['period_start'] ??
                    b['billing_month'] ??
                    b['created_at'],
              );
              if (ad == null && bd == null) return 0;
              if (ad == null) return -1;
              if (bd == null) return 1;
              return ad.compareTo(bd);
            });

            final now = DateTime.now();
            final nowMonth = DateTime(now.year, now.month, 1);
            Map<String, dynamic>? currentRow;
            for (final r in sorted.reversed) {
              final d = _parseMonth(
                r['month'] ??
                    r['date'] ??
                    r['period'] ??
                    r['period_start'] ??
                    r['billing_month'] ??
                    r['created_at'],
              );
              if (d != null &&
                  d.year == nowMonth.year &&
                  d.month == nowMonth.month) {
                currentRow = r;
                break;
              }
            }

            double? asDouble(dynamic v) {
              if (v == null) return null;
              if (v is num) return v.toDouble();
              return double.tryParse(v.toString());
            }

            final curKwh = asDouble(
              currentRow?['electricity_kwh'] ?? currentRow?['electricity'],
            );
            final curCost =
                asDouble(currentRow?['cost_eur'] ?? currentRow?['cost']);
            final curGas =
                asDouble(currentRow?['gas_kwh'] ?? currentRow?['gas']);
            final curWater =
                asDouble(currentRow?['water_liters'] ?? currentRow?['water']);

            final chartRows = sorted
                .where((r) {
                  final d = _parseMonth(
                    r['month'] ??
                        r['date'] ??
                        r['period'] ??
                        r['period_start'] ??
                        r['billing_month'] ??
                        r['created_at'],
                  );
                  final v = asDouble(r['electricity_kwh'] ?? r['electricity']);
                  return d != null && v != null;
                })
                .toList();

            final spots = <FlSpot>[];
            final labels = <String>[];
            for (var i = 0; i < chartRows.length; i++) {
              final r = chartRows[i];
              final d = _parseMonth(
                r['month'] ??
                    r['date'] ??
                    r['period'] ??
                    r['period_start'] ??
                    r['billing_month'] ??
                    r['created_at'],
              )!;
              final v = asDouble(r['electricity_kwh'] ?? r['electricity'])!;
              spots.add(FlSpot(i.toDouble(), v));
              labels.add(DateFormat.MMM('fr').format(d));
            }

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                _HeroHeader(
                  title: 'Consommation',
                  subtitle:
                      'Suis tes mois, visualise les tendances et réduis ton coût.',
                  trailing: IconButton(
                    onPressed: () => setState(() => _future = _load()),
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Actualiser',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionTitle(
                        icon: Icons.calendar_month,
                        title: 'Ce mois-ci',
                        subtitle: currentRow == null
                            ? 'Ajoute une consommation pour voir les métriques.'
                            : DateFormat.yMMMM('fr').format(nowMonth),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _KpiCard(
                            title: 'Électricité',
                            value: curKwh == null
                                ? '—'
                                : '${curKwh.toStringAsFixed(curKwh >= 100 ? 0 : 1)} kWh',
                            icon: Icons.bolt_outlined,
                            color: const Color(0xFF60A5FA),
                          ),
                          _KpiCard(
                            title: 'Coût',
                            value: curCost == null
                                ? '—'
                                : '${curCost.toStringAsFixed(curCost >= 100 ? 0 : 1)} €',
                            icon: Icons.euro,
                            color: const Color(0xFF8B5CF6),
                          ),
                          if (curGas != null)
                            _KpiCard(
                              title: 'Gaz',
                              value:
                                  '${curGas.toStringAsFixed(curGas >= 100 ? 0 : 1)} kWh',
                              icon: Icons.local_fire_department_outlined,
                              color: const Color(0xFFF97316),
                            ),
                          if (curWater != null)
                            _KpiCard(
                              title: 'Eau',
                              value:
                                  '${curWater.toStringAsFixed(curWater >= 100 ? 0 : 1)} L',
                              icon: Icons.water_drop_outlined,
                              color: const Color(0xFF22C55E),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _SectionTitle(
                        icon: Icons.show_chart,
                        title: 'Tendance',
                        subtitle: 'Électricité (kWh) — derniers mois.',
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: (spots.length >= 2)
                              ? SizedBox(
                                  height: 230,
                                  child: LineChart(
                                    LineChartData(
                                      minY: 0,
                                      gridData: FlGridData(
                                        show: true,
                                        drawVerticalLine: false,
                                        horizontalInterval: 50,
                                        getDrawingHorizontalLine: (v) => FlLine(
                                          color: scheme.onSurface
                                              .withValues(alpha: 0.08),
                                          strokeWidth: 1,
                                        ),
                                      ),
                                      borderData: FlBorderData(show: false),
                                      titlesData: FlTitlesData(
                                        topTitles: const AxisTitles(
                                          sideTitles:
                                              SideTitles(showTitles: false),
                                        ),
                                        rightTitles: const AxisTitles(
                                          sideTitles:
                                              SideTitles(showTitles: false),
                                        ),
                                        leftTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 38,
                                            getTitlesWidget: (v, meta) => Text(
                                              v.toInt().toString(),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: scheme.onSurface
                                                        .withValues(alpha: 0.55),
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
                                              if (i < 0 || i >= labels.length) {
                                                return const SizedBox.shrink();
                                              }
                                              if (labels.length > 6 && i % 2 != 0) {
                                                return const SizedBox.shrink();
                                              }
                                              return Padding(
                                                padding: const EdgeInsets.only(top: 8),
                                                child: Text(
                                                  labels[i],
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
                                            getDotPainter:
                                                (spot, percent, bar, index) =>
                                                    FlDotCirclePainter(
                                              radius: 3.5,
                                              color: scheme.primary,
                                              strokeWidth: 2,
                                              strokeColor: scheme.surface,
                                            ),
                                          ),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            color: scheme.primary
                                                .withValues(alpha: 0.14),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : Text(
                                  'Ajoute au moins 2 mois de consommation pour afficher le graphe.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: scheme.onSurface
                                            .withValues(alpha: 0.7),
                                      ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _SectionTitle(
                        icon: Icons.history,
                        title: 'Historique',
                        subtitle: sorted.isEmpty
                            ? 'Aucune consommation enregistrée.'
                            : 'Dernières entrées.',
                      ),
                      const SizedBox(height: 12),
                      if (sorted.isEmpty)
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
                                  child: Icon(Icons.add, color: scheme.primary),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text(
                                    'Aucune donnée. Clique sur + pour ajouter une consommation.',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...sorted.reversed.map((r) {
                          final monthRaw =
                              r['month'] ??
                              r['date'] ??
                              r['period'] ??
                              r['period_start'] ??
                              r['billing_month'] ??
                              r['created_at'];
                          final month = _parseMonth(monthRaw);
                          final title = month != null
                              ? DateFormat.yMMMM('fr').format(month)
                              : (monthRaw?.toString() ?? '—');
                          final elec = r['electricity_kwh'] ?? r['electricity'];
                          final gas = r['gas_kwh'] ?? r['gas'];
                          final water = r['water_liters'] ?? r['water'];
                          final cost = r['cost_eur'] ?? r['cost'];

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: scheme.primary
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(
                                        Icons.calendar_month,
                                        color: scheme.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall,
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              if (elec != null)
                                                _Pill(
                                                  text: 'Élec: $elec',
                                                  color: const Color(0xFF60A5FA),
                                                ),
                                              if (gas != null)
                                                _Pill(
                                                  text: 'Gaz: $gas',
                                                  color: const Color(0xFFF97316),
                                                ),
                                              if (water != null)
                                                _Pill(
                                                  text: 'Eau: $water',
                                                  color: const Color(0xFF22C55E),
                                                ),
                                              if (cost != null)
                                                _Pill(
                                                  text: 'Coût: $cost',
                                                  color: const Color(0xFF8B5CF6),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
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

  DateTime? _parseMonth(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    final s = raw.toString();
    return DateTime.tryParse(s);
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

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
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
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                'Objectif: à venir',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.55),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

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
