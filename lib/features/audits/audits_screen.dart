import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/data/housing_profile_repository.dart';
import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class AuditsScreen extends ConsumerStatefulWidget {
  const AuditsScreen({super.key});

  @override
  ConsumerState<AuditsScreen> createState() => _AuditsScreenState();
}

class _AuditsScreenState extends ConsumerState<AuditsScreen> {
  late Future<List<Map<String, dynamic>>> _future = _load();
  bool _creating = false;

  static const int _minQuestions = 15;

  static const List<_AuditQuestion> _fallbackQuestions = [
    _AuditQuestion(
      id: 'isolation_murs',
      title: "Niveau d'isolation des murs",
      options: ['Faible', 'Moyenne', 'Bonne', 'Je ne sais pas'],
    ),
    _AuditQuestion(
      id: 'ventilation_logement',
      title: 'Aération du logement',
      options: ['Tous les jours', 'Quelques fois/semaine', 'Rarement'],
    ),
    _AuditQuestion(
      id: 'type_ampoules',
      title: 'Type d’ampoules',
      options: [
        'LED',
        'Ampoules basse consommation (fluo-compactes)',
        'Halogène/ancien',
        'Je ne sais pas',
      ],
    ),
    _AuditQuestion(
      id: 'utilisation_eau_chaude',
      title: 'Eau chaude',
      options: [
        'Chauffe-eau électrique (cumulus)',
        'Chaudière (gaz/fioul/bois) avec ballon',
        'Chauffe-eau thermodynamique',
        'Chauffe-eau solaire',
        'Production instantanée',
      ],
    ),
    _AuditQuestion(
      id: 'appareil_gros_electromenager',
      title: 'Gros électroménager',
      options: ['0 à 2 appareils', '3 à 4 appareils', '5+ appareils'],
    ),
  ];

  static const Map<String, String> _answerLabels = {
    'type_ampoules': 'Ampoules',
    'isolation_murs': 'Isolation des murs',
    'ventilation_logement': 'Aération / ventilation',
    'utilisation_eau_chaude': 'Eau chaude',
    'appareil_gros_electromenager': 'Gros électroménager',
    'chauffage': 'Chauffage',
    'hot_water': 'Eau chaude',
    'lighting': 'Éclairage',
    'standby': 'Veille',
    'ventilation': 'Aération',
  };

  Future<List<Map<String, dynamic>>> _load() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return [];
    final client = ref.read(supabaseClientProvider);
    final rows = await client
        .from('housing_audits')
        .select('*')
        .or('user_id.eq.${user.id},id.eq.${user.id}')
        .order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> _createAudit() async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final auth = ref.read(authControllerProvider);
      final user = auth.user;
      if (user == null) return;

      final client = ref.read(supabaseClientProvider);
      final housingRepo = HousingProfileRepository(client);
      final housingProfile = await housingRepo.getForUser(user.id);
      final previous = await _load();

      final edge = EdgeFunctionsService(client);
      final prevPayloads = previous
          .take(10)
          .map((r) => _extractPayload(r))
          .toList();

      // 1) Ask AI for dynamic questions based on profile + previous audits.
      final qRes = await edge.invokeJson(
        'ai-audit-questions',
        body: {
          'housingProfile': housingProfile ?? const <String, dynamic>{},
          'previousAudits': prevPayloads,
          'mode': 'questions',
          'questionCount': 20,
          'focusTopics': [
            'gaz',
            'chauffage',
            'eau chaude',
            'isolation',
            'ventilation',
            'appareils',
          ],
        },
      );

      final questions = _dedupeAndPersonalizeQuestions(
        incoming: _extractQuestions(qRes),
        previousAudits: prevPayloads,
      );

      // 2) Let user answer in a wizard popup (slides).
      final answers = await _runAuditWizard(
        title: 'Nouvelle étiquette',
        questions: questions.isNotEmpty ? questions : _fallbackQuestions,
      );

      if (answers == null) return; // cancelled

      // 3) Ask AI to generate recommendations/summary from answers.
      Map<String, dynamic> res;
      try {
        res = await edge.invokeJson(
          'ai-audit-questions',
          body: {
            'housingProfile': housingProfile ?? const <String, dynamic>{},
            'previousAudits': prevPayloads,
            'answers': answers,
            'mode': 'finalize',
          },
        );
      } catch (_) {
        res = <String, dynamic>{
          'label': 'Étiquette',
          'answers': answers,
          'ai_recommendations': const [],
        };
      }

