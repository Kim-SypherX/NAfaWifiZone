import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'network_globe.dart';

/// Scene d'accueil : globe reseau + cartes flottantes + barre de statistiques.
class HeroGlobeStage extends StatelessWidget {
  const HeroGlobeStage({super.key});

  static const Color _cyan = Color(0xFF38BDF8);
  static const Color _android = Color(0xFF3DDC84);
  static const Color _relay = Color(0xFF93C5FD);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final showCards = width >= 560;
        final stageHeight = showCards ? 580.0 : 340.0;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: stageHeight,
              width: double.infinity,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned.fill(child: NetworkGlobe()),
                  if (showCards) ...[
                    const Positioned(
                      top: 6,
                      left: 0,
                      child: _StationCard(),
                    ),
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: _SaleCard(),
                    ),
                    const Positioned(
                      bottom: 92,
                      left: 0,
                      child: _FeedCard(),
                    ),
                  ],
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 6,
                    child: Center(child: _StatsBar(compact: !showCards)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Wrap(
              alignment: WrapAlignment.center,
              spacing: 18,
              runSpacing: 8,
              children: [
                _LegendItem(color: _android, label: 'Téléphone Android connecté'),
                _LegendItem(color: _relay, label: 'Passerelle Internet'),
                _LegendItem(color: _cyan, label: 'Cloud NafaVision'),
              ],
            ),
          ],
        );
      },
    );
  }
}

