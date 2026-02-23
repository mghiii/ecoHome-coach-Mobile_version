import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../app/state/auth_controller.dart';

class ColocationScreen extends ConsumerStatefulWidget {
  const ColocationScreen({super.key});

  @override
  ConsumerState<ColocationScreen> createState() => _ColocationScreenState();
}

class _ColocationScreenState extends ConsumerState<ColocationScreen> {
  bool _loading = false;
  Map<String, dynamic>? _group;
  List<Map<String, dynamic>> _members = const [];

  static const _codeColumns = <String>[
    'code',
    'invite_code',
    'join_code',
    'access_code',
    'token',
    'slug',
  ];

  String _displayJoinCode(Map<String, dynamic>? group) {
    if (group == null) return '';
    for (final k in _codeColumns) {
      final v = (group[k] ?? '').toString().trim();
      if (v.isNotEmpty) return v;
    }
    return (group['id'] ?? '').toString();
  }

  bool _isMissingColumn(PostgrestException e) {
    // PostgREST can return PGRST204 for missing columns in schema cache.
    if (e.code == '42703' || e.code == 'PGRST204') return true;
    final msg = (e.message).toLowerCase();
    return msg.contains('could not find') && msg.contains('column');
  }

  bool _isInvalidUuidInput(PostgrestException e) {
    if (e.code == '22P02') return true; // invalid_text_representation
    final msg = (e.message).toLowerCase();
    return msg.contains('invalid input syntax') && msg.contains('uuid');
  }

  bool _looksLikeUuid(String s) {
    final v = s.trim();
    // Very small/fast UUID v4-ish check: 8-4-4-4-12 hex.
    final re = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return re.hasMatch(v);
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;
    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);

      // Try to locate membership.
      final membership = await client
          .from('colocation_members')
          .select('group_id')
          .eq('user_id', user.id)
          .maybeSingle();

      final groupId = membership?['group_id']?.toString();
      if (groupId == null || groupId.isEmpty) {
        setState(() {
          _group = null;
          _members = const [];
        });
        return;
      }

      final group = await client
          .from('colocation_groups')
          .select('*')
          .eq('id', groupId)
          .maybeSingle();

      final members = await client
          .from('colocation_members')
          .select('*')
          .eq('group_id', groupId);

