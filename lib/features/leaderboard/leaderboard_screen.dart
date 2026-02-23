import 'package:flutter/material.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  int _tab = 0; // 0 global, 1 colocation

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = _tab == 0 ? _demoGlobal() : _demoColocation();

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _HeroHeader(
          title: 'Classement',
          subtitle: _tab == 0
              ? 'Global (EcoScore + actions).'
              : 'Colocation (moyenne du groupe).',
          trailing: IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Bientôt: classement connecté à Supabase.'),
                ),
              );
            },
            icon: const Icon(Icons.info_outline),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Segmented(
                left: 'Global',
                right: 'Colocation',
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              const SizedBox(height: 16),
              _Podium(top3: data.take(3).toList()),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < data.length; i++)
                      _RowTile(
                        rank: i + 1,
                        item: data[i],
                        highlight: i == 0,
                        divider: i != data.length - 1,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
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
                        child: Icon(Icons.auto_awesome, color: scheme.primary),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Prochaine étape: classement réel (EcoScore, actions, économies) + ranking colocation.',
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

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.left,
    required this.right,
    required this.value,
    required this.onChanged,
  });

  final String left;
  final String right;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegButton(
              label: left,
              selected: value == 0,
              onTap: () => onChanged(0),
            ),
          ),
          Expanded(
            child: _SegButton(
              label: right,
              selected: value == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegButton extends StatelessWidget {
  const _SegButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected ? scheme.onPrimary : scheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ),
      ),
    );
  }
}

class _LbItem {
  const _LbItem({
    required this.name,
    required this.score,
    required this.deltaLabel,
    required this.badge,
  });

  final String name;
  final int score;
  final String deltaLabel;
  final String badge;
}

List<_LbItem> _demoGlobal() => const [
      _LbItem(name: 'Toi', score: 72, deltaLabel: '+6 cette semaine', badge: 'Top'),
      _LbItem(name: 'Sara', score: 69, deltaLabel: '+2', badge: 'Régulier'),
      _LbItem(name: 'Yassine', score: 66, deltaLabel: '+4', badge: 'Focus'),
      _LbItem(name: 'Nora', score: 61, deltaLabel: '+1', badge: 'Stable'),
      _LbItem(name: 'Mehdi', score: 58, deltaLabel: '+3', badge: 'Prog'),
      _LbItem(name: 'Amine', score: 52, deltaLabel: '+0', badge: '—'),
      _LbItem(name: 'Lina', score: 49, deltaLabel: '+2', badge: '—'),
    ];

List<_LbItem> _demoColocation() => const [
      _LbItem(name: 'Groupe A', score: 75, deltaLabel: '+3', badge: 'Top'),
      _LbItem(name: 'Groupe B', score: 68, deltaLabel: '+1', badge: 'Stable'),
      _LbItem(name: 'Groupe C', score: 61, deltaLabel: '+2', badge: 'Prog'),
      _LbItem(name: 'Groupe D', score: 55, deltaLabel: '+0', badge: '—'),
      _LbItem(name: 'Groupe E', score: 48, deltaLabel: '+1', badge: '—'),
    ];

class _Podium extends StatelessWidget {
  const _Podium({required this.top3});
  final List<_LbItem> top3;

  @override
  Widget build(BuildContext context) {
    if (top3.isEmpty) return const SizedBox.shrink();
    final items = [...top3];
    while (items.length < 3) {
      items.add(const _LbItem(name: '—', score: 0, deltaLabel: '', badge: ''));
    }

    Widget medal(Color c, String label) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.withValues(alpha: 0.25)),
        ),
        child: Text(
          label,
          style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 12),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: _PodiumTile(
                medal: medal(const Color(0xFF94A3B8), '2'),
                item: items[1],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PodiumTile(
                medal: medal(const Color(0xFFF59E0B), '1'),
                item: items[0],
                emphasize: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PodiumTile(
                medal: medal(const Color(0xFFB45309), '3'),
                item: items[2],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({
    required this.medal,
    required this.item,
    this.emphasize = false,
  });

  final Widget medal;
  final _LbItem item;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: emphasize ? scheme.primary.withValues(alpha: 0.08) : scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          medal,
          const SizedBox(height: 10),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            '${item.score}/100',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 6),
          if (item.deltaLabel.isNotEmpty)
            Text(
              item.deltaLabel,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.65),
                  ),
            ),
        ],
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.rank,
    required this.item,
    required this.highlight,
    required this.divider,
  });

  final int rank;
  final _LbItem item;
  final bool highlight;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = highlight ? scheme.primary : scheme.onSurface;
    return Column(
      children: [
        ListTile(
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.18)),
            ),
            child: Center(
              child: Text(
                '$rank',
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          title: Text(item.name),
          subtitle: item.deltaLabel.isEmpty ? null : Text(item.deltaLabel),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${item.score}/100',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 4),
              if (item.badge.isNotEmpty)
                Text(
                  item.badge,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                ),
            ],
          ),
        ),
        if (divider)
          Divider(
            height: 1,
            thickness: 1,
            color: scheme.onSurface.withValues(alpha: 0.06),
          ),
      ],
    );
  }
}
