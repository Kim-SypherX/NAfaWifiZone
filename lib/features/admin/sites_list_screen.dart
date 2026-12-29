import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/api_client.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/nafa_ui.dart';

class SitesListScreen extends StatefulWidget {
  const SitesListScreen({super.key});

  @override
  State<SitesListScreen> createState() => _SitesListScreenState();
}

class _SitesListScreenState extends State<SitesListScreen> {
  bool _isLoading = false;
  List<SiteModel> _sites = [];
  String _selectedFilter = 'ALL';
  String _searchQuery = '';
  String? _testingSiteId;

  @override
  void initState() {
    super.initState();
    _fetchSites();
  }

  Future<void> _fetchSites() async {
    setState(() => _isLoading = true);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.get(Endpoints.sites);
      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['sites'] ?? [];
        if (!mounted) return;
        setState(() {
          _sites = list.map((item) => SiteModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _sites = []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.danger, content: Text(ApiClient.messageErreur(e))),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _testConnection(SiteModel site) async {
    setState(() => _testingSiteId = site.id);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.post(Endpoints.testSiteConnection(site.id));
      if (!mounted) return;
      final online = response.data['online'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: online ? AppColors.success : AppColors.danger,
          content: Text(
            online
                ? 'MikroTik en ligne ! Identité : ${response.data['identity'] ?? 'RouterOS'} (${site.tunnelIp ?? '-'})'
                : '${site.nom} non joignable via le tunnel WireGuard.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.danger,
          content: Text('Test impossible : ${ApiClient.messageErreur(e)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _testingSiteId = null);
    }
  }

  void _copyIp(String ip) {
    Clipboard.setData(ClipboardData(text: ip));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primaryDark,
        content: Text('Adresse IP copiée : $ip'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actifsCount = _sites.where((s) => s.statut == SiteStatus.actif).length;
    final attenteCount = _sites.where((s) => s.statut == SiteStatus.enAttente).length;

    final filteredSites = _sites.where((s) {
      final matchesFilter = _selectedFilter == 'ALL'
          ? true
          : _selectedFilter == 'ACTIF'
              ? s.statut == SiteStatus.actif
              : s.statut == SiteStatus.enAttente;
      final q = _searchQuery.trim().toLowerCase();
      final matchesSearch = q.isEmpty ||
          s.nom.toLowerCase().contains(q) ||
          (s.adresse?.toLowerCase().contains(q) ?? false) ||
          (s.proprietaireNom?.toLowerCase().contains(q) ?? false) ||
          (s.tunnelIp?.toLowerCase().contains(q) ?? false);
      return matchesFilter && matchesSearch;
    }).toList();

    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return RefreshIndicator(
      onRefresh: _fetchSites,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Bandeau KPI synthétique
                LayoutBuilder(
                  builder: (context, c) {
                    final cols = c.maxWidth >= 700 ? 3 : 2;
                    const gap = 14.0;
                    final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
                    final tiles = [
                      NafaStatTile(
                        label: 'Total routeurs',
                        valeur: '${_sites.length}',
                        icon: Icons.router_rounded,
                        color: AppColors.primary,
                      ),
                      NafaStatTile(
                        label: 'Actifs sur WireGuard',
                        valeur: '$actifsCount',
                        icon: Icons.verified_rounded,
                        color: AppColors.success,
                      ),
                      NafaStatTile(
                        label: 'En attente (.rsc)',
                        valeur: '$attenteCount',
                        icon: Icons.hourglass_top_rounded,
                        color: AppColors.warning,
                      ),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: tiles.map((t) => SizedBox(width: cols == 2 && t == tiles.last ? c.maxWidth : tileW, child: t)).toList(),
                    );
                  },
                ),
                const SizedBox(height: 20),

                // 2. Carte principale : barre d'outils + tableau aligné
                NafaCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Toolbar intégrée
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final compact = constraints.maxWidth < 700;
                            final searchField = TextField(
                              decoration: InputDecoration(
                                hintText: 'Rechercher une station, adresse, propriétaire ou IP...',
                                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textMuted),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close_rounded, size: 18),
                                        onPressed: () => setState(() => _searchQuery = ''),
                                      )
                                    : null,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                fillColor: AppColors.surfaceLight,
                              ),
                              onChanged: (val) => setState(() => _searchQuery = val),
                            );

                            final filterTabs = SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildFilterTab('Tous', 'ALL', _sites.length),
                                  const SizedBox(width: 8),
                                  _buildFilterTab('Actifs', 'ACTIF', actifsCount),
                                  const SizedBox(width: 8),
                                  _buildFilterTab('En attente', 'EN_ATTENTE', attenteCount),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    tooltip: 'Actualiser la liste',
                                    onPressed: _fetchSites,
                                    icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textSecondary),
                                  ),
                                ],
                              ),
                            );

