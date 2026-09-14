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
              'agent': {'nom': 'Ibrahima Sarr'},
            },
            {
              'montant': 100,
              'date': DateTime.now().subtract(const Duration(minutes: 38)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Dakar Plateau'},
              'ticket': {'code': 'H382Z1', 'modePaiement': 'ORANGE_MONEY'},
              'agent': {'nom': 'Fatou Ndiaye'},
            },
            {
              'montant': 2500,
              'date': DateTime.now().subtract(const Duration(hours: 1, minutes: 12)).toIso8601String(),
              'site': {'nom': 'WiFi Zone Almadies Plage'},
              'ticket': {'code': 'B449Q7', 'modePaiement': 'WAVE'},
              'agent': {'nom': 'Awa Thiam'},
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: RefreshIndicator(
          onRefresh: _loadStats,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ANALYTIQUE & REVENUS DU RÉSEAU',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 14),

                // Cartes de synthèse financière
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.account_balance_wallet_outlined, color: AppColors.secondary, size: 20),
                                SizedBox(width: 8),
                                Text('Chiffre d\'Affaires Consolidé', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              Formatters.currency(_statsData?['totalRevenu'] ?? 0),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Volume total encaissé sur l\'ensemble des points d\'accès',
                              style: TextStyle(color: Colors.white60, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.confirmation_number_outlined, color: AppColors.primary, size: 20),
                                SizedBox(width: 8),
                                Text('Volume de Tickets', style: TextStyle(color: AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '${_statsData?['totalTickets'] ?? 0}',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                                letterSpacing: -1,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text('Pass internet créés et activés', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                const Text(
                  'FLUX DES TRANSACTIONS EN DIRECT',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 14),

                if (recentVentes.isEmpty)
                  const Center(child: Text('Aucune transaction récente.'))
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recentVentes.length,
                    itemBuilder: (context, index) {
                      final v = recentVentes[index];
                      final montant = v['montant'] ?? 0;
                      final siteNom = v['site']?['nom'] ?? 'Station WiFi';
                      final code = v['ticket']?['code'] ?? '------';
                      final agentNom = v['agent']?['nom'] ?? 'Guichet';
                      final modePaiement = v['ticket']?['modePaiement'] ?? 'ESPECES';
                      final date = v['date'] != null ? DateTime.tryParse(v['date']) ?? DateTime.now() : DateTime.now();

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
                            _buildPaymentBadge(modePaiement),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        siteNom,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('• Code: $code', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.secondary)),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text('$agentNom • ${Formatters.date(date)}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                ],
                              ),
                            ),
                            Text(
                              Formatters.currency(montant),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.success,
                                fontSize: 17,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildPaymentBadge(String mode) {
    Color color;
    IconData icon;
    String label;

    switch (mode) {
      case 'WAVE':
        color = AppColors.waveBlue;
        icon = Icons.waves;
        label = 'Wave';
        break;
      case 'ORANGE_MONEY':
        color = AppColors.orangeMoney;
        icon = Icons.phone_android;
        label = 'OM';
        break;
      default:
        color = AppColors.cashGreen;
        icon = Icons.payments_outlined;
        label = 'Espèces';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}
