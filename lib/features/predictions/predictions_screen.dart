import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class PredictionsScreen extends ConsumerStatefulWidget {
  const PredictionsScreen({super.key});

  @override
  ConsumerState<PredictionsScreen> createState() => _PredictionsScreenState();
}

class _PredictionsScreenState extends ConsumerState<PredictionsScreen> {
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

  List<Map<String, dynamic>> _extractPredictions(Map<String, dynamic> res) {
    final payload = _asMap(res['data'] ?? res['result'] ?? res) ?? res;
    final pred = payload['predictions'];
    if (pred is List) {
      return pred.map(_asMap).where((m) => m.isNotEmpty).toList();
    }
    return const [];
  }

  String? _extractSummary(Map<String, dynamic> res) {
    final payload = _asMap(res['data'] ?? res['result'] ?? res) ?? res;
    final s = payload['summary'];
    return s?.toString().trim();
  }

  Future<void> _run() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final res = await edge.invokeJson(
        'ai-energy-insights',
        body: {'mode': 'predictions'},
      );
      setState(() => _result = res);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final predictions = _result != null ? _extractPredictions(_result!) : const [];
    final summary = _result != null ? _extractSummary(_result!) : null;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _HeroHeader(
          title: 'Prédictions IA',
          subtitle: 'Tendances & prévisions basées sur ta consommation.',
          trailing: FilledButton.icon(
            onPressed: _loading ? null : _run,
            icon: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(_loading ? '…' : 'Analyser'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                            'Clique sur "Analyser" pour obtenir des prédictions de consommation (kWh) et de coût pour les prochains mois.',
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                if (predictions.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Aucune prédiction disponible. Ajoute des consommations pour améliorer les prévisions.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  )
                else ...[
                  _SectionTitle(
                    icon: Icons.calendar_month,
                    title: 'Prévisions mensuelles',
                    subtitle: 'kWh et coût estimés.',
                  ),
                  const SizedBox(height: 12),
                  ...predictions.map((p) => _PredictionCard(prediction: p)),
                  const SizedBox(height: 16),
                ],
                if (summary != null && summary.isNotEmpty) ...[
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
                            child: Icon(Icons.info_outline, color: scheme.primary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              summary,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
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
            const SizedBox(width: 12),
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

class _PredictionCard extends StatelessWidget {
  const _PredictionCard({required this.prediction});

  final Map<String, dynamic> prediction;

  Color _confidenceColor(String c) {
    final s = c.toLowerCase();
    if (s.contains('high') || s.contains('haute')) return const Color(0xFF22C55E);
    if (s.contains('medium') || s.contains('moy')) return const Color(0xFFF59E0B);
    return const Color(0xFF64748B);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final month = (prediction['month'] ?? '—').toString();
    final kwh = prediction['estimated_kwh'];
    final cost = prediction['estimated_cost'];
    final confidence = (prediction['confidence'] ?? '').toString();

    final kwhStr = kwh is num
        ? '${kwh.toStringAsFixed(kwh >= 100 ? 0 : 1)} kWh'
        : (kwh?.toString() ?? '—');
    final costStr = cost is num
        ? '${cost.toStringAsFixed(cost >= 100 ? 0 : 1)} €'
        : (cost?.toString() ?? '—');

    final confColor = _confidenceColor(confidence);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.trending_up, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      month,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _Pill(text: kwhStr, color: const Color(0xFF60A5FA)),
                        const SizedBox(width: 8),
                        _Pill(text: costStr, color: const Color(0xFF8B5CF6)),
                      ],
                    ),
                  ],
                ),
              ),
              if (confidence.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: confColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: confColor.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    confidence,
                    style: TextStyle(
                      color: confColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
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
