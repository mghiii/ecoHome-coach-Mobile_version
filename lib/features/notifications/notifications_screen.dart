import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  late Future<List<Map<String, dynamic>>> _future = _load();
  bool _loading = false;

  Map<String, dynamic> _asMap(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.map((k, v) => MapEntry(k.toString(), v));
    if (v is String) {
      final s = v.trim();
      if (s.startsWith('{') || s.startsWith('[')) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is Map<String, dynamic>) return decoded;
          if (decoded is Map) {
            return decoded.map((k, v) => MapEntry(k.toString(), v));
          }
        } catch (_) {}
      }
    }
    return const {};
  }

  List<Map<String, dynamic>> _extractAlerts(Map<String, dynamic> res) {
    final direct = res['alerts'];
    if (direct is List) {
      return direct.map(_asMap).where((m) => m.isNotEmpty).toList();
    }
    final nested = res['data'] ?? res['result'] ?? res['output'];
    final nestedMap = _asMap(nested);
    final a = nestedMap['alerts'];
    if (a is List) {
      return a.map(_asMap).where((m) => m.isNotEmpty).toList();
    }
    return const [];
  }

  Color _priorityColor(String p, ColorScheme scheme) {
    final pr = p.toLowerCase();
    if (pr.contains('high') || pr.contains('haute')) {
      return const Color(0xFFEF4444);
    }
    if (pr.contains('medium') || pr.contains('moy')) {
      return const Color(0xFFF59E0B);
    }
    if (pr.contains('low') || pr.contains('basse')) {
      return const Color(0xFF22C55E);
    }
    return scheme.primary;
  }

  IconData _categoryIcon(String c) {
    final cat = c.toLowerCase();
    if (cat.contains('weather') || cat.contains('meteo')) {
      return Icons.wb_sunny_outlined;
    }
    if (cat.contains('energy') || cat.contains('energie')) {
      return Icons.bolt_outlined;
    }
    if (cat.contains('water') || cat.contains('eau')) {
      return Icons.water_drop_outlined;
    }
    if (cat.contains('savings') || cat.contains('eco')) {
      return Icons.savings_outlined;
    }
    return Icons.notifications_active_outlined;
  }

  Future<void> _showAlertsSheet(List<Map<String, dynamic>> alerts) async {
    final scheme = Theme.of(context).colorScheme;
    final outerContext = context;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: scheme.surface,
      builder: (context) {
        return SafeArea(
          top: false,
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            minChildSize: 0.45,
            maxChildSize: 0.95,
            builder: (context, scrollCtrl) {
              return ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.auto_awesome, color: scheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Alertes IA générées',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              '${alerts.length} alerte(s)',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.65,
                                    ),
                                  ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (alerts.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Aucune alerte disponible.'),
                      ),
                    )
                  else
                    ...alerts.map((a) {
                      final title = (a['title'] ?? 'Alerte').toString();
                      final message = (a['message'] ?? a['body'] ?? '')
                          .toString();
                      final priority = (a['priority'] ?? '').toString();
                      final category = (a['category'] ?? '').toString();
                      final actionable = a['actionable'] == true;
                      final actionText =
                          (a['action_text'] ?? a['actionText'] ?? '')
                              .toString();
                      final pc = _priorityColor(priority, scheme);

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: pc.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      _categoryIcon(category),
                                      color: pc,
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
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                        if (category.isNotEmpty ||
                                            priority.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              if (category.isNotEmpty)
                                                _Chip(
                                                  text: category,
                                                  color: scheme.primary,
                                                ),
                                              if (priority.isNotEmpty)
                                                _Chip(
                                                  text: priority,
                                                  color: pc,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (message.trim().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Text(message),
                              ],
                              if (actionable &&
                                  actionText.trim().isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.icon(
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      ScaffoldMessenger.of(
                                        outerContext,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text('À faire: $actionText'),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.bolt),
                                    label: Text(actionText),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('OK'),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return [];
    final client = ref.read(supabaseClientProvider);
    final rows = await client
        .from('notifications')
        .select('*')
        .or('user_id.eq.${user.id},id.eq.${user.id}')
        .order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> _generateAiAlerts() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final res = await edge.invokeJson('ai-smart-notifications');
      if (!mounted) return;
      final alerts = _extractAlerts(res);
      await _showAlertsSheet(alerts);
      setState(() {
        _future = _load();
      });
    } on FunctionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur IA: $e')));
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
    return FutureBuilder(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Erreur: ${snapshot.error}'));
        }
        final items = snapshot.data ?? const <Map<String, dynamic>>[];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.auto_awesome),
                title: const Text('Générer des alertes IA'),
                subtitle: const Text(
                  'Basé sur ton profil + consommations + anomalies.',
                ),
                trailing: FilledButton(
                  onPressed: _loading ? null : _generateAiAlerts,
                  child: Text(_loading ? '…' : 'Générer'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text("Aucune notification pour l'instant."),
                ),
              )
            else
              ...items.map((n) {
                final title = (n['title'] ?? n['type'] ?? 'Notification')
                    .toString();
                final body = (n['body'] ?? n['message'] ?? '').toString();
                final createdAt = (n['created_at'] ?? '').toString();
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.notifications),
                    title: Text(title),
                    subtitle: Text(
                      [body, createdAt].where((x) => x.isNotEmpty).join('\n'),
                    ),
                  ),
                );
              }),
          ],
        );
      },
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
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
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
