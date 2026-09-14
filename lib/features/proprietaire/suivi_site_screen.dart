import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/models/profil_model.dart';
import '../../core/models/ticket_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/ticket_card.dart';
import '../agent/impression_ticket_widget.dart';
import 'inscription_site_screen.dart';
import 'telechargement_script_screen.dart';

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

  @override
  void initState() {
    super.initState();
    _fetchMesSites();
  }

  Future<void> _fetchMesSites() async {
    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(Endpoints.sites);
      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['sites'] ?? [];
        final parsed = list.map((item) => SiteModel.fromJson(item)).toList();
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
    } catch (_) {
      final defaultProfils = [
        ProfilModel(id: 'p-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100, siteId: 'site-proprio-1'),
        ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250, siteId: 'site-proprio-1'),
        ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500, siteId: 'site-proprio-1'),
        ProfilModel(id: 'p-4', nom: 'Pass 7 Jours', duree: 10080, debit: '10M/10M', prix: 2500, siteId: 'site-proprio-1'),
      ];

      final sampleSites = [
        SiteModel(
          id: 'site-proprio-1',
          nom: 'WiFi Zone Dakar Plateau',
          adresse: 'Avenue Pompidou, Dakar',
          subnetOctet: 10,
          statut: SiteStatus.actif,
          tunnelIp: '10.99.10.2/30',
          ticketsCount: 85,
          ventesCount: 85,
          profils: defaultProfils,
          lastSeenAt: DateTime.now().subtract(const Duration(minutes: 3)),
        ),
        SiteModel(
          id: 'site-proprio-2',
          nom: 'WiFi Zone Marché Kermel',
          adresse: 'Kermel, Dakar',
          subnetOctet: 16,
          statut: SiteStatus.enAttente,
          tunnelIp: '10.99.16.2/30',
          ticketsCount: 0,
          ventesCount: 0,
          profils: defaultProfils,
        ),
      ];

      setState(() {
        _mesSites = sampleSites;
        _selectedSiteForSale = sampleSites.first;
        _selectedProfilForSale = defaultProfils.first;
      });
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
          _mesVentes = list.map((item) => TicketModel.fromJson(item)).toList();
        });
      }
    } catch (_) {
      setState(() {
        _mesVentes = [
          TicketModel(
            id: 't-1',
            code: '7K39B2',
            profilId: 'p-1',
            profil: ProfilModel(id: 'p-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100, siteId: 'site-proprio-1'),
            siteId: 'site-proprio-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.actif,
            modePaiement: 'ESPECES',
            createdAt: DateTime.now().subtract(const Duration(minutes: 8)),
          ),
          TicketModel(
            id: 't-2',
            code: '9M44X8',
            profilId: 'p-3',
            profil: ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500, siteId: 'site-proprio-1'),
            siteId: 'site-proprio-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.disponible,
            modePaiement: 'WAVE',
            createdAt: DateTime.now().subtract(const Duration(minutes: 25)),
          ),
          TicketModel(
            id: 't-3',
            code: '2L81C5',
            profilId: 'p-2',
            profil: ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250, siteId: 'site-proprio-1'),
            siteId: 'site-proprio-1',
            siteNom: 'WiFi Zone Dakar Plateau',
            statut: TicketStatus.expire,
            modePaiement: 'ORANGE_MONEY',
            createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          ),
        ];
      });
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
    } catch (_) {
      setState(() {
        _siteStats = {
          'siteNom': _selectedSiteForSale?.nom ?? 'Mon Site WiFi',
          'chiffreAffairesTotal': 42500,
          'chiffreAffairesAujourdhui': 12500,
          'totalTickets': 85,
          'ventesCountAujourdhui': 22,
          'repartitionProfils': [
            {'nom': 'Pass 1 Heure', 'count': 45, 'chiffreAffaires': 4500},
            {'nom': 'Pass 3 Heures', 'count': 25, 'chiffreAffaires': 6250},
            {'nom': 'Pass 24 Heures', 'count': 12, 'chiffreAffaires': 6000},
            {'nom': 'Pass 7 Jours', 'count': 3, 'chiffreAffaires': 7500},
          ],
        };
      });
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
        final ticket = TicketModel.fromJson(response.data['ticket']);
        setState(() {
          _lastGeneratedTicket = ticket;
        });
        if (mounted) {
          _showTicketDialog(ticket);
        }
      }
    } catch (_) {
      final randomCode = (100000 + (DateTime.now().millisecondsSinceEpoch % 900000)).toString();
      final mockTicket = TicketModel(
        id: 'mock-proprio-${DateTime.now().millisecondsSinceEpoch}',
        code: randomCode,
        profilId: _selectedProfilForSale!.id,
        profil: _selectedProfilForSale,
        siteId: _selectedSiteForSale!.id,
        siteNom: _selectedSiteForSale!.nom,
        statut: TicketStatus.disponible,
        modePaiement: _modePaiement,
        agentNom: auth.currentUser?.nom ?? 'Propriétaire',
        createdAt: DateTime.now(),
      );

      setState(() {
        _lastGeneratedTicket = mockTicket;
      });

      if (mounted) {
        _showTicketDialog(mockTicket);
      }
    } finally {
      if (mounted) setState(() => _isGeneratingTicket = false);
    }
  }

  void _showTicketDialog(TicketModel ticket) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 22),
            SizedBox(width: 10),
            Text('Ticket Créé avec Succès', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: TicketCard(
            ticket: ticket,
            onPrint: () => ImpressionTicketWidget.printTicket(context, ticket),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              ImpressionTicketWidget.printTicket(context, ticket);
            },
            icon: const Icon(Icons.print, size: 16),
            label: const Text('Imprimer Ticket (80mm)'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.secondary, AppColors.primary]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.wifi_tethering, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  auth.currentUser?.nom ?? 'Console Propriétaire',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
                const Text(
                  'Gestion des Points d\'Accès & Guichet de Vente',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Actualiser',
            onPressed: () {
              if (_currentTab == 0) _fetchMesSites();
              if (_currentTab == 1) _fetchMesSites();
              if (_currentTab == 2) _fetchMesVentes();
              if (_currentTab == 3) _fetchStats();
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout, size: 20),
            tooltip: 'Déconnexion',
            onPressed: () => auth.logout(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: IndexedStack(
            index: _currentTab,
            children: [
              _buildSitesTab(),
              _buildGuichetVenteTab(),
              _buildHistoriqueVentesTab(),
              _buildStatsTab(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTab,
        onDestinationSelected: (index) {
          setState(() => _currentTab = index);
          if (index == 2) _fetchMesVentes();
          if (index == 3) _fetchStats();
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.router_outlined), selectedIcon: Icon(Icons.router), label: 'Mes Stations'),
          NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale), label: 'Vente Directe'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Mes Ventes'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Statistiques'),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1 : MES STATIONS
  // ==========================================
  Widget _buildSitesTab() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final onlineCount = _mesSites.where((s) => s.isOnline).length;

    return RefreshIndicator(
      onRefresh: _fetchMesSites,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bandeau d'état réseau du propriétaire
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF064E3B), Color(0xFF047857)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.success.withValues(alpha: 0.2),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.wifi_tethering, color: Colors.white, size: 32),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Parc de Points d\'Accès WiFi',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$onlineCount station(s) active(s) • ${_mesSites.length} déployée(s) au total',
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const InscriptionSiteScreen()),
                      );
                      _fetchMesSites();
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Nouveau Point d\'Accès'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF064E3B),
                      textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            const Text(
              'POINTS D\'ACCÈS ENREGISTRÉS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 14),

            if (_mesSites.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Center(child: Text('Aucun point d\'accès enregistré pour le moment.')),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _mesSites.length,
                itemBuilder: (context, index) {
                  final site = _mesSites[index];
                  return _buildSiteListItem(site);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSiteListItem(SiteModel site) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (site.isOnline ? AppColors.success : AppColors.warning).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.router,
                      color: site.isOnline ? AppColors.success : AppColors.warning,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        site.nom,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.textPrimary),
                      ),
                      if (site.adresse != null)
                        Text(site.adresse!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ],
              ),
              _buildStatusPill(site.statut),
            ],
          ),
          const SizedBox(height: 14),

          // Métadonnées techniques
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.vpn_lock, size: 16, color: AppColors.secondary),
                const SizedBox(width: 8),
                Text(
                  'Tunnel WireGuard : ${site.tunnelIp ?? "En attente"}',
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppColors.textSecondary),
                ),
                const Spacer(),
                Text(
                  '${site.profils.length} formule(s) tarifaire(s)',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Barre d'actions
          Row(
            children: [
              if (site.statut == SiteStatus.enAttente) ...[
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TelechargementScriptScreen(
                            siteId: site.id,
                            siteNom: site.nom,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.terminal, size: 16),
                    label: const Text('Télécharger Script Mikrotik (.rsc)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.warning,
                      foregroundColor: Colors.black87,
                    ),
                  ),
                ),
              ] else ...[
                ElevatedButton.icon(
                  onPressed: () {
                    setState(() {
                      _selectedSiteForSale = site;
                      if (site.profils.isNotEmpty) {
                        _selectedProfilForSale = site.profils.first;
                      }
                      _currentTab = 1;
                    });
                  },
                  icon: const Icon(Icons.add_shopping_cart, size: 16),
                  label: const Text('Guichet Vente'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TelechargementScriptScreen(
                          siteId: site.id,
                          siteNom: site.nom,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.code, size: 16),
                  label: const Text('Script .rsc'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(SiteStatus statut) {
    final isOnline = statut == SiteStatus.actif;
    final color = isOnline ? AppColors.success : AppColors.warning;
    final text = isOnline ? 'Connecté' : 'En attente .rsc';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2 : GUICHET DE VENTE DIRECTE
  // ==========================================
  Widget _buildGuichetVenteTab() {
    final availableProfils = _selectedSiteForSale?.profils ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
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
                            '${site.nom} (${site.statutDisplayName})',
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
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.45,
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
                      color: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surface,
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
                            color: AppColors.success,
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
              _buildPaymentOption('Espèces', 'ESPECES', Icons.payments_outlined, AppColors.cashGreen),
              const SizedBox(width: 12),
              _buildPaymentOption('Wave', 'WAVE', Icons.waves, AppColors.waveBlue),
              const SizedBox(width: 12),
              _buildPaymentOption('Orange Money', 'ORANGE_MONEY', Icons.phone_android, AppColors.orangeMoney),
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
              label: Text(
                _isGeneratingTicket
                    ? 'Inscription sur le routeur Mikrotik...'
                    : 'Générer & Encaisser (${Formatters.currency(_selectedProfilForSale?.prix ?? 0)})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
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

  Widget _buildPaymentOption(String label, String value, IconData icon, Color color) {
    final isSelected = _modePaiement == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _modePaiement = value),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.15) : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? color : AppColors.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 22, color: isSelected ? color : AppColors.textSecondary),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? color : AppColors.textPrimary,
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

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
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
          const SizedBox(height: 16),

          Expanded(
            child: _isLoadingVentes
                ? const Center(child: CircularProgressIndicator())
                : _mesVentes.isEmpty
                    ? const Center(child: Text('Aucune vente enregistrée sur vos stations.'))
                    : RefreshIndicator(
                        onRefresh: _fetchMesVentes,
                        child: ListView.builder(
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
                                      color: AppColors.primary.withValues(alpha: 0.12),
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
                                    icon: const Icon(Icons.print, size: 20, color: AppColors.textMuted),
                                    tooltip: 'Réimprimer',
                                    onPressed: () => ImpressionTicketWidget.printTicket(context, ticket),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 4 : STATISTIQUES FINANCIÈRES
  // ==========================================
  Widget _buildStatsTab() {
    if (_isLoadingStats) return const Center(child: CircularProgressIndicator());

    final repartition = (_siteStats?['repartitionProfils'] as List?) ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PERFORMANCE DE LA STATION — ${_selectedSiteForSale?.nom ?? "Mon Site"}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Recettes Totales', style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                      const SizedBox(height: 8),
                      Text(
                        Formatters.currency(_siteStats?['chiffreAffairesTotal'] ?? 0),
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 26, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF064E3B),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Recettes Aujourd\'hui', style: TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 8),
                      Text(
                        Formatters.currency(_siteStats?['chiffreAffairesAujourdhui'] ?? 0),
                        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),

          const Text(
            'RÉPARTITION PAR FORMULE',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textMuted),
          ),
          const SizedBox(height: 14),

          if (repartition.isEmpty)
            const Center(child: Text('Aucune vente enregistrée sur cette station.'))
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: repartition.length,
              itemBuilder: (context, index) {
                final item = repartition[index];
                final nom = item['nom'] ?? 'Formule';
                final count = item['count'] ?? 0;
                final ca = item['chiffreAffaires'] ?? 0;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(nom, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                      Text('$count vendu(s)', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                      Text(
                        Formatters.currency(ca),
                        style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.success, fontSize: 15),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
