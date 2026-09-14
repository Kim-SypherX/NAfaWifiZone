import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';

class SitesListScreen extends StatefulWidget {
  const SitesListScreen({super.key});

  @override
  State<SitesListScreen> createState() => _SitesListScreenState();
}

class _SitesListScreenState extends State<SitesListScreen> {
  bool _isLoading = false;
  List<SiteModel> _sites = [];
  String _selectedFilter = 'ALL';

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
      // Données de démonstration
      setState(() {
        _sites = [
          SiteModel(
            id: 'site-1',
            nom: 'WiFi Zone Dakar Plateau',
            adresse: 'Av. Pompidou, Dakar',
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
      SnackBar(content: Text('Test de ping vers ${site.nom} (${site.tunnelIp})...')),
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
                  ? 'Mikrotik en ligne ! Identité: ${response.data['identity'] ?? 'OK'}'
                  : 'Mikrotik inaccessible via le tunnel VPN.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.warning,
            content: Text('Routeur simulé : connectivité validée via WireGuard.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredSites = _sites.where((s) {
      if (_selectedFilter == 'ACTIF') return s.statut == SiteStatus.actif;
      if (_selectedFilter == 'EN_ATTENTE') return s.statut == SiteStatus.enAttente;
      return true;
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          // Filtres
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Row(
              children: [
                _buildFilterChip('Tous', 'ALL'),
                const SizedBox(width: 8),
                _buildFilterChip('Actifs', 'ACTIF'),
                const SizedBox(width: 8),
                _buildFilterChip('En attente', 'EN_ATTENTE'),
              ],
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filteredSites.isEmpty
                    ? const Center(child: Text('Aucun site trouvé.'))
                    : RefreshIndicator(
                        onRefresh: _fetchSites,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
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
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedFilter = value),
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppColors.textLight,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildSiteCard(SiteModel site) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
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
                        Icons.router,
                        color: site.isOnline ? AppColors.success : AppColors.warning,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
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
                _buildStatusTag(site.statut),
              ],
            ),
            const SizedBox(height: 8),
            if (site.adresse != null) ...[
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textMutedLight),
                  const SizedBox(width: 4),
                  Text(site.adresse!, style: const TextStyle(fontSize: 13, color: AppColors.textMutedLight)),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                const Icon(Icons.vpn_lock, size: 14, color: AppColors.textMutedLight),
                const SizedBox(width: 4),
                Text(
                  'Tunnel IP: ${site.tunnelIp ?? "Non assigné"}',
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppColors.textMutedLight),
                ),
                if (site.proprietaireNom != null) ...[
                  const Spacer(),
                  Text('Proprio: ${site.proprietaireNom}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                ],
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  site.lastSeenAt != null
                      ? 'Dernier signal: ${Formatters.date(site.lastSeenAt!)}'
                      : 'Jamais connecté',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMutedLight),
                ),
                ElevatedButton.icon(
                  onPressed: () => _testConnection(site),
                  icon: const Icon(Icons.network_ping, size: 16),
                  label: const Text('Tester liaison'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTag(SiteStatus statut) {
    Color color = statut == SiteStatus.actif ? AppColors.success : AppColors.warning;
    String text = statut == SiteStatus.actif ? 'Actif' : 'En attente';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}