      final recs = _extractRecommendations(res);
      final label = (res['label'] ?? res['name'] ?? 'Étiquette').toString();

      // Save audit best-effort (schema differs across projects).
      final payloads = <Map<String, dynamic>>[
        {
          'user_id': user.id,
          'label': label,
          'answers': answers,
          'ai_recommendations': recs,
        },
        {
          'user_id': user.id,
          'label': label,
          'answers': answers,
          'recommendations': recs,
        },
        {
          'user_id': user.id,
          'label': label,
          'responses': answers,
          'ai_recommendations': recs,
        },
        {
          'user_id': user.id,
          'label': label,
          'responses': answers,
          'recommendations': recs,
        },
        {'user_id': user.id, 'label': label},
      ];

      PostgrestException? last;
      for (final p in payloads) {
        try {
          await client.from('housing_audits').insert(p);
          last = null;
          break;
        } on PostgrestException catch (e) {
          last = e;
        }
      }
      if (last != null) throw last;

      if (!mounted) return;
      await _showAuditDetails(
        payload: {...res, 'answers': answers, 'ai_recommendations': recs},
        createdAt: DateTime.now(),
        auditId: null,
      );
      setState(() {
        _future = _load();
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur audit: ${e.message}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur audit: $e')));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Map<String, dynamic> _extractPayload(Map<String, dynamic> row) {
    final data = row['data'];
    if (data is Map<String, dynamic>) return {...row, ...data};
    if (data is Map) {
      final m = data.map((k, v) => MapEntry(k.toString(), v));
      return {...row, ...m};
    }

    final details = row['details'];
    if (details is Map<String, dynamic>) return {...row, ...details};
    if (details is Map) {
      final m = details.map((k, v) => MapEntry(k.toString(), v));
      return {...row, ...m};
    }

    return row;
  }

  dynamic _maybeJsonDecode(dynamic value) {
    if (value is! String) return value;
    final s = value.trim();
    if (s.isEmpty) return value;
    if (!(s.startsWith('{') || s.startsWith('['))) return value;
    try {
      return jsonDecode(s);
    } catch (_) {
      return value;
    }
  }

  Map<String, dynamic> _asMap(dynamic value) {
    final v = _maybeJsonDecode(value);
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.map((k, v) => MapEntry(k.toString(), v));
    return const {};
  }

  List<dynamic> _asList(dynamic value) {
    final v = _maybeJsonDecode(value);
    if (v is List) return v;
    return const [];
  }

  dynamic _pickFirst(Map<String, dynamic> payload, List<String> keys) {
    for (final k in keys) {
      if (payload.containsKey(k) && payload[k] != null) return payload[k];
    }
    final nested = payload['data'] ?? payload['result'] ?? payload['output'];
    if (nested is Map) {
      final m = nested.map((k, v) => MapEntry(k.toString(), v));
      for (final k in keys) {
        if (m.containsKey(k) && m[k] != null) return m[k];
      }
    }
    return null;
  }

  String _slug(String s) {
    final out = s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return out.isEmpty ? 'question' : out;
  }

  List<String> _optionsFromDynamic(dynamic raw) {
    final v = _maybeJsonDecode(raw);
    if (v is List) {
      return v
          .map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList();
    }
    if (v is String) {
      final s = v.trim();
      if (s.isEmpty) return const [];
      if (s.startsWith('[') && s.endsWith(']')) {
        final inner = s.substring(1, s.length - 1);
        return inner
            .split(RegExp(r'\s*,\s*'))
            .map((x) => x.trim())
            .where((x) => x.isNotEmpty)
            .toList();
      }
      if (s.contains('|')) {
        return s
            .split('|')
            .map((x) => x.trim())
            .where((x) => x.isNotEmpty)
            .toList();
      }
      if (s.contains('\n')) {
        return s
            .split('\n')
            .map((x) => x.replaceFirst(RegExp(r'^[\s•\-]+'), '').trim())
            .where((x) => x.isNotEmpty)
            .toList();
      }
    }
    return const [];
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    return DateTime.tryParse(raw.toString());
  }

  String _formatDate(DateTime date) {
    // Ex: 21 févr. 2026 • 21:20
    return '${DateFormat.yMMMd('fr').format(date)} • ${DateFormat.Hm('fr').format(date)}';
  }

  String _prettyKey(String key) {
    final mapped = _answerLabels[key];
    if (mapped != null) return mapped;
    return key.replaceAll('_', ' ').trim();
  }

  List<Map<String, dynamic>> _extractRecommendations(
    Map<String, dynamic> payload,
  ) {
    final raw = _pickFirst(payload, [
      'ai_recommendations',
      'aiRecommendations',
      'recommendations',
      'recs',
      'ai_recos',
    ]);
    final list = _asList(raw);
    if (list.isNotEmpty) {
      return list.map((e) {
        if (e is Map<String, dynamic>) return e;
        if (e is Map) return e.map((k, v) => MapEntry(k.toString(), v));
        return <String, dynamic>{'title': e.toString()};
      }).toList();
    }
    return const [];
  }

  Map<String, dynamic> _extractAnswers(Map<String, dynamic> payload) {
    final raw = _pickFirst(payload, [
      'answers',
      'responses',
      'audit_answers',
      'auditAnswers',
    ]);
    final map = _asMap(raw);
    if (map.isNotEmpty) return map;

    // Some edge functions return "questions" (list), not answers.
    final qRaw = _pickFirst(payload, [
      'questions',
      'audit_questions',
      'auditQuestions',
    ]);
    final list = _asList(qRaw);
    if (list.isNotEmpty) {
      final m = <String, dynamic>{};
      for (var i = 0; i < list.length; i++) {
        final q = list[i];
        if (q is Map) {
          final qm = q.map((k, v) => MapEntry(k.toString(), v));
          final title = (qm['title'] ?? qm['question'] ?? 'Question ${i + 1}')
              .toString();
          m[title] = (qm['hint'] ?? qm['options'] ?? '').toString();
        } else {
          m['Question ${i + 1}'] = q.toString();
        }
      }
      return m;
    }

    return const {};
  }

  List<_AuditQuestion> _extractQuestions(Map<String, dynamic> payload) {
    final raw = _pickFirst(payload, [
      'questions',
      'audit_questions',
      'auditQuestions',
      'items',
    ]);
    final list = _asList(raw);
    if (list.isEmpty) return const [];

    return list.map((q) {
      if (q is Map) {
        final qm = q.map((k, v) => MapEntry(k.toString(), v));
        final title =
            (qm['title'] ??
                    qm['question'] ??
                    qm['text'] ??
                    qm['prompt'] ??
                    qm['label'] ??
                    qm['content'] ??
                    'Question')
                .toString()
                .trim();
        final id = (qm['id'] ?? qm['key'] ?? qm['field'] ?? qm['name'] ?? '')
            .toString()
            .trim();
        final options = <String>{
          ..._optionsFromDynamic(qm['options']),
          ..._optionsFromDynamic(qm['choices']),
          ..._optionsFromDynamic(qm['values']),
          ..._optionsFromDynamic(qm['answers']),
        }.toList();
        return _AuditQuestion(
          id: id.isEmpty ? _slug(title) : id,
          title: title.isEmpty ? 'Question' : title,
          options: options.isNotEmpty ? options : const ['Oui', 'Non'],
        );
      }
      return _AuditQuestion(
        id: 'question',
        title: q.toString(),
        options: const ['Oui', 'Non'],
      );
    }).toList();
  }

  List<_AuditQuestion> _dedupeAndPersonalizeQuestions({
    required List<_AuditQuestion> incoming,
    required List<Map<String, dynamic>> previousAudits,
  }) {
    final answeredKeys = <String>{};
    for (final a in previousAudits) {
      answeredKeys.addAll(_extractAnswers(a).keys);
    }

    final filtered = incoming
        .where((q) => q.title.trim().isNotEmpty)
        .where((q) => !answeredKeys.contains(q.id))
        .toList();

    final out = <_AuditQuestion>[...filtered];
    _maybeAddFollowUp(out, answeredKeys, previousAudits);

    for (final q in _fallbackQuestions) {
      if (out.length >= _minQuestions) break;
      if (answeredKeys.contains(q.id)) continue;
      if (out.any((e) => e.id == q.id)) continue;
      out.add(q);
    }

    if (out.isEmpty) return _fallbackQuestions;
    return out.take(15).toList();
  }

  void _maybeAddFollowUp(
    List<_AuditQuestion> out,
    Set<String> answeredKeys,
    List<Map<String, dynamic>> previousAudits,
  ) {
    Map<String, dynamic> latestAnswers = const {};
    if (previousAudits.isNotEmpty) {
      latestAnswers = _extractAnswers(previousAudits.first);
    }

    void addIfMissing(_AuditQuestion q) {
      if (out.length >= _minQuestions) return;
      if (answeredKeys.contains(q.id)) return;
      if (out.any((e) => e.id == q.id)) return;
      out.add(q);
    }

    final ventilation =
        (latestAnswers['ventilation_logement'] ??
                latestAnswers['ventilation'] ??
                '')
            .toString()
            .toLowerCase();
    if (ventilation.contains('rare') || ventilation.contains('jamais')) {
      addIfMissing(
        const _AuditQuestion(
          id: 'followup_ventilation_reason',
          title: 'Pourquoi aères-tu rarement ?',
          options: [
            'Froid / inconfort',
            'Oubli',
            'Pas le temps',
            'Peu utile selon moi',
            'Autre',
          ],
        ),
      );
      addIfMissing(
        const _AuditQuestion(
          id: 'followup_humidity',
          title: 'As-tu des problèmes d’humidité / moisissures ?',
          options: ['Oui', 'Non', 'Je ne sais pas'],
        ),
      );
    }

    final bulbs =
        (latestAnswers['type_ampoules'] ?? latestAnswers['lighting'] ?? '')
            .toString()
            .toLowerCase();
    if (bulbs.contains('halog') || bulbs.contains('ancien')) {
      addIfMissing(
        const _AuditQuestion(
          id: 'followup_rooms_led',
          title: 'Dans quelles pièces vas-tu remplacer par des LED ?',
          options: ['Salon', 'Cuisine', 'Chambre', 'Salle de bain', 'Toutes'],
        ),
      );
    }

    final heating =
        (latestAnswers['heating'] ??
                latestAnswers['chauffage'] ??
                latestAnswers['type_chauffage'] ??
                '')
            .toString()
            .toLowerCase();
    if (heating.contains('gaz')) {
      addIfMissing(
        const _AuditQuestion(
          id: 'gas_boiler_age',
          title: 'Quel est l’âge de la chaudière gaz ?',
          options: [
            '< 5 ans',
            '5–10 ans',
            '10–15 ans',
            '15+ ans',
            'Je ne sais pas',
          ],
        ),
      );
      addIfMissing(
        const _AuditQuestion(
          id: 'gas_maintenance',
          title: 'Entretien annuel de la chaudière ?',
          options: ['Oui, chaque année', 'Parfois', 'Non', 'Je ne sais pas'],
        ),
      );
      addIfMissing(
        const _AuditQuestion(
          id: 'gas_heating_usage',
          title: 'Comment utilises-tu le chauffage gaz ?',
          options: [
            'Constant toute la journée',
            'Programmation (jour/nuit)',
            'Allumé seulement le soir',
            'Selon le ressenti',
          ],
        ),
      );
      addIfMissing(
        const _AuditQuestion(
          id: 'gas_thermostat',
          title: 'As-tu un thermostat / régulation ?',
          options: [
            'Oui, programmable',
            'Oui, connecté',
            'Oui, manuel',
            'Non',
            'Je ne sais pas',
          ],
        ),
      );
      addIfMissing(
        const _AuditQuestion(
          id: 'gas_radiators',
          title: 'Type d’émetteurs de chaleur',
          options: [
            'Radiateurs',
            'Plancher chauffant',
            'Air pulsé',
            'Mixte',
            'Je ne sais pas',
          ],
        ),
      );
      addIfMissing(
        const _AuditQuestion(
          id: 'gas_setpoint',
          title: 'Consigne de température (jour)',
          options: ['18°C', '19°C', '20°C', '21°C', '22°C+'],
        ),
      );
    }
  }

  Future<Map<String, dynamic>?> _runAuditWizard({
    required String title,
    required List<_AuditQuestion> questions,
  }) async {
    final scheme = Theme.of(context).colorScheme;
    final controller = PageController();
    final answers = <String, dynamic>{};

    return showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: scheme.surface,
      builder: (context) {
        int step = 0;
        return StatefulBuilder(
          builder: (context, setState) {
            final q = questions[step];
            final progress = (step + 1) / questions.length;
            final selected = answers[q.id]?.toString();
            final canNext = selected != null && selected.trim().isNotEmpty;

            void goNext() {
              if (step >= questions.length - 1) {
                Navigator.of(context).pop(answers);
                return;
              }
              setState(() => step++);
              controller.animateToPage(
                step,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
              );
            }

            void goBack() {
              if (step == 0) return;
              setState(() => step--);
              controller.animateToPage(
                step,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
              );
            }

            return SafeArea(
              top: false,
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.86,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Question ${step + 1}/${questions.length}',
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
                            onPressed: () => Navigator.of(context).pop(null),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: LinearProgressIndicator(value: progress),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: PageView.builder(
                        controller: controller,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: questions.length,
                        itemBuilder: (context, i) {
                          final qi = questions[i];
                          final sel = answers[qi.id]?.toString();
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      qi.title,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 10,
                                      children: qi.options.map((opt) {
                                        final isSel = sel == opt;
                                        return ChoiceChip(
                                          label: Text(opt),
                                          selected: isSel,
                                          onSelected: (_) {
                                            setState(
                                              () => answers[qi.id] = opt,
                                            );
                                          },
                                        );
                                      }).toList(),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Ces questions sont personnalisées selon tes étiquettes précédentes.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurface.withValues(
                                              alpha: 0.6,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: step == 0 ? null : goBack,
                            child: const Text('Retour'),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: canNext ? goNext : null,
                            child: Text(
                              step == questions.length - 1
                                  ? 'Terminer'
                                  : 'Suivant',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String? _extractAiText(Map<String, dynamic> payload) {
    final raw = _pickFirst(payload, [
      'summary',
      'analysis',
      'insights',
      'content',
      'message',
      'text',
      'result_text',
      'resultText',
    ]);
    final v = _maybeJsonDecode(raw);
    if (v is String && v.trim().isNotEmpty) return v.trim();
    return null;
  }

  Future<List<Map<String, dynamic>>> _finalizeRecommendations({
    required Map<String, dynamic> answers,
  }) async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return const [];

    final client = ref.read(supabaseClientProvider);
    final housingRepo = HousingProfileRepository(client);
    final housingProfile = await housingRepo.getForUser(user.id);
    final previous = await _load();
    final prevPayloads = previous
        .take(10)
        .map((r) => _extractPayload(r))
        .toList();
    final edge = EdgeFunctionsService(client);

    final res = await edge.invokeJson(
      'ai-audit-questions',
      body: {
        'housingProfile': housingProfile ?? const <String, dynamic>{},
        'previousAudits': prevPayloads,
        'answers': answers,
        'mode': 'finalize',
      },
    );
    final recs = _extractRecommendations(res);
    if (recs.isNotEmpty) return recs;

    // Fallback: use chat to generate structured recommendations.
    return await _generateRecommendationsWithChat(
      housingProfile: housingProfile ?? const <String, dynamic>{},
      previousAudits: prevPayloads,
      answers: answers,
    );
  }

  Future<List<Map<String, dynamic>>> _generateRecommendationsWithChat({
    required Map<String, dynamic> housingProfile,
    required List<Map<String, dynamic>> previousAudits,
    required Map<String, dynamic> answers,
  }) async {
    final client = ref.read(supabaseClientProvider);
    final edge = EdgeFunctionsService(client);

    final prompt =
        '''
Tu es un expert en efficacité énergétique domestique.

À partir du profil logement et des réponses du questionnaire, génère 5 à 8 recommandations actionnables.

Contraintes:
- Langue: français
- Chaque recommandation doit être un objet JSON avec:
  - title (string)
  - priority (string: "haute" | "moyenne" | "basse")
  - description (string, 2-4 phrases)
  - estimated_savings (string, ex: "50-100€/an" ou "Déjà intégré")
- Retourne UNIQUEMENT un JSON array. Pas de texte autour.

Profil logement (JSON):
${jsonEncode(housingProfile)}

Historique d'étiquettes (JSON, max 3):
${jsonEncode(previousAudits.take(3).toList())}

Réponses (JSON):
${jsonEncode(answers)}
''';

    final res = await edge.invokeJson(
      'chat',
      body: {
        'messages': [
          {'role': 'user', 'content': prompt},
        ],
      },
    );

    final content = _extractChatContent(res);
    if (content == null) return const [];

    final decoded = _maybeJsonDecode(content);
    if (decoded is List) {
      return decoded.map((e) {
        if (e is Map<String, dynamic>) return e;
        if (e is Map) return e.map((k, v) => MapEntry(k.toString(), v));
        return <String, dynamic>{'title': e.toString()};
      }).toList();
    }
    return const [];
  }

  String? _extractChatContent(Map<String, dynamic> res) {
    final raw =
        res['content'] ??
        res['message'] ??
        res['text'] ??
        (res['data'] is Map ? (res['data']['content']) : null);
    final s = raw?.toString().trim();
    if (s == null || s.isEmpty) return null;
    return s;
  }

  Future<void> _renameAudit({
    required String auditId,
    required String currentLabel,
  }) async {
    final ctrl = TextEditingController(text: currentLabel);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Renommer'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Nom de l’étiquette'),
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
      ),
    );
    if (ok != true) return;
    final newLabel = ctrl.text.trim();
    if (newLabel.isEmpty) return;

    final client = ref.read(supabaseClientProvider);
    final candidates = <String>['label', 'name', 'title'];
    PostgrestException? last;
    for (final col in candidates) {
      try {
        await client
            .from('housing_audits')
            .update({col: newLabel})
            .eq('id', auditId);
        last = null;
        break;
      } on PostgrestException catch (e) {
        last = e;
        if (e.code == '42703') continue; // undefined_column
      } catch (_) {}
    }
    if (last != null && last.code != '42703') throw last;

    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  Future<void> _deleteAudit(String auditId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer'),
        content: const Text(
          'Supprimer cette étiquette ? Cette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final client = ref.read(supabaseClientProvider);
    PostgrestException? last;
    // try common PK columns
    final pkCandidates = <String>['id', 'audit_id'];
    for (final pk in pkCandidates) {
      try {
        await client.from('housing_audits').delete().eq(pk, auditId);
        last = null;
        break;
      } on PostgrestException catch (e) {
        last = e;
        if (e.code == '42703') continue; // undefined_column
      } catch (_) {}
    }
    if (last != null && last.code != '42703') throw last;

    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  Future<void> _showAuditDetails({
    required Map<String, dynamic> payload,
    DateTime? createdAt,
    String? auditId,
  }) async {
    final date =
        createdAt ?? _parseDate(payload['created_at']) ?? DateTime.now();
    final label =
        (payload['label'] ?? payload['name'] ?? payload['title'] ?? '')
            .toString()
            .trim();
    final answers = _extractAnswers(payload);
    final initialRecs = _extractRecommendations(payload);
    final initialText = _extractAiText(payload);
    final scheme = Theme.of(context).colorScheme;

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
            minChildSize: 0.55,
            maxChildSize: 0.95,
            builder: (context, scrollCtrl) {
              var recs = initialRecs;
              var aiText = initialText;
              var regenLoading = false;

              return StatefulBuilder(
                builder: (context, setModalState) {
                  Future<void> regenerate() async {
                    if (regenLoading || answers.isEmpty) return;
                    setModalState(() => regenLoading = true);
                    try {
                      final newRecs = await _finalizeRecommendations(
                        answers: answers,
                      );
                      setModalState(() {
                        recs = newRecs;
                        regenLoading = false;
                      });

                      // Best-effort persist
                      if (auditId != null && newRecs.isNotEmpty) {
                        final client = ref.read(supabaseClientProvider);
                        final updates = <Map<String, dynamic>>[
                          {'ai_recommendations': newRecs},
                          {'recommendations': newRecs},
                        ];
                        for (final u in updates) {
                          try {
                            await client
                                .from('housing_audits')
                                .update(u)
                                .eq('id', auditId);
                            break;
                          } catch (_) {}
                        }
                      }
                    } catch (e) {
                      setModalState(() => regenLoading = false);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('Erreur IA: $e')));
                    }
                  }

                  return ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              Icons.local_offer,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label.isEmpty ? 'Étiquette' : label,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatDate(date),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: scheme.onSurface.withValues(
                                          alpha: 0.70,
                                        ),
                                      ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copier JSON',
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: const JsonEncoder.withIndent(
                                    '  ',
                                  ).convert(payload),
                                ),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Copié ✅')),
                              );
                            },
                            icon: const Icon(Icons.copy_all_outlined),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Actions',
                            onSelected: (v) async {
                              if (auditId == null || auditId.isEmpty) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Impossible: id manquant'),
                                  ),
                                );
                                return;
                              }
                              if (v == 'rename') {
                                await _renameAudit(
                                  auditId: auditId,
                                  currentLabel: label.isEmpty
                                      ? 'Étiquette'
                                      : label,
                                );
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              }
                              if (v == 'delete') {
                                await _deleteAudit(auditId);
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              }
                            },
                            itemBuilder: (context) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Renommer'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Supprimer'),
                              ),
                            ],
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: Icon(Icons.more_vert),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      if (answers.isNotEmpty) ...[
                        Text(
                          'Réponses',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: answers.entries.map((e) {
                                final k = _prettyKey(e.key);
                                final v = (e.value ?? '').toString();
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 4,
                                        child: Text(
                                          k,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        flex: 6,
                                        child: Text(
                                          v,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodyMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      Text(
                        'Recommandations IA',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (recs.isEmpty)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (aiText != null)
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(aiText),
                                ),
                              )
                            else
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    answers.isNotEmpty
                                        ? 'Aucune recommandation enregistrée pour cet audit.'
                                        : 'Aucune recommandation disponible.',
                                  ),
                                ),
                              ),
                            const SizedBox(height: 10),
                            if (answers.isNotEmpty)
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: regenLoading ? null : regenerate,
                                  icon: regenLoading
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.auto_awesome),
                                  label: Text(
                                    regenLoading
                                        ? 'Génération…'
                                        : 'Générer des recommandations',
                                  ),
                                ),
                              ),
                          ],
                        )
                      else
                        ...recs.map((r) {
                          final title =
                              (r['title'] ?? r['name'] ?? 'Recommandation')
                                  .toString();
                          final priority = (r['priority'] ?? '')
                              .toString()
                              .trim();
                          final desc = (r['description'] ?? r['details'] ?? '')
                              .toString()
                              .trim();
                          final savings =
                              (r['estimated_savings'] ?? r['savings'] ?? '')
                                  .toString()
                                  .trim();

                          Color chipColor(String p) {
                            final pr = p.toLowerCase();
                            if (pr.contains('haut') || pr.contains('high')) {
                              return const Color(0xFFEF4444);
                            }
                            if (pr.contains('moy') || pr.contains('med')) {
                              return const Color(0xFFF59E0B);
                            }
                            if (pr.contains('bas') || pr.contains('low')) {
                              return const Color(0xFF22C55E);
                            }
                            return scheme.primary;
                          }

                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                      ),
                                      if (priority.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: chipColor(
                                              priority,
                                            ).withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: chipColor(
                                                priority,
                                              ).withValues(alpha: 0.30),
                                            ),
                                          ),
                                          child: Text(
                                            priority,
                                            style: TextStyle(
                                              color: chipColor(priority),
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (desc.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(desc),
                                  ],
                                  if (savings.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.savings,
                                          size: 18,
                                          color: scheme.primary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Économies estimées: $savings',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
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
                  );
                },
              );
            },
          ),
        );
      },
    );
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
        final audits = snapshot.data ?? const <Map<String, dynamic>>[];

        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _creating ? null : _createAudit,
            icon: const Icon(Icons.add),
            label: Text(_creating ? 'Génération…' : 'Nouvelle étiquette'),
          ),
          body: audits.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        "Aucune étiquette pour l'instant. Lance un nouvel audit IA.",
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ...audits.asMap().entries.map((entry) {
                      final i = entry.key;
                      final a = entry.value;
                      final payload = _extractPayload(a);
                      final createdAt =
                          _parseDate(a['created_at']) ?? DateTime.now();
                      final label =
                          (payload['label'] ??
                                  payload['name'] ??
                                  payload['title'] ??
                                  '')
                              .toString()
                              .trim();
                      final number = i + 1; // newest first
                      final auditId =
                          (a['id'] ?? a['audit_id'])?.toString() ?? '';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                Icons.local_offer,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              'Étiquette #$number${label.isNotEmpty ? ' — $label' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(_formatDate(createdAt)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PopupMenuButton<String>(
                                  tooltip: 'Actions',
                                  onSelected: (v) async {
                                    if (auditId.isEmpty) return;
                                    if (v == 'rename') {
                                      await _renameAudit(
                                        auditId: auditId,
                                        currentLabel: label.isEmpty
                                            ? 'Étiquette'
                                            : label,
                                      );
                                    }
                                    if (v == 'delete') {
                                      await _deleteAudit(auditId);
                                    }
                                  },
                                  itemBuilder: (context) => const [
                                    PopupMenuItem(
                                      value: 'rename',
                                      child: Text('Renommer'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Supprimer'),
                                    ),
                                  ],
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Icon(Icons.more_vert),
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                            onTap: () => _showAuditDetails(
                              payload: payload,
                              createdAt: createdAt,
                              auditId: auditId,
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    _buildTrendsCard(audits),
                    const SizedBox(height: 80),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildTrendsCard(List<Map<String, dynamic>> audits) {
    final scheme = Theme.of(context).colorScheme;
    final chron = audits.reversed.toList(); // oldest -> newest

    final totalSpots = <FlSpot>[];
    final highSpots = <FlSpot>[];
    final labels = <String>[];

    for (var i = 0; i < chron.length; i++) {
      final row = chron[i];
      final payload = _extractPayload(row);
      final recs = _extractRecommendations(payload);
      final total = recs.length;
      final high = recs.where((r) {
        final p = (r['priority'] ?? '').toString().toLowerCase();
        return p.contains('haut') || p.contains('high');
      }).length;

      totalSpots.add(FlSpot(i.toDouble(), total.toDouble()));
      highSpots.add(FlSpot(i.toDouble(), high.toDouble()));

      final d = _parseDate(row['created_at']);
      labels.add(d != null ? DateFormat.Md('fr').format(d) : '#${i + 1}');
    }

    if (chron.length < 2) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Ajoute au moins 2 étiquettes pour voir le graphe d’évolution.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Évolution après chaque étiquette',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Total recommandations vs. priorités hautes',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  lineTouchData: LineTouchData(
                    enabled: true,
                    handleBuiltInTouches: true,
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (touchedSpots) {
                        return touchedSpots.map((s) {
                          final i = s.x.round().clamp(0, labels.length - 1);
                          final label = labels[i];
                          final isHigh = s.barIndex == 1;
                          return LineTooltipItem(
                            '${isHigh ? 'Haute' : 'Total'} • $label\n${s.y.toInt()}',
                            TextStyle(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w800,
                            ),
                          );
                        }).toList();
                      },
                    ),
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: scheme.onSurface.withValues(alpha: 0.08),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: (labels.length / 4).clamp(1, 999).toDouble(),
                        getTitlesWidget: (value, meta) {
                          final i = value.round();
                          if (i < 0 || i >= labels.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              labels[i],
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: totalSpots,
                      isCurved: true,
                      barWidth: 3,
                      color: scheme.primary,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, bar, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: scheme.primary,
                            strokeWidth: 2,
                            strokeColor: scheme.surface,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          colors: [
                            scheme.primary.withValues(alpha: 0.20),
                            scheme.primary.withValues(alpha: 0.00),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    LineChartBarData(
                      spots: highSpots,
                      isCurved: true,
                      barWidth: 3,
                      color: const Color(0xFFEF4444),
                      dotData: const FlDotData(show: false),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _LegendDot(color: scheme.primary, label: 'Total recos'),
                const _LegendDot(
                  color: Color(0xFFEF4444),
                  label: 'Priorité haute',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _AuditQuestion {
  const _AuditQuestion({
    required this.id,
    required this.title,
    required this.options,
  });

  final String id;
  final String title;
  final List<String> options;
}
