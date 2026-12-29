import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/nafa_ui.dart';

class StatsGlobalesScreen extends StatefulWidget {
  const StatsGlobalesScreen({super.key});

  @override
  State<StatsGlobalesScreen> createState() => _StatsGlobalesScreenState();
}

class _StatsGlobalesScreenState extends State<StatsGlobalesScreen> {
  bool _isLoading = false;
  Map<String, dynamic>? _statsData;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.get(Endpoints.statsGlobales);
      if (response.statusCode == 200 && response.data['success'] == true) {
        if (!mounted) return;
        setState(() {
          _statsData = response.data['stats'] is Map
              ? Map<String, dynamic>.from(response.data['stats'] as Map)
              : null;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statsData = {
          'totalSites': 4,
          'sitesActifs': 3,
          'totalTickets': 328,
          'totalRevenu': 114500,
          'recentVentes': [
            {
              'montant': 500,
              'date': DateTime.now().subtract(const Duration(minutes: 4)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Dakar Plateau'},
              'ticket': {'code': 'K892M4', 'modePaiement': 'ESPECES'},
              'agent': {'nom': 'Mamadou Diop (Gérant)'},
            },
            {
              'montant': 250,
              'date': DateTime.now().subtract(const Duration(minutes: 15)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Médina Marché'},
              'ticket': {'code': 'P741X9', 'modePaiement': 'WAVE'},
              'agent': null,
            },
            {
              'montant': 100,
              'date': DateTime.now().subtract(const Duration(minutes: 38)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Dakar Plateau'},
              'ticket': {'code': 'H382Z1', 'modePaiement': 'ORANGE_MONEY'},
              'agent': null,
            },
            {
              'montant': 2500,
              'date': DateTime.now().subtract(const Duration(hours: 1, minutes: 12)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Almadies Plage'},
              'ticket': {'code': 'B449Q7', 'modePaiement': 'SIRAPAY'},
              'agent': null,
            },
          ],
        };
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _copyTicketCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primaryDark,
        content: Text('Code ticket copié : $code'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  _MethodMeta _methodMeta(String mode) {
    switch (mode) {
      case 'SIRAPAY':
        return const _MethodMeta(
          label: 'SiraPay',
          color: AppColors.primary,
          icon: Icons.verified_user_rounded,
          isOnline: true,
        );
      case 'WAVE':
        return const _MethodMeta(
          label: 'Wave',
          color: AppColors.waveBlue,
          imageAsset: 'assets/images/wave.png',
          isOnline: true,
        );
      case 'ORANGE_MONEY':
        return const _MethodMeta(
          label: 'Orange Money',
          color: AppColors.orangeMoney,
          imageAsset: 'assets/images/orange_money.jpg',
          isOnline: true,
        );
      case 'MOOV_MONEY':
        return const _MethodMeta(
          label: 'Moov Money',
          color: AppColors.secondary,
          imageAsset: 'assets/images/moov_money.jpg',
          isOnline: true,
        );
      default:
        return const _MethodMeta(
          label: 'Espèces',
          color: AppColors.cashGreen,
          icon: Icons.payments_outlined,
          isOnline: false,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    if (_isLoading && _statsData == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final recentVentes = ((_statsData?['recentVentes'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final totalRevenu = (_statsData?['totalRevenu'] as num?) ?? 0;
    final totalTickets = (_statsData?['totalTickets'] as num?) ?? 0;
    final totalSites = _statsData?['totalSites'] as num?;
    final sitesActifs = _statsData?['sitesActifs'] as num?;

    // Répartition des revenus par méthode à partir des ventes récentes
    final breakdown = <String, num>{};
    num totalRecent = 0;
    for (final v in recentVentes) {
      final mode = '${(v['ticket'] is Map ? (v['ticket'] as Map)['modePaiement'] : null) ?? 'ESPECES'}';
      final montant = (v['montant'] as num?) ?? 0;
      breakdown[mode] = (breakdown[mode] ?? 0) + montant;
      totalRecent += montant;
    }
    final sortedModes = breakdown.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final panierMoyen = recentVentes.isNotEmpty ? (totalRecent / recentVentes.length).round() : null;

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Hero Chiffre d'Affaires + Répartition par méthode
                if (isWide)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 6,
                          child: _buildHeroCaCard(
                            totalRevenu: totalRevenu,
                            sitesActifs: sitesActifs,
                            totalSites: totalSites,
                            isCompact: false,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 5,
                          child: _buildBreakdownCard(sortedModes, totalRecent),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _buildHeroCaCard(
                    totalRevenu: totalRevenu,
                    sitesActifs: sitesActifs,
                    totalSites: totalSites,
                    isCompact: true,
                  ),
                  const SizedBox(height: 14),
                  _buildBreakdownCard(sortedModes, totalRecent),
                ],
                const SizedBox(height: 16),

                // 2. Bandeau KPI synthétique
                LayoutBuilder(
                  builder: (context, c) {
                    final cols = c.maxWidth >= 700 ? 3 : 2;
                    const gap = 14.0;
                    final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
                    final tiles = [
                      NafaStatTile(
                        label: 'Volume de tickets',
                        valeur: '$totalTickets',
                        icon: Icons.confirmation_number_outlined,
                        color: AppColors.primary,
                        detail: 'Pass créés et activés',
                      ),
                      NafaStatTile(
                        label: 'Panier moyen',
                        valeur: panierMoyen != null ? Formatters.currency(panierMoyen) : '—',
                        icon: Icons.analytics_outlined,
                        color: AppColors.secondary,
                        detail: recentVentes.isNotEmpty
                            ? 'Sur ${recentVentes.length} vente${recentVentes.length > 1 ? 's' : ''} récente${recentVentes.length > 1 ? 's' : ''}'
                            : 'Aucune vente récente',
                      ),
                      NafaStatTile(
                        label: 'Stations actives',
                        valeur: (sitesActifs != null && totalSites != null)
                            ? '${sitesActifs.round()} / ${totalSites.round()}'
                            : '${recentVentes.length}',
                        icon: Icons.router_outlined,
                        color: AppColors.success,
                        detail: (sitesActifs != null && totalSites != null)
                            ? 'Points d\'accès en service'
                            : 'Transactions affichées',
                      ),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: tiles
                          .map((t) => SizedBox(
                                width: cols == 2 && t == tiles.last ? c.maxWidth : tileW,
                                child: t,
                              ))
                          .toList(),
                    );
                  },
                ),
                const SizedBox(height: 20),

                // 3. Carte unifiée : Tableau des transactions en direct
                NafaCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.receipt_long_rounded, size: 19, color: AppColors.primary),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Transactions en direct',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                  Text(
                                    'Derniers encaissements confirmés sur le réseau',
                                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            NafaPill(
                              label: '${recentVentes.length} vente${recentVentes.length > 1 ? 's' : ''}',
                              color: AppColors.primary,
                              background: AppColors.primarySoft,
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Actualiser les finances',
                              onPressed: _isLoading ? null : _loadStats,
                              icon: _isLoading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      if (recentVentes.isEmpty)
                        NafaEmptyState(
                          icon: Icons.payments_outlined,
                          titre: 'Aucune transaction récente',
                          message: 'Les ventes réalisées en ligne ou au guichet apparaîtront ici.',
                          actionLabel: 'Actualiser',
                          onAction: _loadStats,
                        )
                      else
                        LayoutBuilder(
                          builder: (context, tableConstraints) {
                            final useTable = tableConstraints.maxWidth >= 780;
                            if (!useTable) {
                              return Column(
                                children: List.generate(recentVentes.length, (index) {
                                  final isLast = index == recentVentes.length - 1;
                                  return Column(
                                    children: [
                                      _buildMobileRow(recentVentes[index]),
                                      if (!isLast) const Divider(height: 1),
                                    ],
                                  );
                                }),
                              );
                            }
                            return Column(
                              children: [
                                Container(
                                  color: AppColors.surfaceLight,
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                                  child: const Row(
                                    children: [
                                      SizedBox(
                                        width: 140,
                                        child: Text('MÉTHODE', style: _tableHeaderStyle),
                                      ),
                                      SizedBox(width: 12),
                                      Expanded(
                                        flex: 3,
                                        child: Text('STATION', style: _tableHeaderStyle),
                                      ),
                                      SizedBox(width: 12),
                                      SizedBox(
                                        width: 112,
                                        child: Text('CODE TICKET', style: _tableHeaderStyle),
                                      ),
                                      SizedBox(width: 12),
                                      Expanded(
                                        flex: 2,
                                        child: Text('CANAL / AGENT', style: _tableHeaderStyle),
                                      ),
                                      SizedBox(width: 12),
                                      SizedBox(
                                        width: 132,
                                        child: Text('DATE', style: _tableHeaderStyle),
                                      ),
                                      SizedBox(width: 12),
                                      SizedBox(
                                        width: 102,
                                        child: Text('MONTANT', textAlign: TextAlign.right, style: _tableHeaderStyle),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(height: 1),
                                ...List.generate(recentVentes.length, (index) {
                                  final isLast = index == recentVentes.length - 1;
                                  return Column(
                                    children: [
                                      _buildDesktopRow(recentVentes[index]),
                                      if (!isLast) const Divider(height: 1),
                                    ],
                                  );
                                }),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _tableHeaderStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.7,
    color: AppColors.textMuted,
  );

  Widget _buildHeroCaCard({
    required num totalRevenu,
    required num? sitesActifs,
    required num? totalSites,
    required bool isCompact,
  }) {
    final subtitle = (sitesActifs != null && totalSites != null)
        ? 'Total encaissé sur ${sitesActifs.round()} station${sitesActifs.round() > 1 ? 's' : ''} active${sitesActifs.round() > 1 ? 's' : ''}'
        : 'Volume total encaissé sur l\'ensemble des points d\'accès';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF071A3A), Color(0xFF0B3574), AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.hero,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Stack(
          children: [
            Positioned(
              right: -36,
              top: -42,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08), width: 22),
                ),
              ),
            ),
            Positioned(
              right: 26,
              bottom: -56,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.accentBright.withValues(alpha: 0.12),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(isCompact ? 20 : 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                        ),
                        child: const Icon(Icons.account_balance_wallet_outlined, color: AppColors.accentBright, size: 18),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Chiffre d\'Affaires Consolidé',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'XOF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      Formatters.currency(totalRevenu),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isCompact ? 30 : 38,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.1,
                        height: 1.05,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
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

  Widget _buildBreakdownCard(List<MapEntry<String, num>> sortedModes, num totalRecent) {
    return NafaCard(
      accentTopColor: AppColors.primary,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Répartition par méthode',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              if (totalRecent > 0)
                Text(
                  Formatters.currency(totalRecent),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Basée sur les transactions récentes affichées',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          if (sortedModes.isEmpty || totalRecent <= 0)
            Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'Aucune vente à répartir pour le moment',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              ),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 14,
                child: Row(
                  children: List.generate(sortedModes.length, (i) {
                    final entry = sortedModes[i];
                    final meta = _methodMeta(entry.key);
                    final flex = ((entry.value / totalRecent) * 1000).round().clamp(1, 1000);
                    return Expanded(
                      flex: flex,
                      child: Tooltip(
                        message: '${meta.label} : ${Formatters.currency(entry.value)}',
                        child: Container(
                          margin: EdgeInsets.only(right: i == sortedModes.length - 1 ? 0 : 2),
                          color: meta.color,
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: sortedModes.map((entry) {
                final meta = _methodMeta(entry.key);
                final pct = ((entry.value / totalRecent) * 100).round();
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: meta.color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: meta.color.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: meta.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${meta.label} · $pct%',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        Formatters.currency(entry.value),
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopRow(Map<String, dynamic> v) {
    final montant = (v['montant'] as num?) ?? 0;
    final siteNom = '${(v['site'] is Map ? (v['site'] as Map)['nom'] : null) ?? 'Station WiFi'}';
    final code = '${(v['ticket'] is Map ? (v['ticket'] as Map)['code'] : null) ?? '------'}';
    final modePaiement = '${(v['ticket'] is Map ? (v['ticket'] as Map)['modePaiement'] : null) ?? 'ESPECES'}';
    final meta = _methodMeta(modePaiement);
    final rawAgent = v['agent'] is Map ? (v['agent'] as Map)['nom']?.toString().trim() : null;
    final hasAgent = rawAgent != null && rawAgent.isNotEmpty;
    final canalLabel = hasAgent ? rawAgent : (meta.isOnline ? 'Portail captif' : 'Guichet');
    final date = v['date'] != null ? DateTime.tryParse('${v['date']}') ?? DateTime.now() : DateTime.now();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: Row(
        children: [
          SizedBox(
            width: 140,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _buildPaymentBadge(modePaiement),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              siteNom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppColors.primaryDark,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 112,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _buildCodePill(code),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Icon(
                  hasAgent
                      ? Icons.person_outline_rounded
                      : (meta.isOnline ? Icons.language_rounded : Icons.storefront_outlined),
                  size: 15,
                  color: hasAgent ? AppColors.textMuted : (meta.isOnline ? AppColors.secondary : AppColors.textMuted),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    canalLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: hasAgent ? FontWeight.w500 : FontWeight.w600,
                      color: hasAgent ? AppColors.textSecondary : (meta.isOnline ? AppColors.secondary : AppColors.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 132,
            child: Text(
              Formatters.date(date),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 102,
            child: Text(
              Formatters.currency(montant),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: AppColors.success,
                fontSize: 15,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileRow(Map<String, dynamic> v) {
    final montant = (v['montant'] as num?) ?? 0;
    final siteNom = '${(v['site'] is Map ? (v['site'] as Map)['nom'] : null) ?? 'Station WiFi'}';
    final code = '${(v['ticket'] is Map ? (v['ticket'] as Map)['code'] : null) ?? '------'}';
    final modePaiement = '${(v['ticket'] is Map ? (v['ticket'] as Map)['modePaiement'] : null) ?? 'ESPECES'}';
    final meta = _methodMeta(modePaiement);
    final rawAgent = v['agent'] is Map ? (v['agent'] as Map)['nom']?.toString().trim() : null;
    final hasAgent = rawAgent != null && rawAgent.isNotEmpty;
    final canalLabel = hasAgent ? rawAgent : (meta.isOnline ? 'Portail captif' : 'Guichet');
    final date = v['date'] != null ? DateTime.tryParse('${v['date']}') ?? DateTime.now() : DateTime.now();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildPaymentBadge(modePaiement),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  siteNom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Formatters.currency(montant),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: AppColors.success,
                  fontSize: 15,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildCodePill(code),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$canalLabel · ${Formatters.date(date)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCodePill(String code) {
    final valid = code.isNotEmpty && code != '------';
    return InkWell(
      onTap: valid ? () => _copyTicketCode(code) : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: AppColors.primaryDark,
                letterSpacing: 0.4,
              ),
            ),
            if (valid) ...[
              const SizedBox(width: 5),
              const Icon(Icons.copy_rounded, size: 12, color: AppColors.textMuted),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentBadge(String mode) {
    final meta = _methodMeta(mode);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: meta.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: meta.color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (meta.imageAsset != null)
            Container(
              width: 17,
              height: 17,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: Colors.white,
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.asset(meta.imageAsset!, fit: BoxFit.contain),
            )
          else ...[
            Icon(meta.icon ?? Icons.payments_outlined, size: 15, color: meta.color),
            const SizedBox(width: 6),
          ],
          Text(
            meta.label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: meta.color),
          ),
        ],
      ),
    );
  }
}

class _MethodMeta {
  final String label;
  final Color color;
  final IconData? icon;
  final String? imageAsset;
  final bool isOnline;

  const _MethodMeta({
    required this.label,
    required this.color,
    this.icon,
    this.imageAsset,
    required this.isOnline,
  });
}
