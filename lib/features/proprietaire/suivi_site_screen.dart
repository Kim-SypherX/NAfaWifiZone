import '../../core/api/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/models/profil_model.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/nafa_ui.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/ticket_card.dart';
import '../../shared/widgets/responsive_app_shell.dart';
import '../agent/impression_ticket_widget.dart';
import 'inscription_site_screen.dart';
import 'telechargement_script_screen.dart';
import 'gestion_tickets_tab.dart';
import 'reseau_antennes_tab.dart';
import '../../shared/widgets/profil_form_widget.dart';
import '../../routes/app_router.dart';

class SuiviSiteScreen extends StatefulWidget {
  const SuiviSiteScreen({super.key});

  @override
  State<SuiviSiteScreen> createState() => _SuiviSiteScreenState();
}

class _SuiviSiteScreenState extends State<SuiviSiteScreen> {
  int _currentTab = 0;
  bool _isLoading = false;
  List<SiteModel> _mesSites = [];

  SiteModel? _selectedSiteForSale;
  ProfilModel? _selectedProfilForSale;
  String _modePaiement = 'ESPECES';
  bool _isGeneratingTicket = false;
  TicketModel? _lastGeneratedTicket;

  List<TicketModel> _mesVentes = [];
  bool _isLoadingVentes = false;

  Map<String, dynamic>? _siteStats;
  bool _isLoadingStats = false;

