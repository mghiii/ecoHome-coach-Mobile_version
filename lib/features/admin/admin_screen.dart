import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../app/data/user_role_repository.dart';
import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  bool _loading = false;
  Map<String, dynamic>? _insights;

  Future<bool> _isAdmin() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return false;
    final client = ref.read(supabaseClientProvider);
    final repo = UserRoleRepository(client);
    return repo.isAdmin(user.id);
  }

  Future<void> _loadInsights() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final res = await edge.invokeJson('ai-admin-insights');
      setState(() => _insights = res);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _downloadPdf() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final report = await edge.invokeJson('ai-admin-report');

      final doc = pw.Document();
      doc.addPage(
        pw.MultiPage(
          build: (context) => [
            pw.Text(
              'EcoHome Coach — Rapport mensuel',
              style: pw.TextStyle(fontSize: 20),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Généré automatiquement par IA.'),
            pw.SizedBox(height: 16),
            pw.Text(const JsonEncoder.withIndent('  ').convert(report)),
          ],
        ),
      );

      await Printing.layoutPdf(onLayout: (_) async => doc.save());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur PDF: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _isAdmin(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final isAdmin = snapshot.data == true;
        if (!isAdmin) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text("Accès réservé aux admins."),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.analytics),
                title: const Text('Insights IA plateforme'),
                subtitle: const Text(
                  'Statistiques globales + anomalies + recommandations.',
                ),
                trailing: FilledButton(
                  onPressed: _loading ? null : _loadInsights,
                  child: Text(_loading ? '…' : 'Charger'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.picture_as_pdf),
                title: const Text('Rapport PDF mensuel (IA)'),
                subtitle: const Text('Téléchargeable depuis mobile.'),
                trailing: FilledButton(
                  onPressed: _loading ? null : _downloadPdf,
                  child: Text(_loading ? '…' : 'Rapport PDF'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_insights != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    const JsonEncoder.withIndent('  ').convert(_insights),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
