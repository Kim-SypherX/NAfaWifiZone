import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api/endpoints.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/utils/formatters.dart';
import '../../shared/widgets/nafa_ui.dart';
import '../../shared/widgets/responsive_app_shell.dart';
import 'sites_list_screen.dart';
import 'validation_inscription_screen.dart';
import 'stats_globales_screen.dart';
import 'paiements_screen.dart';
import '../../routes/app_router.dart';

class DashboardAdminScreen extends StatefulWidget {
  const DashboardAdminScreen({super.key});

  @override
  State<DashboardAdminScreen> createState() => _DashboardAdminScreenState();
}

class _DashboardAdminScreenState extends State<DashboardAdminScreen> {
  int _currentIndex = 0;
  bool _isLoading = false;
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _fetchStats();
  }

  Future<void> _fetchStats() async {
    setState(() => _isLoading = true);
    final auth = context.read<AuthService>();

    try {
      final response = await auth.apiClient.get(Endpoints.statsGlobales);
      if (response.statusCode == 200 && response.data['success'] == true) {
        if (!mounted) return;
        setState(() {
          _stats = response.data['stats'];
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stats = {
          'totalSites': 4,
          'sitesActifs': 3,
          'sitesEnAttente': 1,
          'totalTickets': 328,
          'totalRevenu': 114500,
        };
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();

    final pages = [
      _buildDashboardHome(),
      const SitesListScreen(),
      const ValidationInscriptionScreen(),
      const StatsGlobalesScreen(),
      const PaiementsScreen(),
    ];

    const headers = [
      (title: 'Cockpit Administrateur', subtitle: 'Vue d\'ensemble du réseau et des revenus'),
      (title: 'Routeurs MikroTik', subtitle: 'Supervision des stations actives et des tunnels WireGuard'),
      (title: 'Validations', subtitle: 'Approbation des nouvelles inscriptions de stations'),
      (title: 'Finances & Revenus', subtitle: 'Chiffre d\'affaires consolidé et transactions en direct'),
      (title: 'Paiements Mobile Money', subtitle: 'Suivi SiraPay, passerelle SMS et réconciliation'),
    ];
    final currentHeader = headers[_currentIndex];
    final pendingCount = ((_stats?['sitesEnAttente'] ?? 0) as num).toInt();

    return ResponsiveAppShell(
      title: currentHeader.title,
      subtitle: currentHeader.subtitle,
      roleLabel: 'Administrateur',
      roleColor: AppColors.primary,
      userName: authService.currentUser?.nom ?? 'Admin Central',
      currentIndex: _currentIndex,
      onIndexChanged: (index) => setState(() => _currentIndex = index),
      onLogout: () async {
        await authService.logout();
        if (context.mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil(AppRouter.login, (route) => false);
        }
      },
      onRefresh: _fetchStats,
      actions: [
        Builder(
          builder: (ctx) {
            final isCompact = MediaQuery.sizeOf(ctx).width < 600;
            if (isCompact) {
              return Tooltip(
                message: 'VPN WireGuard Actif',
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
                  ),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.success,
                    ),
                  ),
                ),
              );
            }
            return const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: NafaPill.success('VPN WireGuard Actif', pulse: true),
              ),
            );
          },
        ),
      ],
      items: [
        const NavShellItem(icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard, label: 'Cockpit'),
        const NavShellItem(icon: Icons.router_outlined, activeIcon: Icons.router, label: 'Routeurs'),
        NavShellItem(
          icon: Icons.pending_actions_outlined,
          activeIcon: Icons.pending_actions,
          label: 'Validations',
          badge: pendingCount > 0 ? '$pendingCount' : null,
        ),
        const NavShellItem(icon: Icons.analytics_outlined, activeIcon: Icons.analytics, label: 'Finances'),
        const NavShellItem(icon: Icons.payments_outlined, activeIcon: Icons.payments, label: 'Paiements'),
      ],
      body: pages[_currentIndex],
    );
  }

  Widget _buildDashboardHome() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isMobile = screenWidth < 700;
    final isCompact = screenWidth < 500;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 16.0 : 28.0, vertical: 22.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bandeau principal bleu nuit NafaVision
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.xl - 4),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF071A3A), Color(0xFF0B3574), AppColors.primary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: AppShadows.hero,
                  ),
                  child: Stack(
                    children: [
                      // Anneaux radar décoratifs subtils
                      Positioned(
                        right: -50,
                        top: -50,
                        child: Container(
                          width: 210,
                          height: 210,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white.withValues(alpha: 0.08), width: 1.5),
                          ),
                        ),
                      ),
                      Positioned(
                        right: -12,
                        top: -12,
                        child: Container(
                          width: 134,
                          height: 134,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.accentBright.withValues(alpha: 0.16), width: 1.5),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 40,
                        bottom: -60,
                        child: Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                AppColors.accentBright.withValues(alpha: 0.22),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(isMobile ? 20 : 28),
                        child: Row(
                          children: [
                            Container(
                              padding: EdgeInsets.all(isMobile ? 12 : 16),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                              ),
                              child: Icon(Icons.hub_rounded, size: isMobile ? 28 : 36, color: AppColors.accentBright),
                            ),
                            SizedBox(width: isMobile ? 14 : 22),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            NafaPulseDot(color: Color(0xFF4ADE80), size: 6),
                                            SizedBox(width: 5),
                                            Text(
                                              'RÉSEAU OPÉRATIONNEL · 10.99.0.0/16',
                                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: Colors.white),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Centre de Contrôle Opérationnel',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: isMobile ? 19 : 24,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'Orchestration des routeurs MikroTik RouterOS v7 via WireGuard et encaissements Mobile Money SiraPay.',
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                            if (!isMobile) ...[
                              const SizedBox(width: 20),
                              ElevatedButton.icon(
                                onPressed: () => setState(() => _currentIndex = 1),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.primaryDark,
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: const Icon(Icons.router_rounded, size: 18),
                                label: const Text('Voir les routeurs'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),

              const Text(
                'MÉTRIQUES GLOBALES EN TEMPS RÉEL',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),

              if (_isLoading)
                const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
              else ...[
                GridView(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: screenWidth > 900 ? 4 : 2,
                    crossAxisSpacing: isCompact ? 10 : 14,
                    mainAxisSpacing: isCompact ? 10 : 14,
                    mainAxisExtent: isCompact ? 150 : 165,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildMetricCard(
                      title: 'Total Points d\'Accès',
                      value: '${_stats?['totalSites'] ?? 0}',
                      subtitle: 'Déployés sur le réseau',
                      icon: Icons.router,
                      color: AppColors.info,
                      isCompact: isCompact,
                    ),
                    _buildMetricCard(
                      title: 'Nœuds En Ligne',
                      value: '${_stats?['sitesActifs'] ?? 0}',
                      subtitle: 'Liaison VPN opérationnelle',
                      icon: Icons.check_circle_outline,
                      color: AppColors.success,
                      isCompact: isCompact,
                    ),
                    _buildMetricCard(
                      title: 'Inscriptions En Attente',
                      value: '${_stats?['sitesEnAttente'] ?? 0}',
                      subtitle: 'En attente de script .rsc',
                      icon: Icons.hourglass_top,
                      color: AppColors.warning,
                      isCompact: isCompact,
                    ),
                    _buildMetricCard(
                      title: 'Chiffre d\'Affaires Total',
                      value: Formatters.currency(_stats?['totalRevenu'] ?? 0),
                      subtitle: '${_stats?['totalTickets'] ?? 0} tickets générés',
                      icon: Icons.payments_outlined,
                      color: AppColors.secondary,
                      isCompact: isCompact,
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 32),
              const Text(
                'RACCOURCIS OPÉRATIONNELS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),

              if (isMobile) ...[
                _buildActionTile(
                  title: 'Inventaire des Routeurs',
                  description: 'Superviser les adresses tunnel et exécuter des tests de connectivité',
                  icon: Icons.alt_route,
                  color: AppColors.primary,
                  onTap: () => setState(() => _currentIndex = 1),
                ),
                const SizedBox(height: 12),
                _buildActionTile(
                  title: 'Validation des Nouveaux Nœuds',
                  description: 'Approuver et activer les installations soumises par les propriétaires',
                  icon: Icons.verified_user_outlined,
                  color: AppColors.secondary,
                  onTap: () => setState(() => _currentIndex = 2),
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: _buildActionTile(
                        title: 'Inventaire des Routeurs',
                        description: 'Superviser les adresses tunnel et exécuter des tests de connectivité',
                        icon: Icons.alt_route,
                        color: AppColors.primary,
                        onTap: () => setState(() => _currentIndex = 1),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _buildActionTile(
                        title: 'Validation des Nouveaux Nœuds',
                        description: 'Approuver et activer les installations soumises par les propriétaires',
                        icon: Icons.verified_user_outlined,
                        color: AppColors.secondary,
                        onTap: () => setState(() => _currentIndex = 2),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    bool isCompact = false,
  }) {
    return NafaCard(
      hoverable: true,
      accentTopColor: color,
      padding: EdgeInsets.all(isCompact ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: isCompact ? 12 : 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: EdgeInsets.all(isCompact ? 7 : 9),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.06)],
                  ),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: color.withValues(alpha: 0.22)),
                ),
                child: Icon(icon, color: color, size: isCompact ? 18 : 20),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: isCompact ? 21 : 27,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primaryDark,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile({
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return NafaCard(
      onTap: onTap,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.07)],
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.arrow_forward_rounded, size: 16, color: color),
          ),
        ],
      ),
    );
  }
}
