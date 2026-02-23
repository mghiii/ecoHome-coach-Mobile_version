import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/services/edge_functions_service.dart';
import '../../app/state/auth_controller.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_Msg> _messages = [];
  bool _loading = false;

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

  String? _extractAssistantText(dynamic payload) {
    // Accept Map, JSON-string Map, or wrappers like {data: ...}
    final map = _asMap(payload);
    if (map.isEmpty) return null;

    String? pick(dynamic v) {
      if (v == null) return null;
      if (v is String) return v;
      if (v is num || v is bool) return v.toString();
      return null;
    }

    // Direct keys
    final direct = pick(map['content']) ??
        pick(map['message']) ??
        pick(map['text']) ??
        pick(map['answer']) ??
        pick(map['output']);
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();

    // Nested wrappers
    final nested = map['data'] ?? map['result'] ?? map['response'];
    final nestedText = _extractAssistantText(nested);
    if (nestedText != null && nestedText.trim().isNotEmpty) return nestedText;

    // OpenAI-like: {choices:[{message:{content:"..."}}]}
    final choices = map['choices'];
    if (choices is List && choices.isNotEmpty) {
      final c0 = _asMap(choices.first);
      final msg = _asMap(c0['message'] ?? c0['delta']);
      final c = pick(msg['content']);
      if (c != null && c.trim().isNotEmpty) return c.trim();
      final t = pick(c0['text']);
      if (t != null && t.trim().isNotEmpty) return t.trim();
    }

    // Anthropic-like: {content:[{text:"..."}]}
    final contentArr = map['content'];
    if (contentArr is List && contentArr.isNotEmpty) {
      final first = _asMap(contentArr.first);
      final t = pick(first['text']);
      if (t != null && t.trim().isNotEmpty) return t.trim();
    }

    final completion = pick(map['completion']);
    if (completion != null && completion.trim().isNotEmpty) return completion.trim();

    return null;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _loading) return;

    final user = ref.read(authControllerProvider).user;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connecte-toi pour utiliser le chat IA.')),
      );
      return;
    }

    _ctrl.clear();
    setState(() {
      _messages.add(_Msg('user', text));
      _loading = true;
    });
    _jumpToBottom();

    try {
      final client = ref.read(supabaseClientProvider);
      final edge = EdgeFunctionsService(client);
      final res = await edge.invokeJson(
        'chat',
        body: {
          'messages': [
            {
              'role': 'system',
              'content':
                  "Tu es un coach en efficacité énergétique. Réponds en français, de façon claire, concrète et actionnable. Si une info manque, pose 1 question de clarification.",
            },
            ..._messages.map((m) => {'role': m.role, 'content': m.content}),
          ],
        },
      );

      // Robust extraction across different Edge Function response shapes.
      var answer = _extractAssistantText(res);
      if (answer == null || answer.trim().isEmpty) {
        answer = _extractAssistantText(res['data']);
      }

      // Retry once if we got an empty answer (sometimes payload is a JSON string).
      if (answer == null || answer.trim().isEmpty) {
        final decoded = _maybeJsonDecode(res['data']);
        answer = _extractAssistantText(decoded);
      }

      setState(() {
        _messages.add(
          _Msg(
            'assistant',
            (answer != null && answer.trim().isNotEmpty)
                ? answer.trim()
                : "Je n'ai pas reçu de réponse. Réessaie dans quelques secondes.",
          ),
        );
      });

      // Best-effort: store chat history if table exists.
      final auth = ref.read(authControllerProvider);
      final uid = auth.user?.id;
      if (uid != null) {
        try {
          await client.from('chat_messages').insert({
            'user_id': uid,
            'messages': _messages
                .map((m) => {'role': m.role, 'content': m.content})
                .toList(),
          });
        } catch (_) {}
      }
    } on FunctionException catch (e) {
      setState(
        () => _messages.add(_Msg('assistant', 'Erreur IA: ${e.toString()}')),
      );
    } catch (e) {
      setState(() => _messages.add(_Msg('assistant', 'Erreur: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
      _jumpToBottom();
    }
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 200,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _suggest(String text) {
    _ctrl.text = text;
    _send();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        _ChatHeader(
          title: 'Coach IA',
          subtitle: 'Conseils énergie & économies',
        ),
        if (_messages.isEmpty)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  _WelcomeCard(
                    onSuggest: _suggest,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Questions suggérées',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.6),
                        ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      _SuggestionChip(
                        label: 'Comment réduire ma facture ?',
                        onTap: () => _suggest('Comment réduire ma facture ?'),
                      ),
                      _SuggestionChip(
                        label: 'Isolation : par où commencer ?',
                        onTap: () =>
                            _suggest('Isolation : par où commencer ?'),
                      ),
                      _SuggestionChip(
                        label: 'Chauffage économique',
                        onTap: () => _suggest('Chauffage économique'),
                      ),
                      _SuggestionChip(
                        label: 'Comprendre ma facture',
                        onTap: () => _suggest('Comprendre ma facture'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final m = _messages[i];
                final isUser = m.role == 'user';
                return _ChatBubble(
                  content: m.content,
                  isUser: isUser,
                  scheme: scheme,
                );
              },
            ),
          ),
        _ChatInput(
          controller: _ctrl,
          loading: _loading,
          onSend: _send,
        ),
      ],
    );
  }
}

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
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
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.smart_toy, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.onSuggest});

  final void Function(String) onSuggest;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: [
              scheme.primary.withValues(alpha: 0.12),
              scheme.tertiary.withValues(alpha: 0.06),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(Icons.eco, color: scheme.primary, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Coach IA',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pose une question sur ton logement, tes factures ou comment économiser.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.75),
                            ),
                      ),
                    ],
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

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: scheme.onSurface.withValues(alpha: 0.12)),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.85),
              ),
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.content,
    required this.isUser,
    required this.scheme,
  });

  final String content;
  final bool isUser;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: const BoxConstraints(maxWidth: 520),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isUser)
              Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.smart_toy, size: 18, color: scheme.primary),
              ),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  gradient: isUser
                      ? LinearGradient(
                          colors: [
                            scheme.primary.withValues(alpha: 0.22),
                            scheme.primary.withValues(alpha: 0.12),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: isUser ? null : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isUser ? 18 : 4),
                    bottomRight: Radius.circular(isUser ? 4 : 18),
                  ),
                ),
                child: Text(
                  content,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            if (isUser)
              Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.only(left: 8),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.person, size: 18, color: scheme.primary),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChatInput extends StatelessWidget {
  const _ChatInput({
    required this.controller,
    required this.loading,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool loading;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'Pose une question…',
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
              onSubmitted: (_) => onSend(),
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(24),
            child: InkWell(
              onTap: loading ? null : onSend,
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                child: loading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Icon(Icons.send_rounded, color: scheme.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Msg {
  _Msg(this.role, this.content);
  final String role;
  final String content;
}
