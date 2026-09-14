import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import 'inscription_site_screen.dart';
import 'telechargement_script_screen.dart';

class SuiviSiteScreen extends StatefulWidget {
  const SuiviSiteScreen({super.key});

  @override
  State<SuiviSiteScreen> createState() => _SuiviSiteScreenState();
}

class _SuiviSiteScreenState extends State<SuiviSiteScreen> {
  bool _isLoading = false;
  List<SiteModel> _mesSites = [];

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
        setState(() {
          _mesSites = list.map((item) => SiteModel.fromJson(item)).toList();
        });
      }
    } catch (_) {
      // Données de simulation pour le propriétaire
      setState(() {
        _mesSites = [
          SiteModel(
            id: 'site-proprio-1',
            nom: 'WiFi Zone Dakar Plateau',
            adresse: 'Av. Pompidou, Dakar',
            subnetOctet: 10,
            statut: SiteStatus.actif,
            tunnelIp: '10.99.10.2/30',
            ticketsCount: 85,
            ventesCount: 85,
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
          ),
        ];
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Espace Propriétaire', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              auth.currentUser?.nom ?? 'Propriétaire',
              style: const TextStyle(fontSize: 12, color: AppColors.textMutedLight),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
            onPressed: _fetchMesSites,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: () => auth.logout(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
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

            // Actions selon le statut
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
                        'Configuration Mikrotik en attente. Téléchargez le script pour activer le site.',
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
                  Text(
                    site.lastSeenAt != null
                        ? 'En ligne (${Formatters.date(site.lastSeenAt!)})'
                        : 'Signal actif',
                    style: const TextStyle(fontSize: 12, color: AppColors.success),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
