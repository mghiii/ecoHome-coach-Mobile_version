import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../app/services/weekly_tips_service.dart';
import '../../app/state/app_settings_controller.dart';
import '../../app/state/auth_controller.dart';
import '../../app/utils/week_key.dart';

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _loading = false;
  late Future<List<String>> _historyFuture = _loadHistory();

  String _historyKey(String? userId) => 'export.history.${userId ?? 'anon'}';

  Future<List<String>> _loadHistory() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final uid = ref.read(authControllerProvider).user?.id;
    return prefs.getStringList(_historyKey(uid)) ?? const <String>[];
  }

  Future<void> _pushHistory(String entry) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final uid = ref.read(authControllerProvider).user?.id;
    final key = _historyKey(uid);
    final cur = prefs.getStringList(key) ?? <String>[];
    final next = [entry, ...cur.where((e) => e != entry)].take(8).toList();
    await prefs.setStringList(key, next);
    if (!mounted) return;
    setState(() => _historyFuture = Future.value(next));
  }

  Future<void> _exportWeeklyPdf() async {
    if (_loading) return;
    final auth = ref.read(authControllerProvider);
    final uid = auth.user?.id;
    if (uid == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connecte-toi pour exporter un PDF.')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final settings = ref.read(appSettingsProvider);
      final client = ref.read(supabaseClientProvider);

      final service = WeeklyTipsService(client: client, prefs: prefs);
      final data = await service.getWeeklyTips(
        userId: uid,
        locale: settings.locale.languageCode,
        forceRefresh: false,
      );

      final tips = (data['tips'] is List) ? (data['tips'] as List) : const [];
      final title = (data['title'] ?? 'Conseils de la semaine').toString();
      final week = WeekKey.nowKey();

      final doc = pw.Document();
      doc.addPage(
        pw.MultiPage(
          build: (context) => [
            pw.Text('EcoHome Coach', style: pw.TextStyle(fontSize: 22)),
            pw.SizedBox(height: 6),
            pw.Text('$title — $week', style: pw.TextStyle(fontSize: 14)),
            pw.SizedBox(height: 14),
            if (tips.isEmpty)
              pw.Text(const JsonEncoder.withIndent('  ').convert(data))
            else ...[
              for (final t in tips)
                pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  margin: const pw.EdgeInsets.only(bottom: 8),
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(width: 1, color: const PdfColor(0.9, 0.9, 0.9)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        (t is Map ? (t['title'] ?? 'Conseil') : 'Conseil').toString(),
                        style: pw.TextStyle(fontSize: 13),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        (t is Map ? (t['description'] ?? t['text'] ?? '') : t.toString())
                            .toString(),
                        style: pw.TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );
      await Printing.layoutPdf(onLayout: (_) async => doc.save());
      await _pushHistory('PDF conseils — $week');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur export: $e')));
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
          title: 'Exporter',
          subtitle: 'Générer et partager des PDFs depuis le mobile.',
          trailing: IconButton(
            onPressed: _loading ? null : () => setState(() {}),
            icon: const Icon(Icons.more_vert),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.download, color: scheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Centre d’export',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'PDF, rapports et exports IA.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurface.withValues(alpha: 0.65),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _ExportTile(
                icon: Icons.picture_as_pdf,
                title: 'PDF — Conseils de la semaine (IA)',
                subtitle: 'Basé sur ton profil + consommations.',
                actionLabel: 'PDF',
                loading: _loading,
                onTap: _exportWeeklyPdf,
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<String>>(
                future: _historyFuture,
                builder: (context, snapshot) {
                  final items = snapshot.data ?? const <String>[];
                  if (items.isEmpty) return const SizedBox.shrink();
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
                                child: Icon(Icons.history, color: scheme.primary),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Historique',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final h in items.take(6))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: scheme.primary,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(h)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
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

class _ExportTile extends StatelessWidget {
  const _ExportTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.loading,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.65),
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: loading ? null : onTap,
              child: Text(loading ? '…' : actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
