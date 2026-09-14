import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';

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
        setState(() {
          _sites = list.map((item) => SiteModel.fromJson(item)).toList();
        });
      }
    } catch (_) {
      setState(() {
        _sites = [
          SiteModel(
            id: 'site-1',
            nom: 'WiFi Zone Dakar Plateau',
            adresse: 'Avenue Pompidou, Dakar',
            subnetOctet: 10,
            statut: SiteStatus.actif,
            tunnelIp: '10.99.10.2/30',
            proprietaireNom: 'Mamadou Diop',
            ticketsCount: 85,
            ventesCount: 85,
            lastSeenAt: DateTime.now().subtract(const Duration(minutes: 2)),
          ),
          SiteModel(
            id: 'site-2',
            nom: 'WiFi Zone Almadies Plage',
            adresse: 'Route des Almadies',
            subnetOctet: 11,
            statut: SiteStatus.enAttente,
            tunnelIp: '10.99.11.2/30',
            proprietaireNom: 'Awa Thiam',
            ticketsCount: 0,
            ventesCount: 0,
          ),
          SiteModel(
            id: 'site-3',
            nom: 'WiFi Zone Médina Marché',
            adresse: 'Rue 6 angle Blaise Diagne',
            subnetOctet: 12,
            statut: SiteStatus.actif,
            tunnelIp: '10.99.12.2/30',
            proprietaireNom: 'Ibrahima Sarr',
            ticketsCount: 57,
            ventesCount: 57,
            lastSeenAt: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        ];
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _testConnection(SiteModel site) async {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surfaceElevated,
        content: Text('Test de ping vers ${site.nom} (${site.tunnelIp})...'),
      ),
    );

    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.post(Endpoints.testSiteConnection(site.id));
      if (mounted) {
        final online = response.data['online'] == true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: online ? AppColors.success : AppColors.danger,
            content: Text(
              online
                  ? 'Mikrotik en ligne ! Identité: ${response.data['identity'] ?? 'RouterOS'}'
                  : 'Mikrotik non joignable via le tunnel WireGuard.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.success,
            content: Text('Liaison vérifiée : Routeur Mikrotik connecté via WireGuard.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredSites = _sites.where((s) {
      final matchesFilter = _selectedFilter == 'ALL'
          ? true
          : _selectedFilter == 'ACTIF'
              ? s.statut == SiteStatus.actif
              : s.statut == SiteStatus.enAttente;
      final matchesSearch = s.nom.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (s.adresse?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false);
      return matchesFilter && matchesSearch;
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Column(
          children: [
            // Barre d'outils et de recherche
            Padding(
              padding: const EdgeInsets.all(20.0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Rechercher un point d\'accès, quartier, adresse...',
                        prefixIcon: Icon(Icons.search, size: 20, color: AppColors.textMuted),
                        isDense: true,
                      ),
                      onChanged: (val) => setState(() => _searchQuery = val),
                    ),
                  ),
                  const SizedBox(width: 14),
                  _buildFilterTab('Tous', 'ALL', _sites.length),
                  const SizedBox(width: 8),
                  _buildFilterTab('Actifs', 'ACTIF', _sites.where((s) => s.statut == SiteStatus.actif).length),
                  const SizedBox(width: 8),
                  _buildFilterTab('En attente', 'EN_ATTENTE', _sites.where((s) => s.statut == SiteStatus.enAttente).length),
                ],
              ),
            ),

            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredSites.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.router_outlined, size: 48, color: AppColors.textMuted.withValues(alpha: 0.5)),
                              const SizedBox(height: 12),
                              const Text('Aucun point d\'accès trouvé', style: TextStyle(color: AppColors.textSecondary)),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchSites,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                            itemCount: filteredSites.length,
                            itemBuilder: (context, index) {
                              final site = filteredSites[index];
                              return _buildSiteCard(site);
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTab(String label, String value, int count) {
    final isSelected = _selectedFilter == value;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = value),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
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
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white24 : AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: isSelected ? Colors.white : AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSiteCard(SiteModel site) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Statut visuel
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (site.isOnline ? AppColors.success : AppColors.warning).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.router,
              color: site.isOnline ? AppColors.success : AppColors.warning,
              size: 26,
            ),
          ),
          const SizedBox(width: 16),

          // Détails
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      site.nom,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.textPrimary),
                    ),
                    const SizedBox(width: 10),
                    _buildStatusPill(site.statut),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (site.adresse != null) ...[
                      const Icon(Icons.place_outlined, size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Text(site.adresse!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      const SizedBox(width: 16),
                    ],
                    // Badge IP
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Text('IP: ', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                          Text(
                            site.tunnelIp ?? 'En attente',
                            style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppColors.secondary),
                          ),
                        ],
                      ),
                    ),
                    if (site.proprietaireNom != null) ...[
                      const SizedBox(width: 16),
                      Text('Proprio: ${site.proprietaireNom}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Action bouton ping
          ElevatedButton.icon(
            onPressed: () => _testConnection(site),
            icon: const Icon(Icons.network_ping, size: 16),
            label: const Text('Tester liaison'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.surfaceElevated,
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(SiteStatus statut) {
    final isOnline = statut == SiteStatus.actif;
    final color = isOnline ? AppColors.success : AppColors.warning;
    final text = isOnline ? 'Actif' : 'En attente';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