  String _siteFilter = 'ALL';
  String _siteSearch = '';
  final _siteSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchMesSites();
  }

  @override
  void dispose() {
    _siteSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchMesSites() async {
    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(Endpoints.sites);
      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['sites'] ?? [];
        final parsed = list.map((item) => SiteModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
        setState(() {
          _mesSites = parsed;
          if (_mesSites.isNotEmpty) {
            _selectedSiteForSale = _mesSites.firstWhere(
              (s) => s.isOnline,
              orElse: () => _mesSites.first,
            );
            if (_selectedSiteForSale!.profils.isNotEmpty) {
              _selectedProfilForSale = _selectedSiteForSale!.profils.first;
            }
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _mesSites = []);
      _erreur(e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchMesVentes() async {
    setState(() => _isLoadingVentes = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(
        Endpoints.tickets,
        queryParameters: {
          if (_selectedSiteForSale != null) 'siteId': _selectedSiteForSale!.id,
          'limit': 50,
        },
      );

      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['tickets'] ?? [];
        setState(() {
          _mesVentes = list.map((item) => TicketModel.fromJson(Map<String, dynamic>.from(item as Map))).toList();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _mesVentes = []);
      _erreur(e);
    } finally {
      if (mounted) setState(() => _isLoadingVentes = false);
    }
  }

  Future<void> _fetchStats() async {
    if (_selectedSiteForSale == null) return;
    setState(() => _isLoadingStats = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(Endpoints.statsSite(_selectedSiteForSale!.id));
      if (response.statusCode == 200 && response.data['success'] == true) {
        setState(() {
          _siteStats = response.data['stats'];
        });
      }
    } catch (e) {
      // Pas de chiffres inventés : les statistiques restent vides
      if (mounted) setState(() => _siteStats = null);
      _erreur(e);
    } finally {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  Future<void> _genererTicketDirect() async {
    if (_selectedSiteForSale == null || _selectedProfilForSale == null) return;
    setState(() => _isGeneratingTicket = true);

    final auth = context.read<AuthService>();
    try {
      final response = await auth.apiClient.post(
        Endpoints.genererTicket,
        data: {
          'siteId': _selectedSiteForSale!.id,
          'profilId': _selectedProfilForSale!.id,
          'modePaiement': _modePaiement,
        },
      );

      if (response.statusCode == 201 && response.data['success'] == true) {
        final brut = Map<String, dynamic>.from(response.data['ticket'] as Map);
        // L'API renvoie { ticket: { ticket, qrCode } }
        final ticket = TicketModel.fromJson(
          brut['ticket'] is Map ? Map<String, dynamic>.from(brut['ticket'] as Map) : brut,
        );
        setState(() {
          _lastGeneratedTicket = ticket;
        });
        if (mounted) {
          _showTicketDialog(ticket);
        }
      }
    } catch (e) {
      _erreur(e);
    } finally {
      if (mounted) setState(() => _isGeneratingTicket = false);
    }
  }

  void _erreur(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: AppColors.danger, content: Text(ApiClient.messageErreur(e))),
    );
  }

  void _showTicketDialog(TicketModel ticket) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Ticket Créé avec Succès',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: TicketCard(
            ticket: ticket,
            compact: true,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Fermer', style: TextStyle(color: AppColors.textSecondary)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ticket.isCommissionVente
                    ? OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: AppColors.error,
                              content: Text('Impression refusée : Ce ticket est sous le modèle Commission sur vente.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.print_disabled, size: 16, color: AppColors.error),
                        label: const Text('Impression Refusée', style: TextStyle(color: AppColors.error), overflow: TextOverflow.ellipsis),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.error),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      )
                    : ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          ImpressionTicketWidget.printTicket(context, ticket);
                        },
                        icon: const Icon(Icons.print, size: 16),
                        label: const Text('Imprimer Ticket', overflow: TextOverflow.ellipsis),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();

    return ResponsiveAppShell(
      title: const ['Mes stations', 'Tickets', 'Vente directe', 'Mes ventes', 'Statistiques', 'Réseau et antennes'][_currentTab.clamp(0, 5)],
      subtitle: const [
        'Vos points d\'accès WiFi et leur état',
        'Stock, génération et impression des tickets',
        'Encaisser un client au guichet',
        'Historique de vos ventes',
        'Recettes et formules les plus vendues',
        'Antennes et liens radio de vos stations',
      ][_currentTab.clamp(0, 5)],
      roleLabel: 'Propriétaire',
      roleColor: AppColors.success,
      userName: auth.currentUser?.nom ?? 'Propriétaire',
      currentIndex: _currentTab,
      onIndexChanged: (index) {
        setState(() => _currentTab = index);
        if (index == 3) _fetchMesVentes();
        if (index == 4) _fetchStats();
      },
      onLogout: () async {
        await auth.logout();
        if (context.mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(AppRouter.login, (route) => false);
        }
      },
      onRefresh: () {
        if (_currentTab == 0) _fetchMesSites();
        if (_currentTab == 1) _fetchMesSites();
        if (_currentTab == 2) _fetchMesSites();
        if (_currentTab == 3) _fetchMesVentes();
        if (_currentTab == 4) _fetchStats();
      },
      items: const [
        NavShellItem(icon: Icons.router_outlined, activeIcon: Icons.router, label: 'Mes stations', shortLabel: 'Stations'),
        NavShellItem(icon: Icons.confirmation_number_outlined, activeIcon: Icons.confirmation_number, label: 'Tickets'),
        NavShellItem(icon: Icons.point_of_sale_outlined, activeIcon: Icons.point_of_sale, label: 'Vente directe', shortLabel: 'Caisse'),
        NavShellItem(icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long, label: 'Mes ventes', shortLabel: 'Ventes'),
        NavShellItem(icon: Icons.bar_chart_outlined, activeIcon: Icons.bar_chart, label: 'Statistiques', shortLabel: 'Stats'),
        NavShellItem(icon: Icons.hub_outlined, activeIcon: Icons.hub, label: 'Réseau et antennes', shortLabel: 'Réseau'),
      ],
      body: IndexedStack(
        index: _currentTab,
        children: [
          _buildSitesTab(),
          GestionTicketsTab(
            selectedSite: _selectedSiteForSale ?? (_mesSites.isNotEmpty ? _mesSites.first : null),
            sites: _mesSites,
            onSiteChanged: (site) {
              setState(() {
                _selectedSiteForSale = site;
                if (site.profils.isNotEmpty) {
                  _selectedProfilForSale = site.profils.first;
                }
              });
            },
            onRefreshRequested: _fetchMesSites,
            onGoToVenteDirecte: () => setState(() => _currentTab = 2),
          ),
          _buildGuichetVenteTab(),
          _buildHistoriqueVentesTab(),
          _buildStatsTab(),
          ReseauAntennesTab(sites: _mesSites),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1 : MES STATIONS
  // ==========================================
  void _copyTunnelIp(String ip) {
    Clipboard.setData(ClipboardData(text: ip));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.primaryDark,
        content: Text('Adresse IP copiée : $ip'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatLastSeen(DateTime? dt) {
    if (dt == null) return 'Jamais vu';
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative || diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    return 'Il y a ${diff.inDays} j';
  }

  Widget _buildSiteFilterPill(String code, String label, int count) {
    final selected = _siteFilter == code;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _siteFilter = code),
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? AppColors.primary : AppColors.border),
            boxShadow: selected ? AppShadows.glow(AppColors.primary) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected ? Colors.white.withValues(alpha: 0.22) : AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSitesTab() {
    if (_isLoading && _mesSites.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final isWide = MediaQuery.sizeOf(context).width >= 820;
    final onlineCount = _mesSites.where((s) => s.statut == SiteStatus.actif && s.joignable).length;
    final offlineCount = _mesSites.where((s) => s.statut == SiteStatus.actif && !s.joignable).length;
    final pendingCount = _mesSites.where((s) => s.statut != SiteStatus.actif).length;
    final totalTickets = _mesSites.fold<int>(0, (acc, s) => acc + s.ticketsCount);
    final totalVentes = _mesSites.fold<int>(0, (acc, s) => acc + s.ventesCount);

    final query = _siteSearch.trim().toLowerCase();
    final filteredSites = _mesSites.where((s) {
      final matchesFilter = switch (_siteFilter) {
        'ONLINE' => s.statut == SiteStatus.actif && s.joignable,
        'OFFLINE' => s.statut == SiteStatus.actif && !s.joignable,
        'PENDING' => s.statut != SiteStatus.actif,
        _ => true,
      };
      final matchesSearch = query.isEmpty ||
          s.nom.toLowerCase().contains(query) ||
          (s.adresse?.toLowerCase().contains(query) ?? false) ||
          (s.tunnelIp?.toLowerCase().contains(query) ?? false);
      return matchesFilter && matchesSearch;
    }).toList();

    Future<void> openNewSite() async {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const InscriptionSiteScreen()),
      );
      _fetchMesSites();
    }

    return RefreshIndicator(
      onRefresh: _fetchMesSites,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: isWide ? 28 : 16, vertical: 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1240),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Hero parc réseau
                Container(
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
                          top: -48,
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
                          right: 60,
                          bottom: -58,
                          child: Container(
                            width: 110,
                            height: 110,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.accentBright.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.all(isWide ? 24 : 18),
                          child: LayoutBuilder(
                            builder: (context, heroC) {
                              final compact = heroC.maxWidth < 580;
                              final identity = Row(
                                children: [
                                  Container(
                                    width: compact ? 46 : 54,
                                    height: compact ? 46 : 54,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                    ),
                                    child: Icon(
                                      Icons.wifi_tethering_rounded,
                                      color: AppColors.accentBright,
                                      size: compact ? 24 : 28,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Parc de Points d\'Accès WiFi',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: compact ? 16.5 : 19,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$onlineCount en ligne · $offlineCount hors ligne'
                                          '${pendingCount > 0 ? ' · $pendingCount en attente' : ''}',
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.8),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );

                              final addBtn = ElevatedButton.icon(
                                onPressed: openNewSite,
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Nouveau point d\'accès'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.primaryDark,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                                  textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                ),
                              );

                              if (compact) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [identity, const SizedBox(height: 16), addBtn],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: identity),
                                  const SizedBox(width: 16),
                                  addBtn,
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Bandeau KPI synthétique
                LayoutBuilder(
                  builder: (context, c) {
                    final cols = c.maxWidth >= 860 ? 4 : 2;
                    const gap = 14.0;
                    final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
                    final tiles = [
                      NafaStatTile(
                        label: 'Stations enregistrées',
                        valeur: '${_mesSites.length}',
                        icon: Icons.router_outlined,
                        color: AppColors.primary,
                        detail: pendingCount > 0
                            ? '$pendingCount en attente du script'
                            : 'Toutes configurées',
                      ),
                      NafaStatTile(
                        label: 'En ligne',
                        valeur: '$onlineCount',
                        icon: Icons.wifi_rounded,
                        color: AppColors.success,
                        detail: 'Connectées sur WireGuard',
                      ),
                      NafaStatTile(
                        label: 'Hors ligne',
                        valeur: '$offlineCount',
                        icon: Icons.portable_wifi_off_rounded,
                        color: offlineCount > 0 ? AppColors.danger : AppColors.textMuted,
                        detail: offlineCount > 0 ? 'Aucun signal récent' : 'Tous joignables',
                      ),
                      NafaStatTile(
                        label: 'Tickets du parc',
                        valeur: '$totalTickets',
                        icon: Icons.confirmation_number_outlined,
                        color: AppColors.secondary,
                        detail: '$totalVentes vente${totalVentes > 1 ? 's' : ''} réalisée${totalVentes > 1 ? 's' : ''}',
                      ),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: tiles.map((t) => SizedBox(width: tileW, child: t)).toList(),
                    );
                  },
                ),
                const SizedBox(height: 20),

                // 3. Barre de recherche et filtres
                LayoutBuilder(
                  builder: (context, c) {
                    final compact = c.maxWidth < 740;
                    final searchField = TextField(
                      controller: _siteSearchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Rechercher une station, quartier ou IP...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textMuted),
                        suffixIcon: _siteSearch.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _siteSearchCtrl.clear();
                                  setState(() => _siteSearch = '');
                                },
                              )
                            : null,
                        isDense: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onChanged: (val) => setState(() => _siteSearch = val),
                    );

                    final filters = SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildSiteFilterPill('ALL', 'Toutes', _mesSites.length),
                          const SizedBox(width: 8),
                          _buildSiteFilterPill('ONLINE', 'En ligne', onlineCount),
                          const SizedBox(width: 8),
                          _buildSiteFilterPill('OFFLINE', 'Hors ligne', offlineCount),
                          if (pendingCount > 0) ...[
                            const SizedBox(width: 8),
                            _buildSiteFilterPill('PENDING', 'En attente', pendingCount),
                          ],
                        ],
                      ),
                    );

                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [searchField, const SizedBox(height: 12), filters],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 14),
                        filters,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // 4. Grille responsive des stations (2 colonnes sur bureau)
                if (_mesSites.isEmpty)
                  NafaCard(
                    child: NafaEmptyState(
                      icon: Icons.router_outlined,
                      titre: 'Aucun point d\'accès enregistré',
                      message: 'Ajoutez votre première station MikroTik pour générer son script de configuration.',
                      actionLabel: 'Actualiser',
                      onAction: _fetchMesSites,
                    ),
                  )
                else if (filteredSites.isEmpty)
                  NafaCard(
                    child: NafaEmptyState(
                      icon: Icons.search_off_rounded,
                      titre: 'Aucune station trouvée',
                      message: 'Aucune station ne correspond à vos filtres actuels.',
                      actionLabel: 'Réinitialiser les filtres',
                      onAction: () {
                        _siteSearchCtrl.clear();
                        setState(() {
                          _siteSearch = '';
                          _siteFilter = 'ALL';
                        });
                      },
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, gridC) {
                      final cols = gridC.maxWidth >= 820 ? 2 : 1;
                      const gap = 16.0;
                      final cardW = cols == 1 ? gridC.maxWidth : (gridC.maxWidth - gap) / 2;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: filteredSites
                            .map((site) => SizedBox(width: cardW, child: _buildSiteListItem(site)))
                            .toList(),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSiteListItem(SiteModel site) {
    final isPending = site.statut != SiteStatus.actif;
    final isReachable = !isPending && site.joignable;
    final statusColor = isPending
        ? AppColors.warning
        : isReachable
            ? AppColors.success
            : AppColors.danger;

    void selectSiteAndGo(int tab) {
      setState(() {
        _selectedSiteForSale = site;
        if (site.profils.isNotEmpty) {
          _selectedProfilForSale = site.profils.first;
        }
        _currentTab = tab;
      });
    }

    void openScript() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TelechargementScriptScreen(
            siteId: site.id,
            siteNom: site.nom,
            adresse: isPending ? site.adresse : null,
            subnetOctet: isPending ? site.subnetOctet : null,
            profils: isPending
                ? site.profils
                    .map((p) => ProfilFormData(
                          nom: p.nom,
                          duree: p.duree,
                          debit: p.debit,
                          prix: p.prix,
                        ))
                    .toList()
                : null,
          ),
        ),
      );
    }

    return NafaCard(
      hoverable: true,
      accentTopColor: statusColor,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // En-tête : icône coordonnée au statut + nom/adresse + pill statut
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            statusColor.withValues(alpha: 0.16),
                            statusColor.withValues(alpha: 0.06),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: statusColor.withValues(alpha: 0.24)),
                      ),
                      child: Icon(
                        isPending
                            ? Icons.hourglass_top_rounded
                            : (isReachable ? Icons.router_rounded : Icons.router_outlined),
                        color: statusColor,
                        size: 22,
                      ),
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
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: AppColors.primaryDark,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            site.adresse?.isNotEmpty == true ? site.adresse! : 'Adresse non renseignée',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildStatusPill(site),
                  ],
                ),
                const SizedBox(height: 14),

                // Pastilles techniques séparées et aérées (IP copiable, formules, tickets, dernier signal)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    InkWell(
                      onTap: site.tunnelIp != null ? () => _copyTunnelIp(site.tunnelIp!) : null,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.vpn_lock_rounded, size: 14, color: AppColors.secondary),
                            const SizedBox(width: 6),
                            Text(
                              site.tunnelIp ?? 'IP en attente',
                              style: const TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryDark,
                              ),
                            ),
                            if (site.tunnelIp != null) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.copy_rounded, size: 12, color: AppColors.textMuted),
                            ],
                          ],
                        ),
                      ),
                    ),
                    _buildMetaChip(
                      Icons.local_offer_outlined,
                      '${site.profils.length} formule${site.profils.length > 1 ? 's' : ''}',
                    ),
                    _buildMetaChip(
                      Icons.confirmation_number_outlined,
                      '${site.ticketsCount} ticket${site.ticketsCount > 1 ? 's' : ''}',
                    ),
                    if (!isPending)
                      _buildMetaChip(
                        Icons.schedule_rounded,
                        _formatLastSeen(site.lastSeenAt),
                        color: isReachable ? AppColors.success : AppColors.textMuted,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Pied de carte : actions propres et hiérarchisées
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: isPending
                ? SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: openScript,
                      icon: const Icon(Icons.terminal_rounded, size: 16),
                      label: const Text(
                        'Télécharger le script MikroTik (.rsc)',
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.warning,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 360) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => selectSiteAndGo(1),
                                    icon: const Icon(Icons.confirmation_number_outlined, size: 15),
                                    label: const Text('Tickets'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => selectSiteAndGo(2),
                                    icon: const Icon(Icons.point_of_sale_outlined, size: 15),
                                    label: const Text('Caisse'),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: openScript,
                              icon: const Icon(Icons.code_rounded, size: 15),
                              label: const Text('Script .rsc'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                              ),
                            ),
                          ],
                        );
                      }

                      return Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => selectSiteAndGo(1),
                            icon: const Icon(Icons.confirmation_number_outlined, size: 15),
                            label: const Text('Tickets'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => selectSiteAndGo(2),
                            icon: const Icon(Icons.point_of_sale_outlined, size: 15),
                            label: const Text('Vente directe'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: openScript,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textSecondary,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.code_rounded, size: 15),
                            label: const Text('Script .rsc', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetaChip(IconData icon, String label, {Color? color}) {
    final c = color ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: c),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(SiteModel site) {
    // Validée ne veut pas dire joignable : on se fie au dernier signal du routeur
    if (site.statut != SiteStatus.actif) {
      return const NafaPill.warning('En attente');
    }
    if (site.joignable) {
      return const NafaPill.success('En ligne', pulse: true);
    }
    return const NafaPill.danger('Hors ligne');
  }

  // ==========================================
  // TAB 2 : GUICHET DE VENTE DIRECTE
  // ==========================================
  Widget _buildGuichetVenteTab() {
    final availableProfils = _selectedSiteForSale?.profils ?? [];

    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 16.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sélecteur de point d'accès
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.router, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedSiteForSale?.id,
                      isExpanded: true,
                      dropdownColor: AppColors.surfaceElevated,
                      items: _mesSites.map((site) {
                        return DropdownMenuItem<String>(
                          value: site.id,
                          child: Text(
                            site.statut == SiteStatus.actif ? site.nom : '${site.nom} (${site.statutDisplayName})',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        );
                      }).toList(),
                      onChanged: (newSiteId) {
                        final site = _mesSites.firstWhere((s) => s.id == newSiteId);
                        setState(() {
                          _selectedSiteForSale = site;
                          if (site.profils.isNotEmpty) {
                            _selectedProfilForSale = site.profils.first;
                          }
                        });
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          const Text(
            '1. SÉLECTIONNEZ LE PASS CLIENT',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
          ),
          const SizedBox(height: 14),

          if (availableProfils.isEmpty)
            const Center(child: Text('Aucune formule tarifaire configurée pour cette station.'))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: MediaQuery.sizeOf(context).width > 900
                    ? 4
                    : (MediaQuery.sizeOf(context).width > 600 ? 3 : (MediaQuery.sizeOf(context).width < 340 ? 1 : 2)),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: MediaQuery.sizeOf(context).width < 450 ? 1.25 : 1.55,
              ),
              itemCount: availableProfils.length,
              itemBuilder: (context, index) {
                final p = availableProfils[index];
                final isSelected = _selectedProfilForSale?.id == p.id;

                return InkWell(
                  onTap: () => setState(() => _selectedProfilForSale = p),
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primarySoft : AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? AppColors.primary : AppColors.border,
                        width: isSelected ? 2 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.25),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              p.formattedDuree,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary),
                            ),
                            if (isSelected) const Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Débit: ${p.debit}',
                            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppColors.secondary),
                          ),
                        ),
                        Text(
                          Formatters.currency(p.prix),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primaryDark,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 28),

          const Text(
            '2. MODE D\'ENCAISSEMENT',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
          ),
          const SizedBox(height: 14),

          Row(
            children: [
              _buildPaymentOption('Espèces', 'ESPECES', icon: Icons.payments_outlined, color: AppColors.cashGreen),
              const SizedBox(width: 8),
              _buildPaymentOption('Wave', 'WAVE', imageAsset: 'assets/images/wave.png', color: AppColors.waveBlue),
              const SizedBox(width: 8),
              _buildPaymentOption('Orange', 'ORANGE_MONEY', imageAsset: 'assets/images/orange_money.jpg', color: AppColors.orangeMoney),
              const SizedBox(width: 8),
              _buildPaymentOption('Moov', 'MOOV_MONEY', imageAsset: 'assets/images/moov_money.jpg', color: AppColors.primaryDark),
            ],
          ),
          const SizedBox(height: 28),

          // Bouton d'action
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _isGeneratingTicket ? null : _genererTicketDirect,
              icon: _isGeneratingTicket
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.confirmation_number_outlined),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _isGeneratingTicket
                      ? 'Inscription sur le routeur Mikrotik...'
                      : 'Encaisser ${Formatters.currency(_selectedProfilForSale?.prix ?? 0)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),

          if (_lastGeneratedTicket != null) ...[
            const SizedBox(height: 32),
            const Text(
              'DERNIER TICKET ÉMIS',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
            ),
            const SizedBox(height: 12),
            TicketCard(
              ticket: _lastGeneratedTicket!,
              onPrint: () => ImpressionTicketWidget.printTicket(context, _lastGeneratedTicket!),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentOption(String label, String value, {IconData? icon, String? imageAsset, required Color color}) {
    final isSelected = _modePaiement == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _modePaiement = value),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.15) : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? color : AppColors.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (imageAsset != null)
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    imageAsset,
                    fit: BoxFit.contain,
                    errorBuilder: (ctx, err, stack) => Icon(icon ?? Icons.payments_outlined, size: 20, color: isSelected ? color : AppColors.textSecondary),
                  ),
                )
              else
                Icon(icon ?? Icons.payments_outlined, size: 22, color: isSelected ? color : AppColors.textSecondary),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? color : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 3 : HISTORIQUE DES VENTES
  // ==========================================
  Widget _buildHistoriqueVentesTab() {
    final totalEncaisse = _mesVentes.fold<double>(0, (sum, t) => sum + (t.profil?.prix ?? 0));

    return RefreshIndicator(
      onRefresh: _fetchMesVentes,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 16.0 : 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total Encaissé (Mes Sites)', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      const SizedBox(height: 4),
                      Text(
                        Formatters.currency(totalEncaisse),
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.success),
                      ),
                    ],
                  ),
                  Text(
                    '${_mesVentes.length} tickets émis',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              'HISTORIQUE DES VENTES RÉCENTES',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
            ),
            const SizedBox(height: 14),

            if (_isLoadingVentes)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (_mesVentes.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Center(child: Text('Aucune vente enregistrée sur vos stations.')),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _mesVentes.length,
                itemBuilder: (context, index) {
                  final ticket = _mesVentes[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.wifi, color: AppColors.primary, size: 20),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    ticket.code,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: AppColors.secondary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text('(${ticket.modePaiement})', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${ticket.siteNom ?? "Station"} • ${ticket.profil?.nom ?? "Pass"} • ${Formatters.date(ticket.createdAt)}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          Formatters.currency(ticket.profil?.prix ?? 0),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.success),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: Icon(
                            ticket.isCommissionVente ? Icons.print_disabled : Icons.print,
                            size: 20,
                            color: ticket.isCommissionVente ? AppColors.error : AppColors.textMuted,
                          ),
                          tooltip: ticket.isCommissionVente ? 'Impression refusée (Commission vente)' : 'Réimprimer',
                          onPressed: () => ImpressionTicketWidget.printTicket(context, ticket),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 4 : STATISTIQUES FINANCIÈRES
  // ==========================================
  Widget _buildStatsTab() {
    if (_isLoadingStats) return const Center(child: CircularProgressIndicator());

    final repartition = (_siteStats?['repartitionProfils'] as List?) ?? [];
    final isMobile = MediaQuery.sizeOf(context).width < 550;
    final total = _siteStats?['chiffreAffairesTotal'] ?? 0;
    final aujourdhui = _siteStats?['chiffreAffairesAujourdhui'] ?? 0;
    final ventes = repartition.fold<num>(0, (s, e) => s + ((e['count'] ?? 0) as num));
    final caMax = repartition.fold<num>(1, (m, e) {
      final ca = (e['chiffreAffaires'] ?? 0) as num;
      return ca > m ? ca : m;
    });

    final tuiles = [
      NafaStatTile(label: 'Recettes du jour', valeur: Formatters.currency(aujourdhui), icon: Icons.today_rounded, color: AppColors.success),
      NafaStatTile(label: 'Recettes totales', valeur: Formatters.currency(total), icon: Icons.account_balance_wallet_outlined),
      NafaStatTile(label: 'Tickets vendus', valeur: '$ventes', icon: Icons.confirmation_number_outlined, color: AppColors.secondary),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _selectedSiteForSale?.nom ?? 'Ma station',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          if (isMobile)
            ...tuiles.expand((t) => [t, const SizedBox(height: 10)])
          else
            Row(
              children: [
                for (var k = 0; k < tuiles.length; k++) ...[
                  if (k > 0) const SizedBox(width: 14),
                  Expanded(child: tuiles[k]),
                ],
              ],
            ),
          const SizedBox(height: 28),
          const Text('Formules les plus vendues', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
          const SizedBox(height: 12),
          if (repartition.isEmpty)
            const NafaCard(
              child: NafaEmptyState(
                icon: Icons.bar_chart_rounded,
                titre: 'Pas encore de vente',
                message: 'Les recettes de cette station apparaîtront ici dès la première vente.',
              ),
            )
          else
            NafaCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Column(
                children: [
                  for (var k = 0; k < repartition.length; k++) ...[
                    if (k > 0) const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${repartition[k]['nom'] ?? 'Formule'}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.primaryDark),
                                ),
                              ),
                              Text(
                                '${repartition[k]['count'] ?? 0} vendu(s)',
                                style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                Formatters.currency(repartition[k]['chiffreAffaires'] ?? 0),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.primaryDark),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: (((repartition[k]['chiffreAffaires'] ?? 0) as num) / caMax).toDouble(),
                              minHeight: 8,
                              backgroundColor: AppColors.surfaceElevated,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
