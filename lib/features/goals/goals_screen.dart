import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/state/app_settings_controller.dart';
import '../../app/state/auth_controller.dart';

class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  late Future<_GoalsData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  String _storageKey(String? userId) => 'goals.targets.${userId ?? 'anon'}';

  Future<_GoalTargets> _loadTargets() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = ref.read(authControllerProvider).user?.id;
    final raw = prefs.getString(_storageKey(userId));
    final decoded = _GoalTargets.fromJsonString(raw);
    return decoded ??
        const _GoalTargets(
          costEur: 120,
          electricityKwh: 250,
          actions: 8,
        );
  }

  Future<void> _saveTargets(_GoalTargets t) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = ref.read(authControllerProvider).user?.id;
    await prefs.setString(_storageKey(userId), t.toJsonString());
  }

  Future<_GoalsData> _load() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    final targets = await _loadTargets();
    if (user == null) {
      return _GoalsData(
        targets: targets,
        progress: const _MonthlyProgress(costEur: null, kwh: null, actions: null),
      );
    }

    final client = ref.read(supabaseClientProvider);
    final month = DateTime(DateTime.now().year, DateTime.now().month, 1);

    final consumption = await _loadConsumptionForMonth(
      client: client,
      userId: user.id,
      month: month,
    );
    final actions = await _loadActionsForMonth(
      client: client,
      userId: user.id,
      month: month,
    );

    return _GoalsData(
      targets: targets,
      progress: _MonthlyProgress(
        costEur: consumption.costEur,
        kwh: consumption.kwh,
        actions: actions,
      ),
    );
  }

  Future<void> _editTargets(_GoalTargets current) async {
    final costCtrl = TextEditingController(text: current.costEur.toString());
    final kwhCtrl =
        TextEditingController(text: current.electricityKwh.toString());
    final actionsCtrl =
        TextEditingController(text: current.actions.toString());

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Modifier mes objectifs',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: costCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Objectif coût (€ / mois)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: kwhCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Objectif électricité (kWh / mois)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: actionsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Objectif actions (mois)',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text('Enregistrer'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (ok != true) return;

    final next = _GoalTargets(
      costEur: int.tryParse(costCtrl.text.trim()) ?? current.costEur,
      electricityKwh: int.tryParse(kwhCtrl.text.trim()) ?? current.electricityKwh,
      actions: int.tryParse(actionsCtrl.text.trim()) ?? current.actions,
    );
    await _saveTargets(next);
    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() => _future = _load());
          await _future;
        },
        child: FutureBuilder<_GoalsData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('Erreur: ${snapshot.error}'));
            }
            final data = snapshot.data ??
                _GoalsData(
                  targets: const _GoalTargets(costEur: 120, electricityKwh: 250, actions: 8),
                  progress: const _MonthlyProgress(costEur: null, kwh: null, actions: null),
                );

            final auth = ref.watch(authControllerProvider);
            final isSignedIn = auth.user != null;

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                _HeroHeader(
                  title: 'Objectifs',
                  subtitle: 'Garde le cap sur ton mois.',
                  trailing: IconButton(
                    onPressed: () => _editTargets(data.targets),
                    icon: const Icon(Icons.edit),
                    tooltip: 'Modifier',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isSignedIn)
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
                                  child: Icon(Icons.lock_outline, color: scheme.primary),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text(
                                    "Connecte-toi pour voir ta progression automatique (consommation + actions).",
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      _GoalCard(
                        icon: Icons.euro,
                        title: 'Budget mensuel',
                        unit: '€',
                        current: data.progress.costEur,
                        target: data.targets.costEur.toDouble(),
                        color: const Color(0xFF8B5CF6),
                      ),
                      const SizedBox(height: 12),
                      _GoalCard(
                        icon: Icons.bolt_outlined,
                        title: 'Électricité',
                        unit: 'kWh',
                        current: data.progress.kwh,
                        target: data.targets.electricityKwh.toDouble(),
                        color: const Color(0xFF60A5FA),
                      ),
                      const SizedBox(height: 12),
                      _GoalCard(
                        icon: Icons.check_circle_outline,
                        title: 'Actions',
                        unit: '',
                        current: data.progress.actions?.toDouble(),
                        target: data.targets.actions.toDouble(),
                        color: const Color(0xFF22C55E),
                      ),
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
                                child: Icon(Icons.lightbulb_outline, color: scheme.primary),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Astuce: ajoute tes consommations chaque mois et valide des actions pour une progression plus précise.',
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

class _GoalsData {
  _GoalsData({required this.targets, required this.progress});
  final _GoalTargets targets;
  final _MonthlyProgress progress;
}

class _MonthlyProgress {
  const _MonthlyProgress({required this.costEur, required this.kwh, required this.actions});
  final double? costEur;
  final double? kwh;
  final int? actions;
}

class _GoalTargets {
  const _GoalTargets({
    required this.costEur,
    required this.electricityKwh,
    required this.actions,
  });

  final int costEur;
  final int electricityKwh;
  final int actions;

  String toJsonString() {
    return '{"costEur":$costEur,"electricityKwh":$electricityKwh,"actions":$actions}';
  }

  static _GoalTargets? fromJsonString(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (!s.startsWith('{')) return null;
    try {
      // Minimal parser: avoid adding dart:convert import here.
      // Expect keys present as numbers.
      int? pick(String key) {
        final i = s.indexOf('"$key"');
        if (i < 0) return null;
        final colon = s.indexOf(':', i);
        if (colon < 0) return null;
        final end = s.indexOf(RegExp(r'[,\}]'), colon + 1);
        final part = (end < 0 ? s.substring(colon + 1) : s.substring(colon + 1, end))
            .trim()
            .replaceAll('"', '');
        return int.tryParse(part);
      }

      final cost = pick('costEur');
      final kwh = pick('electricityKwh');
      final actions = pick('actions');
      if (cost == null || kwh == null || actions == null) return null;
      return _GoalTargets(costEur: cost, electricityKwh: kwh, actions: actions);
    } catch (_) {
      return null;
    }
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

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.icon,
    required this.title,
    required this.unit,
    required this.current,
    required this.target,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String unit;
  final double? current;
  final double target;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cur = current;
    final ratio = (cur == null || target <= 0) ? null : (cur / target).clamp(0.0, 1.2);
    final displayCur = cur == null ? '—' : cur.toStringAsFixed(cur >= 100 ? 0 : 1);
    final displayTarget = target.toStringAsFixed(target >= 100 ? 0 : 1);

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
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(title, style: Theme.of(context).textTheme.titleMedium),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
                  ),
                  child: Text(
                    '$displayCur${unit.isEmpty ? '' : ' $unit'} / $displayTarget${unit.isEmpty ? '' : ' $unit'}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ratio == null ? 0 : ratio.clamp(0.0, 1.0),
                minHeight: 12,
                backgroundColor: scheme.onSurface.withValues(alpha: 0.06),
                color: color,
              ),
            ),
            if (ratio != null && ratio > 1.0) ...[
              const SizedBox(height: 10),
              Text(
                'Objectif dépassé ce mois-ci.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
            if (ratio == null) ...[
              const SizedBox(height: 10),
              Text(
                "Ajoute des données pour voir la progression automatiquement.",
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.65),
                    ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConsumptionMonth {
  const _ConsumptionMonth({required this.kwh, required this.costEur});
  final double? kwh;
  final double? costEur;
}

DateTime? _parseAnyDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  return DateTime.tryParse(v.toString());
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

double? _asDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

Future<_ConsumptionMonth> _loadConsumptionForMonth({
  required SupabaseClient client,
  required String userId,
  required DateTime month,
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
  List<Map<String, dynamic>> rows = const [];
  for (final col in orderCandidates) {
    try {
      final r = await client
          .from('consumptions')
          .select('*')
          .or('user_id.eq.$userId,id.eq.$userId')
          .order(col, ascending: true);
      rows = (r as List).cast<Map<String, dynamic>>();
      break;
    } on PostgrestException catch (e) {
      last = e;
      if (e.code == '42703') continue;
    }
  }
  if (rows.isEmpty) {
    if (last != null && last.code != '42703') throw last;
    try {
      final r = await client
          .from('consumptions')
          .select('*')
          .or('user_id.eq.$userId,id.eq.$userId');
      rows = (r as List).cast<Map<String, dynamic>>();
    } catch (_) {}
  }

  double? kwh;
  double? cost;
  for (final row in rows) {
    final m = _extractConsumptionMonth(row);
    if (m == null) continue;
    if (m.year == month.year && m.month == month.month) {
      kwh = _asDouble(row['electricity_kwh'] ?? row['electricity']);
      cost = _asDouble(row['cost_eur'] ?? row['cost']);
    }
  }
  return _ConsumptionMonth(kwh: kwh, costEur: cost);
}

Future<int?> _loadActionsForMonth({
  required SupabaseClient client,
  required String userId,
  required DateTime month,
}) async {
  final dateCandidates = <String>[
    'created_at',
    'completed_at',
    'done_at',
    'date',
  ];

  PostgrestException? last;
  for (final col in dateCandidates) {
    try {
      final rows = await client
          .from('user_actions')
          .select('id,$col')
          .eq('user_id', userId);
      final list = (rows as List).cast<Map<String, dynamic>>();
      var count = 0;
      for (final r in list) {
        final d = _parseAnyDate(r[col]) ?? _parseAnyDate(r['created_at']);
        if (d == null) continue;
        if (d.year == month.year && d.month == month.month) count++;
      }
      return count;
    } on PostgrestException catch (e) {
      last = e;
      if (e.code == '42703') continue;
    }
  }
  if (last != null && last.code != '42703') throw last;
  try {
    final rows = await client
        .from('user_actions')
        .select('id')
        .eq('user_id', userId);
    return (rows as List).length;
  } catch (_) {
    return null;
  }
}