      setState(() {
        _group = group;
        _members = (members as List).cast<Map<String, dynamic>>();
      });
    } catch (_) {
      setState(() {
        _group = null;
        _members = const [];
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createGroup() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;

    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Créer une colocation'),
        content: TextField(
          controller: nameCtrl,
          decoration: InputDecoration(
            labelText: 'Nom du groupe',
            hintText: 'Ex: Appartement Rue de la Paix',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            filled: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Créer'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final code = const Uuid().v4().split('-').first.toUpperCase();
      final base = <String, dynamic>{
        'name': nameCtrl.text.trim().isEmpty ? 'Colocation' : nameCtrl.text.trim(),
        'owner_id': user.id,
      };

      Map<String, dynamic>? group;
      for (final col in _codeColumns) {
        try {
          final g = await client
              .from('colocation_groups')
              .insert({...base, col: code})
              .select()
              .single();
          group = (g as Map).cast<String, dynamic>();
          break;
        } on PostgrestException catch (e) {
          if (!_isMissingColumn(e) && !_isInvalidUuidInput(e)) rethrow;
        }
      }

      // Fallback: create group without a code column.
      group ??= (await client.from('colocation_groups').insert(base).select().single()
              as Map)
          .cast<String, dynamic>();

      await client.from('colocation_members').insert({
        'group_id': group['id'],
        'user_id': user.id,
      });

      // If we couldn't store a custom code, share the group id instead.
      if (!mounted) return;
      final joinCode = _displayJoinCode(group);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Colocation créée'),
          content: Text(
            'Partage ce code pour inviter quelqu’un:\n\n$joinCode',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );

      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinGroup() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;

    final codeCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Rejoindre une colocation'),
        content: TextField(
          controller: codeCtrl,
          decoration: InputDecoration(
            labelText: 'Code ou ID',
            hintText: 'Ex: ABC123 ou UUID',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            filled: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Rejoindre'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      final raw = codeCtrl.text.trim();
      final upper = raw.toUpperCase();

      Map<String, dynamic>? group;
      for (final col in _codeColumns) {
        try {
          final g = await client
              .from('colocation_groups')
              .select('*')
              .eq(col, upper)
              .maybeSingle();
          if (g != null) {
            group = (g as Map).cast<String, dynamic>();
            break;
          }
        } on PostgrestException catch (e) {
          if (!_isMissingColumn(e) && !_isInvalidUuidInput(e)) rethrow;
        }
      }

      // Always try joining by id as a fallback (UUID).
      if (group == null && _looksLikeUuid(raw)) {
        group = (await client
                .from('colocation_groups')
                .select('*')
                .eq('id', raw)
                .maybeSingle())
            ?.cast<String, dynamic>();
      }

      if (group == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Code invalide')));
        return;
      }

      await client.from('colocation_members').insert({
        'group_id': group['id'],
        'user_id': user.id,
      });

      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _leaveGroup() async {
    final auth = ref.read(authControllerProvider);
    final user = auth.user;
    if (user == null) return;
    final groupId = _group?['id']?.toString();
    if (groupId == null) return;

    setState(() => _loading = true);
    try {
      final client = ref.read(supabaseClientProvider);
      await client
          .from('colocation_members')
          .delete()
          .eq('group_id', groupId)
          .eq('user_id', user.id);
      await _refresh();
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
    final scheme = Theme.of(context).colorScheme;

    if (_loading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Chargement…',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
            ),
          ],
        ),
      );
    }

    if (_group == null) {
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          _EmptyStateHero(scheme: scheme),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            child: Column(
              children: [
                const SizedBox(height: 20),
                _BenefitsRow(scheme: scheme),
                const SizedBox(height: 28),
                _ActionCard(
                  scheme: scheme,
                  icon: Icons.add_circle_rounded,
                  title: 'Créer une colocation',
                  subtitle: 'Lance ton groupe et invite tes colocataires',
                  gradient: [
                    scheme.primary,
                    scheme.primary.withValues(alpha: 0.85),
                  ],
                  onTap: _createGroup,
                ),
                const SizedBox(height: 14),
                _ActionCard(
                  scheme: scheme,
                  icon: Icons.login_rounded,
                  title: 'Rejoindre avec un code',
                  subtitle: 'Entre le code partagé par ton colocataire',
                  gradient: [
                    scheme.tertiary.withValues(alpha: 0.9),
                    scheme.secondary.withValues(alpha: 0.85),
                  ],
                  outlined: true,
                  onTap: _joinGroup,
                ),
              ],
            ),
          ),
        ],
      );
    }

    final name = (_group?['name'] ?? 'Colocation').toString();
    final code = _displayJoinCode(_group);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _GroupStateHero(scheme: scheme, name: name, memberCount: _members.length),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CodeShareCard(
                  scheme: scheme,
                  code: code,
                  onCopy: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Code copié ✅')),
                    );
                  },
                ),
                const SizedBox(height: 16),
                _LeaveCard(scheme: scheme, onLeave: _leaveGroup),
                const SizedBox(height: 24),
                Text(
                  'Membres',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                ),
                const SizedBox(height: 12),
                if (_members.isEmpty)
                  _EmptyMembersCard(scheme: scheme)
                else
                  ..._members.map(
                    (m) => _MemberTile(
                      scheme: scheme,
                      label: (m['email'] ?? m['user_id'] ?? m['profile_id'] ?? 'Membre').toString(),
                      date: (m['created_at'] ?? '').toString(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStateHero extends StatelessWidget {
  const _EmptyStateHero({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primary.withValues(alpha: 0.22),
            scheme.secondary.withValues(alpha: 0.12),
            scheme.tertiary.withValues(alpha: 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.2),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.groups_rounded,
                    color: scheme.primary,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Colocation',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Partage tes consommations avec tes colocataires',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.7),
                              height: 1.3,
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

class _BenefitsRow extends StatelessWidget {
  const _BenefitsRow({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.bolt_rounded, 'Économies'),
      (Icons.insights_rounded, 'Comparaison'),
      (Icons.handshake_rounded, 'Partage'),
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: items.map((e) {
        return Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(e.$1, color: scheme.primary, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              e.$2,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
            ),
          ],
        );
      }).toList(),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.scheme,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
    this.outlined = false,
  });

  final ColorScheme scheme;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: outlined ? null : LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
            color: outlined ? scheme.surface : null,
            borderRadius: BorderRadius.circular(20),
            border: outlined ? Border.all(color: scheme.primary.withValues(alpha: 0.4), width: 2) : null,
            boxShadow: outlined
                ? [
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: gradient.first.withValues(alpha: 0.35),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: outlined ? scheme.primary.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: outlined ? scheme.primary : Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: outlined ? scheme.onSurface : Colors.white,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: outlined ? scheme.onSurface.withValues(alpha: 0.65) : Colors.white.withValues(alpha: 0.9),
                            height: 1.3,
                          ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_rounded,
                color: outlined ? scheme.primary : Colors.white,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupStateHero extends StatelessWidget {
  const _GroupStateHero({
    required this.scheme,
    required this.name,
    required this.memberCount,
  });

  final ColorScheme scheme;
  final String name;
  final int memberCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            scheme.primary.withValues(alpha: 0.2),
            scheme.secondary.withValues(alpha: 0.1),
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
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.group_rounded, color: scheme.primary, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$memberCount membre${memberCount > 1 ? 's' : ''}',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                        ),
                      ),
                    ],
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

class _CodeShareCard extends StatelessWidget {
  const _CodeShareCard({
    required this.scheme,
    required this.code,
    required this.onCopy,
  });

  final ColorScheme scheme;
  final String code;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.qr_code_2_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: 8),
              Text(
                'Code d\'invitation',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface.withValues(alpha: 0.8),
                    ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.primary.withValues(alpha: 0.2)),
                  ),
                  child: SelectableText(
                    code,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                          letterSpacing: 1.5,
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filled(
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 22),
                tooltip: 'Copier',
                style: IconButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LeaveCard extends StatelessWidget {
  const _LeaveCard({required this.scheme, required this.onLeave});

  final ColorScheme scheme;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onLeave,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: scheme.error.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.error.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Icon(Icons.exit_to_app_rounded, color: scheme.error, size: 22),
              const SizedBox(width: 12),
              Text(
                'Quitter le groupe',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.error,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyMembersCard extends StatelessWidget {
  const _EmptyMembersCard({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Icon(Icons.person_outline_rounded, size: 28, color: scheme.onSurface.withValues(alpha: 0.5)),
          const SizedBox(width: 16),
          Text(
            'Aucun membre trouvé.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
          ),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.scheme,
    required this.label,
    required this.date,
  });

  final ColorScheme scheme;
  final String label;
  final String date;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: scheme.primary.withValues(alpha: 0.15),
            child: Icon(Icons.person_rounded, color: scheme.primary, size: 26),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (date.isNotEmpty)
                  Text(
                    date,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.5),
                        ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