                            if (compact) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [searchField, const SizedBox(height: 12), filterTabs],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: searchField),
                                const SizedBox(width: 14),
                                filterTabs,
                              ],
                            );
                          },
                        ),
                      ),
                      const Divider(height: 1),

                      // Corps du tableau
                      if (_isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 56),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (filteredSites.isEmpty)
                        NafaEmptyState(
                          icon: Icons.router_outlined,
                          titre: 'Aucun routeur trouvé',
                          message: _searchQuery.isNotEmpty
                              ? 'Aucune station ne correspond à « $_searchQuery ».'
                              : 'Les stations inscrites apparaîtront ici.',
                          actionLabel: _searchQuery.isNotEmpty ? 'Réinitialiser le filtre' : 'Actualiser',
                          onAction: () {
                            if (_searchQuery.isNotEmpty) {
                              setState(() {
                                _searchQuery = '';
                                _selectedFilter = 'ALL';
                              });
                            } else {
                              _fetchSites();
                            }
                          },
                        )
                      else if (isWide) ...[
                        // En-têtes de colonnes alignées
                        Container(
                          color: AppColors.surfaceLight,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                          child: const Row(
                            children: [
                              Expanded(flex: 32, child: _ColHeader('Station')),
                              Expanded(flex: 20, child: _ColHeader('Propriétaire')),
                              Expanded(flex: 18, child: _ColHeader('Tunnel WireGuard')),
                              Expanded(flex: 14, child: _ColHeader('Statut')),
                              SizedBox(width: 138, child: Align(alignment: Alignment.centerRight, child: _ColHeader('Action'))),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        ...List.generate(filteredSites.length, (i) {
                          final site = filteredSites[i];
                          return Column(
                            children: [
                              if (i > 0) const Divider(height: 1, indent: 20, endIndent: 20),
                              _buildDesktopRow(site),
                            ],
                          );
                        }),
                      ] else
                        ...List.generate(filteredSites.length, (i) {
                          final site = filteredSites[i];
                          return Column(
                            children: [
                              if (i > 0) const Divider(height: 1),
                              _buildMobileRow(site),
                            ],
                          );
                        }),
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

  Widget _buildFilterTab(String label, String value, int count) {
    final isSelected = _selectedFilter == value;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = value),
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : AppColors.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.22) : AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIpBadge(SiteModel site) {
    final ip = site.tunnelIp;
    if (ip == null || ip.isEmpty) {
      return const Text('En attente', style: TextStyle(fontSize: 12, color: AppColors.textMuted));
    }
    return InkWell(
      onTap: () => _copyIp(ip),
      borderRadius: BorderRadius.circular(7),
      child: Tooltip(
        message: 'Copier l\'IP tunnel',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.primarySoft.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.vpn_lock_rounded, size: 12.5, color: AppColors.primary),
              const SizedBox(width: 5),
              Text(
                ip,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  color: AppColors.primaryGlow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTestButton(SiteModel site, {bool fullWidth = false}) {
    final testing = _testingSiteId == site.id;
    final btn = OutlinedButton.icon(
      onPressed: testing ? null : () => _testConnection(site),
      icon: testing
          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.network_ping_rounded, size: 15),
      label: Text(testing ? 'Test…' : 'Tester'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        backgroundColor: AppColors.primarySoft.withValues(alpha: 0.35),
        side: BorderSide(color: AppColors.primary.withValues(alpha: 0.25)),
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );
    return fullWidth ? SizedBox(width: double.infinity, child: btn) : btn;
  }

  Widget _buildDesktopRow(SiteModel site) {
    final color = site.isOnline ? AppColors.success : AppColors.warning;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _testConnection(site),
        hoverColor: AppColors.primarySoft.withValues(alpha: 0.28),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              // Station + adresse
              Expanded(
                flex: 32,
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.06)],
                        ),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: color.withValues(alpha: 0.22)),
                      ),
                      child: Icon(Icons.router_rounded, color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            site.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.primaryDark),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            site.adresse ?? 'Adresse non renseignée',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Propriétaire
              Expanded(
                flex: 20,
                child: Row(
                  children: [
                    const Icon(Icons.person_outline_rounded, size: 15, color: AppColors.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        site.proprietaireNom ?? '—',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              // Tunnel WireGuard
              Expanded(
                flex: 18,
                child: Align(alignment: Alignment.centerLeft, child: _buildIpBadge(site)),
              ),
              // Statut
              Expanded(
                flex: 14,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: site.statut == SiteStatus.actif
                      ? const NafaPill.success('Actif', pulse: true)
                      : const NafaPill.warning('En attente'),
                ),
              ),
              // Action
              SizedBox(
                width: 138,
                child: Align(alignment: Alignment.centerRight, child: _buildTestButton(site)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileRow(SiteModel site) {
    final color = site.isOnline ? AppColors.success : AppColors.warning;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.router_rounded, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(site.nom, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppColors.primaryDark)),
                    if (site.adresse != null)
                      Text(site.adresse!, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              site.statut == SiteStatus.actif
                  ? const NafaPill.success('Actif', pulse: true)
                  : const NafaPill.warning('En attente'),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildIpBadge(site),
              if (site.proprietaireNom != null)
                Text('Proprio : ${site.proprietaireNom}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 12),
          _buildTestButton(site, fullWidth: true),
        ],
      ),
    );
  }
}

class _ColHeader extends StatelessWidget {
  final String text;
  const _ColHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.9,
        color: AppColors.textMuted,
      ),
    );
  }
}