// ============================================================
// BRIQUES VISUELLES
// ============================================================

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: width,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF081A36).withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF1D3E70)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF7E92B2)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: Color(0xFF7E92B2),
            ),
          ),
        ),
        const _PulseDot(color: Color(0xFF34D399)),
      ],
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color});

  final Color color;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.25 + 0.5 * _c.value),
                blurRadius: 4 + 6 * _c.value,
                spreadRadius: 1 + 2 * _c.value,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.accent = false});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent
            ? const Color(0xFF0284C7).withValues(alpha: 0.18)
            : const Color(0xFF040E1E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accent ? const Color(0xFF38BDF8).withValues(alpha: 0.55) : const Color(0xFF1D3E70),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: accent ? const Color(0xFF7DD3FC) : Colors.white,
        ),
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(count, (i) {
        final active = i == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.only(right: 4),
          width: active ? 14 : 4,
          height: 4,
          decoration: BoxDecoration(
            color: active ? const Color(0xFF38BDF8) : const Color(0xFF2A4670),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}

/// Fournit un index qui avance periodiquement.
mixin _Cycler<T extends StatefulWidget> on State<T> {
  Timer? _timer;
  int cycle = 0;

  void startCycle(Duration every) {
    _timer = Timer.periodic(every, (_) {
      if (mounted) setState(() => cycle++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

// ============================================================
// CARTES FLOTTANTES
// ============================================================

class _StationCard extends StatefulWidget {
  const _StationCard();

  @override
  State<_StationCard> createState() => _StationCardState();
}

class _StationCardState extends State<_StationCard> with _Cycler<_StationCard> {
  static const _items = <({String name, String place, String a, String b})>[
    (name: 'NABYOURE WIFI ZONE', place: 'Ouagadougou · Burkina Faso', a: 'RouterOS v7', b: 'WireGuard'),
    (name: 'Station Plateau', place: 'Abidjan · Côte d\'Ivoire', a: 'RouterOS v7', b: 'Hotspot'),
    (name: 'Station Médina', place: 'Dakar · Sénégal', a: 'WireGuard', b: 'Tickets'),
  ];

  @override
  void initState() {
    super.initState();
    startCycle(const Duration(milliseconds: 3600));
  }

  @override
  Widget build(BuildContext context) {
    final i = cycle % _items.length;
    final it = _items[i];
    return _GlassCard(
      width: 214,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _CardHeader(icon: Icons.router_rounded, label: 'STATIONS WIFI'),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: Column(
              key: ValueKey(i),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(it.place, style: const TextStyle(fontSize: 11.5, color: Color(0xFF7E92B2))),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [_Tag(it.a, accent: true), _Tag(it.b)]),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Pager(count: _items.length, index: i),
        ],
      ),
    );
  }
}

class _SaleCard extends StatefulWidget {
  const _SaleCard();

  @override
  State<_SaleCard> createState() => _SaleCardState();
}

class _SaleCardState extends State<_SaleCard> with _Cycler<_SaleCard> {
  static const _items = <({String pass, String pay, String price, String speed})>[
    (pass: 'Pass 24 Heures', pay: 'Orange Money · +226', price: '700 F', speed: '5M/5M'),
    (pass: 'Pass 1 Heure', pay: 'Moov Money · +226', price: '100 F', speed: '2M/2M'),
    (pass: 'Pass 3 Jours', pay: 'Wave · +226', price: '1500 F', speed: '8M/8M'),
  ];

  @override
  void initState() {
    super.initState();
    startCycle(const Duration(milliseconds: 4200));
  }

  @override
  Widget build(BuildContext context) {
    final i = cycle % _items.length;
    final it = _items[i];
    return _GlassCard(
      width: 224,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _CardHeader(icon: Icons.shopping_bag_outlined, label: 'VENTE EN LIGNE'),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: Column(
              key: ValueKey(i),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it.pass,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(it.pay, style: const TextStyle(fontSize: 11.5, color: Color(0xFF7E92B2))),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [_Tag(it.price, accent: true), _Tag(it.speed)]),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Pager(count: _items.length, index: i),
        ],
      ),
    );
  }
}

class _FeedCard extends StatefulWidget {
  const _FeedCard();

  @override
  State<_FeedCard> createState() => _FeedCardState();
}

class _FeedCardState extends State<_FeedCard> with _Cycler<_FeedCard> {
  static const _rows = <({Color color, String text})>[
    (color: Color(0xFF34D399), text: 'Ticket 24h activé · Ouagadougou'),
    (color: Color(0xFF38BDF8), text: 'Paiement Orange Money validé'),
    (color: Color(0xFFFBBF24), text: 'Lot de 50 tickets imprimé'),
    (color: Color(0xFFA78BFA), text: 'Tunnel WireGuard connecté'),
    (color: Color(0xFF60A5FA), text: 'Connexion en 1 clic · Abidjan'),
    (color: Color(0xFF34D399), text: 'Ticket 1h activé · Dakar'),
    (color: Color(0xFFFB923C), text: 'Pass fidélité offert au client'),
  ];

  @override
  void initState() {
    super.initState();
    startCycle(const Duration(milliseconds: 2400));
  }

  @override
  Widget build(BuildContext context) {
    const visible = 4;
    return _GlassCard(
      width: 226,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.rss_feed_rounded, size: 14, color: Color(0xFF7E92B2)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'FLUX D\'ACTIVITÉ',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: Color(0xFF7E92B2),
                  ),
                ),
              ),
              const _Tag('DÉMO'),
            ],
          ),
          const SizedBox(height: 10),
          for (var k = 0; k < visible; k++)
            Builder(
              builder: (context) {
                final row = _rows[(cycle + k) % _rows.length];
                final first = k == 0;
                return AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: first ? 1 : 1 - k * 0.17,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      border: k == visible - 1
                          ? null
                          : const Border(bottom: BorderSide(color: Color(0xFF14284A))),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(color: row.color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            row.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: first ? FontWeight.w700 : FontWeight.w500,
                              color: first ? Colors.white : const Color(0xFFB6C4DA),
                            ),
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
    );
  }
}

// ============================================================
// STATISTIQUES ET LEGENDE
// ============================================================

class _StatsBar extends StatelessWidget {
  const _StatsBar({required this.compact});

  final bool compact;

  static const _stats = <({String value, String label})>[
    (value: '3', label: 'Mobile Money'),
    (value: '1 clic', label: 'Connexion client'),
    (value: 'v7', label: 'RouterOS'),
    (value: '+226', label: 'Burkina Faso'),
  ];

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 22, vertical: compact ? 12 : 16),
          decoration: BoxDecoration(
            color: const Color(0xFF040E1E).withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF1D3E70)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final s in _stats)
                Flexible(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.value,
                            style: TextStyle(
                              fontSize: compact ? 16 : 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.label,
                            style: TextStyle(
                              fontSize: compact ? 9.5 : 11.5,
                              color: const Color(0xFF7E92B2),
                            ),
                          ),
                        ),
                      ],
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

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6)],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8), fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
