import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';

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
        setState(() {
          _statsData = response.data['stats'];
        });
      }
    } catch (_) {
      // Données de simulation si backend indisponible
      setState(() {
        _statsData = {
          'totalSites': 4,
          'sitesActifs': 3,
          'totalTickets': 328,
          'totalRevenu': 114500,
          'recentVentes': [
            {
              'montant': 500,
              'date': DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Dakar Plateau'},
              'ticket': {'code': 'K892M4', 'modePaiement': 'ESPECES'},
              'agent': {'nom': 'Fatou Ndiaye'},
            },
            {
              'montant': 250,
              'date': DateTime.now().subtract(const Duration(minutes: 18)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Médina Marché'},
              'ticket': {'code': 'P741X9', 'modePaiement': 'WAVE'},
              'agent': {'nom': 'Moussa Sene'},
            },
            {
              'montant': 100,
              'date': DateTime.now().subtract(const Duration(minutes: 42)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Dakar Plateau'},
              'ticket': {'code': 'H382Z1', 'modePaiement': 'ORANGE_MONEY'},
              'agent': {'nom': 'Fatou Ndiaye'},
            },
          ],
        };
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final recentVentes = (_statsData?['recentVentes'] as List?) ?? [];

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Statistiques Globales',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            // Cartes de synthèse financière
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
                            Formatters.currency(_statsData?['totalRevenu'] ?? 0),
                            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Volume de Tickets', style: TextStyle(color: AppColors.textMutedLight, fontSize: 12)),
                          const SizedBox(height: 6),
                          Text(
                            '${_statsData?['totalTickets'] ?? 0} vendus',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            const Text(
              'Ventes Récentes en Direct',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            if (recentVentes.isEmpty)
              const Center(child: Text('Aucune vente enregistrée pour le moment.'))
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: recentVentes.length,
                itemBuilder: (context, index) {
                  final v = recentVentes[index];
                  final montant = v['montant'] ?? 0;
                  final siteNom = v['site']?['nom'] ?? 'Site inconnu';
                  final code = v['ticket']?['code'] ?? '------';
                  final agentNom = v['agent']?['nom'] ?? 'Guichet';
                  final modePaiement = v['ticket']?['modePaiement'] ?? 'ESPECES';
                  final date = v['date'] != null ? DateTime.tryParse(v['date']) ?? DateTime.now() : DateTime.now();

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                        child: const Icon(Icons.confirmation_number_outlined, color: AppColors.primary),
                      ),
                      title: Text('$siteNom • Code: $code', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      subtitle: Text('$agentNom ($modePaiement) • ${Formatters.date(date)}', style: const TextStyle(fontSize: 12)),
                      trailing: Text(
                        Formatters.currency(montant),
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 15),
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
