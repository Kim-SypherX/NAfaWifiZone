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

  // États pour la vente directe (Propriétaire = Agent)
  SiteModel? _selectedSiteForSale;
  ProfilModel? _selectedProfilForSale;
  String _modePaiement = 'ESPECES';
  bool _isGeneratingTicket = false;
  TicketModel? _lastGeneratedTicket;

  // États pour l'historique des ventes
  List<TicketModel> _mesVentes = [];
  bool _isLoadingVentes = false;

  // États pour les statistiques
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
      // Données de simulation pour le propriétaire
      final defaultProfils = [
        ProfilModel(id: 'p-1', nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100, siteId: 'site-proprio-1'),
        ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250, siteId: 'site-proprio-1'),
        ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500, siteId: 'site-proprio-1'),
        ProfilModel(id: 'p-4', nom: 'Pass 7 Jours', duree: 10080, debit: '5M/5M', prix: 2500, siteId: 'site-proprio-1'),
      ];

      final sampleSites = [
        SiteModel(
          id: 'site-proprio-1',
          nom: 'WiFi Zone Dakar Plateau',
          adresse: 'Av. Pompidou, Dakar',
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
            profil: ProfilModel(id: 'p-3', nom: 'Pass 24 Heures', duree: 1440, debit: '3M/3M', prix: 500, siteId: 'site-proprio-1'),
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
            profil: ProfilModel(id: 'p-2', nom: 'Pass 3 Heures', duree: 180, debit: '2M/2M', prix: 250, siteId: 'site-proprio-1'),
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
      // Simulation locale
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
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success),
            SizedBox(width: 8),
            Text('Ticket Créé & Encaissé !', style: TextStyle(fontSize: 18)),
          ],
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TicketCard(
                ticket: ticket,
                onPrint: () => ImpressionTicketWidget.printTicket(context, ticket),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              ImpressionTicketWidget.printTicket(context, ticket);
            },
            icon: const Icon(Icons.print),
            label: const Text('Imprimer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Espace Propriétaire & Gérant', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              '${auth.currentUser?.nom ?? "Propriétaire"} • Gestion & Ventes',
              style: const TextStyle(fontSize: 12, color: AppColors.textMutedLight),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
            onPressed: () {
              if (_currentTab == 0) _fetchMesSites();
              if (_currentTab == 1) _fetchMesSites();
              if (_currentTab == 2) _fetchMesVentes();
              if (_currentTab == 3) _fetchStats();
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: () => auth.logout(),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentTab,
        children: [
          _buildSitesTab(),
          _buildGuichetVenteTab(),
          _buildHistoriqueVentesTab(),
          _buildStatsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentTab,
        onDestinationSelected: (index) {
          setState(() => _currentTab = index);
          if (index == 2) _fetchMesVentes();
          if (index == 3) _fetchStats();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.router_outlined),
            selectedIcon: Icon(Icons.router),
            label: 'Mes Sites',
          ),
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale),
            label: 'Vente / Tickets',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Mes Ventes',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Statistiques',
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ONGLET 1 : GESTION DES SITES
  // ==========================================
  Widget _buildSitesTab() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _fetchMesSites,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bannière récapitulative
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF065F46), AppColors.success],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Colors.white24,
                    radius: 24,
                    child: Icon(Icons.wifi, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Mes Points d\'Accès WiFi Zone',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          '${_mesSites.where((s) => s.isOnline).length} site(s) actif(s) sur ${_mesSites.length}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Liste de mes Sites',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                  label: const Text('Nouveau Site'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_mesSites.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Text('Vous n\'avez pas encore inscrit de site WiFi.'),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _mesSites.length,
                itemBuilder: (context, index) {
                  final site = _mesSites[index];
                  return _buildProprioSiteCard(site);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProprioSiteCard(SiteModel site) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.wifi_tethering,
                        color: site.isOnline ? AppColors.success : AppColors.warning,
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          site.nom,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (site.isOnline ? AppColors.success : AppColors.warning).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    site.statutDisplayName,
                    style: TextStyle(
                      color: site.isOnline ? AppColors.success : AppColors.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (site.adresse != null)
              Text(site.adresse!, style: const TextStyle(fontSize: 13, color: AppColors.textMutedLight)),
            Text(
              'IP Tunnel : ${site.tunnelIp ?? "En cours d'attribution"}',
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppColors.textMutedLight),
            ),
            const Divider(height: 20),

            if (site.statut == SiteStatus.enAttente) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: AppColors.warning),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Configuration Mikrotik requise. Téléchargez le script pour activer la connexion.',
                        style: TextStyle(fontSize: 12, color: AppColors.warning),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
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
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Télécharger le script Mikrotik (.rsc)'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.warning,
                    foregroundColor: Colors.black87,
                  ),
                ),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${site.ticketsCount} tickets vendus',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        _selectedSiteForSale = site;
                        if (site.profils.isNotEmpty) {
                          _selectedProfilForSale = site.profils.first;
                        }
                        _currentTab = 1; // Basculer sur l'onglet vente
                      });
                    },
                    icon: const Icon(Icons.add_shopping_cart, size: 16),
                    label: const Text('Vendre un ticket'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ==========================================
  // ONGLET 2 : GUICHET DE VENTE DIRECT (PROPRIO = AGENT)
  // ==========================================
  Widget _buildGuichetVenteTab() {
    final availableProfils = _selectedSiteForSale?.profils ?? [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sélecteur de site
          Card(
            color: AppColors.primary.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Site de vente sélectionné :', style: TextStyle(fontSize: 12, color: AppColors.textMutedLight)),
                  const SizedBox(height: 6),
                  if (_mesSites.isEmpty)
                    const Text('Aucun site disponible. Veuillez d\'abord ajouter un site.')
                  else
                    DropdownButtonFormField<String>(
                      value: _selectedSiteForSale?.id,
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.router, color: AppColors.primary),
                      ),
                      items: _mesSites.map((site) {
                        return DropdownMenuItem<String>(
                          value: site.id,
                          child: Text('${site.nom} (${site.statutDisplayName})'),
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          const Text(
            'Formules de connexion disponibles',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          if (availableProfils.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    const Text('Aucun profil tarifaire configuré sur ce site.'),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => setState(() => _currentTab = 0),
                      icon: const Icon(Icons.settings),
                      label: const Text('Gérer les profils du site'),
                    ),
                  ],
                ),
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.35,
              ),
              itemCount: availableProfils.length,
              itemBuilder: (context, index) {
                final p = availableProfils[index];
                final isSelected = _selectedProfilForSale?.id == p.id;

                return InkWell(
                  onTap: () => setState(() => _selectedProfilForSale = p),
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primary.withValues(alpha: 0.12) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? AppColors.primary : AppColors.borderLight,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(p.formattedDuree, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            if (isSelected) const Icon(Icons.check_circle, color: AppColors.primary, size: 18),
                          ],
                        ),
                        Text('Débit : ${p.debit}', style: const TextStyle(fontSize: 11, color: AppColors.textMutedLight)),
                        Text(
                          Formatters.currency(p.prix),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.success),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 20),

          const Text('Mode de Paiement Client', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),

          Row(
            children: [
              _buildPaymentChip('Espèces', 'ESPECES', Icons.money),
              const SizedBox(width: 8),
              _buildPaymentChip('Wave', 'WAVE', Icons.waves),
              const SizedBox(width: 8),
              _buildPaymentChip('Orange Money', 'ORANGE_MONEY', Icons.phone_android),
            ],
          ),
          const SizedBox(height: 24),

          // Bouton d'action Génération & Encaissement
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _isGeneratingTicket ? null : _genererTicketDirect,
              icon: _isGeneratingTicket
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.confirmation_number),
              label: Text(
                _isGeneratingTicket
                    ? 'Création sur le Mikrotik...'
                    : 'Générer & Encaisser (${Formatters.currency(_selectedProfilForSale?.prix ?? 0)})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
            ),
          ),

          if (_lastGeneratedTicket != null) ...[
            const SizedBox(height: 28),
            const Text('Dernier ticket créé :', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TicketCard(
              ticket: _lastGeneratedTicket!,
              onPrint: () => ImpressionTicketWidget.printTicket(context, _lastGeneratedTicket!),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentChip(String label, String value, IconData icon) {
    final isSelected = _modePaiement == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _modePaiement = value),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primaryDark : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.primaryDark : AppColors.borderLight,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: isSelected ? Colors.white : AppColors.textLight),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? Colors.white : AppColors.textLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // ONGLET 3 : HISTORIQUE DES VENTES DU PROPRIO
  // ==========================================
  Widget _buildHistoriqueVentesTab() {
    final totalEncaisse = _mesVentes.fold<double>(
      0,
      (sum, t) => sum + (t.profil?.prix ?? 0),
    );

    return Scaffold(
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AppColors.primary.withValues(alpha: 0.08),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${_mesVentes.length} tickets vendus', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  'Total : ${Formatters.currency(totalEncaisse)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 15),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoadingVentes
                ? const Center(child: CircularProgressIndicator())
                : _mesVentes.isEmpty
                    ? const Center(child: Text('Aucune vente enregistrée sur vos sites.'))
                    : RefreshIndicator(
                        onRefresh: _fetchMesVentes,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _mesVentes.length,
                          itemBuilder: (context, index) {
                            final ticket = _mesVentes[index];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.wifi, color: AppColors.primary, size: 20),
                                ),
                                title: Row(
                                  children: [
                                    Text(
                                      ticket.code,
                                      style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '(${ticket.modePaiement})',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textMutedLight),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  '${ticket.siteNom ?? "Site"} • ${ticket.profil?.nom ?? "Formule"} • ${Formatters.date(ticket.createdAt)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      Formatters.currency(ticket.profil?.prix ?? 0),
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      icon: const Icon(Icons.print, size: 20),
                                      tooltip: 'Réimprimer',
                                      onPressed: () => ImpressionTicketWidget.printTicket(context, ticket),
                                    ),
                                  ],
                                ),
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
  // ONGLET 4 : STATISTIQUES FINANCIÈRES DU PROPRIÉTAIRE
  // ==========================================
  Widget _buildStatsTab() {
    if (_isLoadingStats) return const Center(child: CircularProgressIndicator());

    final repartition = (_siteStats?['repartitionProfils'] as List?) ?? [];

    return RefreshIndicator(
      onRefresh: _fetchStats,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rapport Financier — ${_selectedSiteForSale?.nom ?? "Mes Sites"}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: Card(
                    color: AppColors.primaryDark,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Chiffre d\'Affaires Total', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          const SizedBox(height: 6),
                          Text(
                            Formatters.currency(_siteStats?['chiffreAffairesTotal'] ?? 0),
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Card(
                    color: const Color(0xFF065F46),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Ventes Aujourd\'hui', style: TextStyle(color: Colors.white70, fontSize: 12)),
                          const SizedBox(height: 6),
                          Text(
                            Formatters.currency(_siteStats?['chiffreAffairesAujourdhui'] ?? 0),
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            const Text('Répartition des Ventes par Formule', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),

            if (repartition.isEmpty)
              const Center(child: Text('Aucune donnée de vente pour ce site.'))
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

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                        child: const Icon(Icons.wifi, color: AppColors.primary, size: 20),
                      ),
                      title: Text(nom, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('$count ticket(s) vendu(s)'),
                      trailing: Text(
                        Formatters.currency(ca),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
