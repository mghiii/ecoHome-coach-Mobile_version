import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/i18n/strings.dart';
import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

enum _QType { singleChoice, boolChoice, numberChoice }

class _Question {
  const _Question({
    required this.id,
    required this.title,
    required this.type,
    this.options,
  });

  final String id;
  final String title;
  final _QType type;
  final List<String>? options;
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _textCtrl = TextEditingController();
  int _step = 0;
  bool _loading = false;
  String? _aiQuestion;
  final Map<String, dynamic> _answers = {};

  List<_Question> get _questions => const [
    _Question(
      id: 'housing_type',
      title: 'Type de logement',
      type: _QType.singleChoice,
      options: ['Appartement', 'Maison', 'Studio', 'Autre'],
    ),
    _Question(
      id: 'occupants',
      title: "Nombre d'occupants",
      type: _QType.numberChoice,
      options: ['1', '2', '3', '4', '5', '6+'],
    ),
    _Question(
      id: 'climate_zone',
      title: 'Zone / climat',
      type: _QType.singleChoice,
      options: ['Nord', 'Sud', 'Littoral', 'Continental', 'Montagne', 'Autre'],
    ),
    _Question(
      id: 'insulation',
      title: 'Niveau d’isolation',
      type: _QType.singleChoice,
      options: ['Faible', 'Moyenne', 'Bonne', 'Je ne sais pas'],
    ),
    _Question(
      id: 'heating',
      title: 'Chauffage principal',
      type: _QType.singleChoice,
      options: [
        'Électrique',
        'Gaz',
        'Fioul',
        'Pompe à chaleur',
        'Bois',
        'Collectif',
      ],
    ),
    _Question(
      id: 'winter_temp',
      title: 'Température en hiver (approx.)',
      type: _QType.singleChoice,
      options: ['18°C', '19°C', '20°C', '21°C', '22°C+'],
    ),
    _Question(
      id: 'heating_program',
      title: 'Thermostat / programmation ?',
      type: _QType.boolChoice,
      options: ['Oui', 'Non'],
    ),
    _Question(
      id: 'hot_water',
      title: 'Eau chaude',
      type: _QType.singleChoice,
      options: ['Électrique', 'Gaz', 'Solaire', 'Collectif', 'Autre'],
    ),
    _Question(
      id: 'shower_bath',
      title: 'Douches / bains',
      type: _QType.singleChoice,
      options: ['Majorité douches', 'Majorité bains', 'Les deux'],
    ),
    _Question(
      id: 'shower_duration',
      title: 'Durée moyenne des douches',
      type: _QType.singleChoice,
      options: ['< 5 min', '5–8 min', '8–12 min', '12–15 min', '15+ min'],
    ),
    _Question(
      id: 'laundry_freq',
      title: 'Fréquence lave-linge / semaine',
      type: _QType.singleChoice,
      options: ['1–2', '3–4', '5–7', '8+'],
    ),
    _Question(
      id: 'dishwasher',
      title: 'Lave-vaisselle',
      type: _QType.boolChoice,
      options: ['Oui', 'Non'],
    ),
    _Question(
      id: 'lighting',
      title: 'Éclairage',
      type: _QType.singleChoice,
      options: ['LED', 'Mixte', 'Halogène/ancien', 'Je ne sais pas'],
    ),
    _Question(
      id: 'standby',
      title: 'Appareils en veille',
      type: _QType.singleChoice,
      options: ['Souvent', 'Parfois', 'Rarement/Jamais'],
    ),
    _Question(
      id: 'ventilation',
      title: 'Aération',
      type: _QType.singleChoice,
      options: ['Tous les jours', 'Quelques fois/semaine', 'Rarement'],
    ),
    _Question(
      id: 'transport',
      title: 'Transport principal',
      type: _QType.singleChoice,
      options: ['Voiture', 'Transports', 'Marche/Vélo', 'Mixte'],
    ),
  ];

  int get _totalSteps => _questions.length + 1; // +1 AI question
  bool get _isAiStep => _step == _questions.length;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAiQuestionIfNeeded() async {
    if (_aiQuestion != null) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final res = await edge.invokeJson(
        'ai-onboarding',
        body: {'mode': 'question_only', 'answers': _answers},
      );
      final q = (res['question'] ?? res['aiQuestion'] ?? res['prompt'])
          ?.toString();
      if (q != null && q.trim().isNotEmpty) {
        _aiQuestion = q.trim();
      } else {
        _aiQuestion =
            "As-tu un objectif principal (facture, confort, écologie) pour les 4 prochaines semaines ?";
      }
    } catch (_) {
      _aiQuestion =
          "As-tu un objectif principal (facture, confort, écologie) pour les 4 prochaines semaines ?";
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveProfile() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;

    final client = ref.read(supabaseClientProvider);
    final payloads = <Map<String, dynamic>>[
      {'user_id': user.id, 'data': _answers},
      {'user_id': user.id, 'answers': _answers},
      {'id': user.id, 'data': _answers},
      {'id': user.id, 'answers': _answers},
      {'user_id': user.id},
      {'id': user.id},
    ];

    PostgrestException? last;
    for (final p in payloads) {
      try {
        await client.from('housing_profiles').upsert(p);
        return;
      } on PostgrestException catch (e) {
        last = e;
      }
    }

    if (last != null) throw last;
  }

  Future<void> _finish() async {
    setState(() => _loading = true);
    try {
      await _saveProfile();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil logement enregistré ✅')),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur sauvegarde: ${e.message}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur sauvegarde: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _next() async {
    if (_isAiStep) {
      await _finish();
      return;
    }
    setState(() => _step++);
    if (_step == _questions.length) {
      await _loadAiQuestionIfNeeded();
    }
  }

  void _back() {
    if (_step == 0) return;
    setState(() => _step--);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    final progress = (_step + 1) / _totalSteps;

    Widget content;
    if (_isAiStep) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _aiQuestion ?? s.t('common.loading'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _textCtrl,
            decoration: const InputDecoration(
              hintText: 'Ta réponse…',
              border: OutlineInputBorder(),
            ),
            minLines: 2,
            maxLines: 6,
            onChanged: (v) => _answers['ai_goal'] = v.trim(),
          ),
        ],
      );
    } else {
      final q = _questions[_step];
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(q.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: (q.options ?? const <String>[]).map((opt) {
              final selected = _answers[q.id] == opt;
              return ChoiceChip(
                label: Text(opt),
                selected: selected,
                onSelected: (v) {
                  setState(() => _answers[q.id] = opt);
                },
              );
            }).toList(),
          ),
        ],
      );
    }

    final canContinue = _loading
        ? false
        : _isAiStep
        ? ((_answers['ai_goal']?.toString().trim().isNotEmpty) ?? false)
        : ((_answers[_questions[_step].id]?.toString().isNotEmpty) ?? false);

    return Scaffold(
      appBar: AppBar(title: Text(s.t('onboarding.title'))),
      body: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 16),
                Text(
                  s.t('onboarding.subtitle'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Expanded(child: SingleChildScrollView(child: content)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(
                      onPressed: (_step == 0 || _loading) ? null : _back,
                      child: const Text('Retour'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: canContinue ? _next : null,
                      child: Text(
                        _isAiStep ? s.t('common.save') : s.t('common.continue'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
