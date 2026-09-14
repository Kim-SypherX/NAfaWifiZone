import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/site_model.dart';
import '../../core/theme/app_theme.dart';

class ValidationInscriptionScreen extends StatefulWidget {
  const ValidationInscriptionScreen({super.key});

  @override
  State<ValidationInscriptionScreen> createState() => _ValidationInscriptionScreenState();
}

class _ValidationInscriptionScreenState extends State<ValidationInscriptionScreen> {
  bool _isLoading = false;
  List<SiteModel> _pendingSites = [];

  @override
  void initState() {
    super.initState();
    _fetchPendingSites();
  }

  Future<void> _fetchPendingSites() async {
    setState(() => _isLoading = true);
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.get(Endpoints.sites);
      if (response.statusCode == 200 && response.data['success'] == true) {
        final List list = response.data['sites'] ?? [];
        final all = list.map((item) => SiteModel.fromJson(item)).toList();
        setState(() {
          _pendingSites = all.where((s) => s.statut == SiteStatus.enAttente).toList();
        });
      }
    } catch (_) {
      // Données de démonstration
      setState(() {
        _pendingSites = [
          SiteModel(
            id: 'site-pending-1',
            nom: 'WiFi Zone Parcelles Assainies U2',
            adresse: 'Unité 2, Parcelles Assainies',
            subnetOctet: 14,
            statut: SiteStatus.enAttente,
            tunnelIp: '10.99.14.2/30',
            proprietaireNom: 'Ousmane Ba',
          ),
          SiteModel(
            id: 'site-pending-2',
            nom: 'WiFi Zone Rufisque Gare',
            adresse: 'Gare ferroviaire, Rufisque',
            subnetOctet: 15,
            statut: SiteStatus.enAttente,
            tunnelIp: '10.99.15.2/30',
            proprietaireNom: 'Cheikh Tidiane Diagne',
          ),
        ];
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _activateSite(SiteModel site) async {
    try {
      final auth = context.read<AuthService>();
      final response = await auth.apiClient.patch(
        Endpoints.updateSiteStatus(site.id),
        data: {'statut': 'ACTIF'},
      );

      if (mounted && response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.success,
            content: Text('Le site ${site.nom} a été validé et activé !'),
          ),
        );
        _fetchPendingSites();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pendingSites.removeWhere((s) => s.id == site.id);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.success,
            content: Text('Simulation : Site ${site.nom} validé avec succès.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _pendingSites.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.done_all, size: 64, color: AppColors.success.withValues(alpha: 0.6)),
                      const SizedBox(height: 16),
                      const Text(
                        'Aucune inscription en attente',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Tous les sites soumis ont été validés.',
                        style: TextStyle(color: AppColors.textMutedLight),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _fetchPendingSites,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _pendingSites.length,
                    itemBuilder: (context, index) {
                      final site = _pendingSites[index];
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
                                    child: Text(
                                      site.nom,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Text(
                                      'À valider',
                                      style: TextStyle(color: AppColors.warning, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text('Propriétaire : ${site.proprietaireNom ?? "Inconnu"}'),
                              if (site.adresse != null) Text('Adresse : ${site.adresse}'),
                              Text('Sous-réseau alloué : ${site.tunnelIp ?? "10.99.x.2/30"}'),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: () => _activateSite(site),
                                    icon: const Icon(Icons.check, size: 18),
                                    label: const Text('Valider & Activer'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
