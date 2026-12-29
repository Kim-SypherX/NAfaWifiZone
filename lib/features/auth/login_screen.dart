import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/auth/auth_service.dart';
import '../../core/models/user_model.dart';
import '../../core/services/server_discovery_service.dart';
import '../../routes/app_router.dart';
import 'widgets/hero_globe_stage.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController(text: 'admin@nafawifi.com');
  final _passwordController = TextEditingController(text: 'admin123');
  bool _obscurePassword = true;
  int _activeAuthTab = 0; // 0 = Connexion standard, 1 = Accès Démo 1-clic

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    final authService = context.read<AuthService>();
    final success = await authService.login(
      _emailController.text,
      _passwordController.text,
    );

    if (success && mounted) {
      AppRouter.navigateByRole(context, authService.currentUser!.role);
    }
  }

  void _handleDemoLogin(UserRole role) async {
    final authService = context.read<AuthService>();
    final success = await authService.demoLogin(role);
    if (success && mounted) {
      AppRouter.navigateByRole(context, authService.currentUser!.role);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1024;

    return Scaffold(
      backgroundColor: const Color(0xFF07142A),
      body: Stack(
        children: [
          // Halos lumineux d'ambiance bleu royal et saphir
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 700,
              height: 700,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF0284C7).withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -160,
            right: -100,
            child: Container(
              width: 750,
              height: 750,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF1E40AF).withValues(alpha: 0.20),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 250,
            left: screenWidth * 0.4,
            child: Container(
              width: 500,
              height: 500,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF0EA5E9).withValues(alpha: 0.10),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // 1. Barre supérieure professionnelle en bleu nuit profond
                _buildTopNavigationBar(context),

                // 2. Zone principale (Hero + Console d'accès)
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? 32 : 16,
                        vertical: isDesktop ? 24 : 16,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1240),
                        child: isDesktop
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    flex: 6,
                                    child: _buildHeroShowcase(),
                                  ),
                                  const SizedBox(width: 56),
                                  Expanded(
                                    flex: 5,
                                    child: _buildAuthCard(authService),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  _buildHeroShowcaseCompact(),
                                  const SizedBox(height: 36),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 520,
                                    ),
                                    child: _buildAuthCard(authService),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),

                // 3. Pied de page épuré
                _buildFooterBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // BARRE SUPÉRIEURE (BLEU FONCÉ & CYAN)
  // ==========================================
  Widget _buildTopNavigationBar(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isMobile = screenWidth < 720;
    final isCompact = screenWidth < 500;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 14 : 32,
        vertical: isMobile ? 10 : 14,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF081935),
        border: Border(bottom: BorderSide(color: Color(0xFF142F55), width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Logo & Titre
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: isMobile ? 36 : 44,
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 8 : 10,
                    vertical: isMobile ? 3 : 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.3),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/images/nafacloud_logo.png',
                    fit: BoxFit.contain,
                  ),
                ),
                SizedBox(width: isMobile ? 10 : 14),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'NafaCloud',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          if (!isCompact) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF0284C7,
                                ).withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(
                                    0xFF38BDF8,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                              child: const Text(
                                'WiFi Zone Pro',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF38BDF8),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (!isMobile) ...[
                        const SizedBox(height: 2),
                        const Text(
                          'Infrastructure MikroTik RouterOS v7 & Monétisation Hotspot',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Statut système & Bouton d'accès captif (se réduit plutôt que de déborder)
          const SizedBox(width: 12),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (screenWidth >= 1100) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF064E3B).withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF059669).withValues(alpha: 0.8),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF34D399),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'MikroTik RouterOS v7 • En ligne',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFA7F3D0),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  // Badge de statut serveur Wi-Fi
                  _buildServerStatusBadge(context),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushNamed(
                        '${AppRouter.connexion}?siteId=site-proprio-1&mac=00:1A:2B:3C:4D:5E&linkLoginOnly=http://10.10.1.1/login',
                      );
                    },
                    icon: const Icon(
                      Icons.wifi_tethering,
                      size: 16,
                      color: Color(0xFF38BDF8),
                    ),
                    label: Text(
                      isCompact
                          ? 'Portail'
                          : (isMobile
                                ? 'Portail Captif'
                                : 'Portail Captif Client'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFF0B2244),
                      side: const BorderSide(color: Color(0xFF1E4578)),
                      padding: EdgeInsets.symmetric(
                        horizontal: isMobile ? 12 : 16,
                        vertical: isMobile ? 8 : 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // SECTION HERO (COLONNE GAUCHE) : GLOBE RESEAU
  // ==========================================
  Widget _buildHeroShowcase() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Tag catégorie
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF0284C7).withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_outlined, size: 14, color: Color(0xFF38BDF8)),
              SizedBox(width: 8),
              Text(
                'INFRASTRUCTURE RÉSEAU TELECOM & GESTION HOTSPOT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: Color(0xFF7DD3FC),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Titre d'impact
        const Text(
          'Monétisez et supervisez vos stations WiFi Zone en toute simplicité.',
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.1,
            height: 1.15,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),

        // Sous-titre
        const Text(
          'Chaque téléphone connecté, chaque ticket vendu et chaque routeur MikroTik reliés en temps réel à la plateforme NafaCloud, par tunnel WireGuard chiffré.',
          style: TextStyle(
            fontSize: 15,
            height: 1.55,
            color: Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 12),

        // Globe réseau animé
        const HeroGlobeStage(),
      ],
    );
  }

  Widget _buildHeroShowcaseCompact() {
    return Column(
      children: [
        Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
            ),
          ),
          child: Image.asset(
            'assets/images/nafacloud_logo.png',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'NafaCloud WiFi Zone',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: -0.8,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        const Text(
          'Gestion centralisée de stations WiFi Mikrotik, tickets et monétisation.',
          style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        const HeroGlobeStage(),
      ],
    );
  }

  // ==========================================
  // CARTE D'AUTHENTIFICATION (BLEU PROFOND DE PRESTIGE)
  // ==========================================
  Widget _buildAuthCard(AuthService authService) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 500;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0B2040),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF1D3E70)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.18),
            blurRadius: 40,
            offset: const Offset(0, 16),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(isCompact ? 18 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Titre
          const Text(
            'Espace de Connexion',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Accédez à votre console de gestion ou testez les accès.',
            style: TextStyle(fontSize: 13.5, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 22),

          // Sélecteur d'onglets de connexion
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF06152B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF142F55)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _activeAuthTab = 0),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _activeAuthTab == 0
                            ? const Color(0xFF0284C7)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          'Connexion Sécurisée',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _activeAuthTab == 0
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: _activeAuthTab == 0
                                ? Colors.white
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _activeAuthTab = 1),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _activeAuthTab == 1
                            ? const Color(0xFF0284C7)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          'Accès Démo Rapide',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: _activeAuthTab == 1
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: _activeAuthTab == 1
                                ? Colors.white
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Message d'erreur
          if (authService.errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF7F1D1D).withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Color(0xFFFCA5A5),
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          authService.errorMessage!,
                          style: const TextStyle(
                            color: Color(0xFFFCA5A5),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => _showServerConfigDialog(context),
                    icon: const Icon(
                      Icons.settings_ethernet,
                      size: 16,
                      color: Color(0xFF38BDF8),
                    ),
                    label: const Text(
                      'Détecter ou configurer le serveur sur le Wi-Fi',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF38BDF8),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          // VUE ONGLET 0 : Formulaire de connexion
          if (_activeAuthTab == 0) ...[
            Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _emailController,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Identifiant / Email',
                      labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                      hintText: 'ex: proprietaire@nafawifi.com',
                      hintStyle: const TextStyle(color: Color(0xFF64748B)),
                      prefixIcon: const Icon(
                        Icons.alternate_email,
                        size: 20,
                        color: Color(0xFF38BDF8),
                      ),
                      filled: true,
                      fillColor: const Color(0xFF06172E),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF1B3B6B)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF1B3B6B)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF38BDF8),
                          width: 1.5,
                        ),
                      ),
                    ),
                    validator: (val) => val == null || val.trim().isEmpty
                        ? 'Identifiant ou email requis'
                        : null,
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Mot de passe sécurisé',
                      labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(
                        Icons.lock_outline,
                        size: 20,
                        color: Color(0xFF38BDF8),
                      ),
                      filled: true,
                      fillColor: const Color(0xFF06172E),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF1B3B6B)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF1B3B6B)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF38BDF8),
                          width: 1.5,
                        ),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                          size: 18,
                          color: const Color(0xFF94A3B8),
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                    validator: (val) => val == null || val.trim().isEmpty
                        ? 'Mot de passe requis'
                        : null,
                  ),
                  const SizedBox(height: 24),

                  // Bouton Principal
                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: authService.isLoading ? null : _handleLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        elevation: 3,
                        shadowColor: const Color(
                          0xFF0284C7,
                        ).withValues(alpha: 0.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: authService.isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Accéder à la console',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 18),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // VUE ONGLET 1 : Rôles démo
          if (_activeAuthTab == 1) ...[
            _buildDemoRoleCard(
              title: 'Propriétaire & Gérant de Station',
              subtitle:
                  'Gestion des points d\'accès, création de lots, suivi des recettes',
              icon: Icons.storefront_rounded,
              color: const Color(0xFF38BDF8),
              badge: 'Recommandé',
              onTap: () => _handleDemoLogin(UserRole.proprietaire),
            ),
            const SizedBox(height: 10),
            _buildDemoRoleCard(
              title: 'Super Administrateur NafaVision',
              subtitle:
                  'Supervision globale du parc, validation des routeurs et métriques',
              icon: Icons.admin_panel_settings_rounded,
              color: const Color(0xFF60A5FA),
              badge: 'Supervision',
              onTap: () => _handleDemoLogin(UserRole.admin),
            ),
            const SizedBox(height: 10),
            _buildDemoRoleCard(
              title: 'Agent de Guichet',
              subtitle:
                  'Caisse de vente physique et impression thermique des tickets',
              icon: Icons.point_of_sale_rounded,
              color: const Color(0xFF34D399),
              badge: 'Point de Vente',
              onTap: () => _handleDemoLogin(UserRole.agent),
            ),
          ],

          const SizedBox(height: 24),
          const Divider(color: Color(0xFF142F55), height: 1),
          const SizedBox(height: 20),

          // Accès Portail Captif Client en pied de carte
          InkWell(
            onTap: () {
              Navigator.of(context).pushNamed(
                '${AppRouter.connexion}?siteId=site-proprio-1&mac=00:1A:2B:3C:4D:5E&linkLoginOnly=http://10.10.1.1/login',
              );
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0369A1).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.wifi_tethering_rounded,
                      color: Color(0xFF38BDF8),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Portail Captif Client (Libre-service)',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: Color(0xFF7DD3FC),
                          ),
                        ),
                        Text(
                          'Simuler la connexion d\'un client WiFi et l\'achat en ligne',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: Color(0xFF38BDF8),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDemoRoleCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required String badge,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF06172E),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF1B3B6B)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF94A3B8),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: Color(0xFF64748B),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // PIED DE PAGE
  // ==========================================
  Widget _buildFooterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF051226),
        border: Border(top: BorderSide(color: Color(0xFF10264A), width: 1)),
      ),
      child: const Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          Text(
            'NafaVision SAS • Plateforme Opérateur Réseau WiFi',
            style: TextStyle(
              fontSize: 11,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            'Compatible MikroTik RouterOS v7.12+ • WireGuard Protocol',
            style: TextStyle(fontSize: 11, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // BADGE ET DIALOGUE DE CONNEXION SERVEUR WI-FI
  // ==========================================
  Widget _buildServerStatusBadge(BuildContext context) {
    final discovery = context.watch<ServerDiscoveryService>();
    final isMobile = MediaQuery.of(context).size.width < 768;

    Color badgeColor;
    Color borderColor;
    Color textColor;
    IconData icon;
    String label;

    if (discovery.isSearching) {
      badgeColor = const Color(0xFF0C4A6E).withValues(alpha: 0.6);
      borderColor = const Color(0xFF0284C7);
      textColor = const Color(0xFF7DD3FC);
      icon = Icons.sync;
      label = isMobile ? 'Recherche...' : 'Recherche Wi-Fi...';
    } else if (discovery.isConnected) {
      badgeColor = const Color(0xFF064E3B).withValues(alpha: 0.6);
      borderColor = const Color(0xFF059669);
      textColor = const Color(0xFFA7F3D0);
      icon = Icons.wifi;
      final uri = Uri.tryParse(discovery.currentServerUrl);
      final host = uri?.host ?? discovery.currentServerUrl;
      label = isMobile ? 'Serveur OK' : 'Serveur: $host';
    } else {
      badgeColor = const Color(0xFF78350F).withValues(alpha: 0.6);
      borderColor = const Color(0xFFD97706);
      textColor = const Color(0xFFFDE68A);
      icon = Icons.wifi_off;
      label = isMobile ? 'Non connecté' : 'Serveur déconnecté';
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showServerConfigDialog(context),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 10 : 12,
            vertical: isMobile ? 6 : 7,
          ),
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor.withValues(alpha: 0.8)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (discovery.isSearching)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF7DD3FC),
                  ),
                )
              else
                Icon(icon, size: 14, color: textColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: isMobile ? 11 : 12,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showServerConfigDialog(BuildContext context) {
    final discovery = context.read<ServerDiscoveryService>();
    final controller = TextEditingController(text: discovery.currentServerUrl);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final disc = context.watch<ServerDiscoveryService>();

            return AlertDialog(
              backgroundColor: const Color(0xFF0F172A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFF1E293B)),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.wifi_tethering,
                      color: Color(0xFF38BDF8),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connexion Serveur Wi-Fi',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Réseau local NafaVision',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // État actuel
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: disc.isConnected
                            ? const Color(0xFF064E3B).withValues(alpha: 0.3)
                            : const Color(0xFF78350F).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: disc.isConnected
                              ? const Color(0xFF059669)
                              : const Color(0xFFD97706),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            disc.isConnected
                                ? Icons.check_circle
                                : Icons.warning_amber,
                            color: disc.isConnected
                                ? const Color(0xFF34D399)
                                : const Color(0xFFFBBF24),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  disc.isConnected
                                      ? 'Serveur connecté'
                                      : 'Serveur non détecté',
                                  style: TextStyle(
                                    color: disc.isConnected
                                        ? const Color(0xFFA7F3D0)
                                        : const Color(0xFFFDE68A),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  disc.currentServerUrl,
                                  style: const TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Bouton découverte automatique
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: disc.isSearching
                            ? null
                            : () async {
                                final found = await disc.autoDiscoverServer();
                                controller.text = disc.currentServerUrl;
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        found
                                            ? 'Serveur trouvé : ${disc.currentServerUrl}'
                                            : 'Aucun serveur trouvé sur le Wi-Fi. Vérifiez que les deux appareils sont sur le même réseau.',
                                      ),
                                      backgroundColor: found
                                          ? const Color(0xFF059669)
                                          : const Color(0xFFDC2626),
                                    ),
                                  );
                                }
                              },
                        icon: disc.isSearching
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.radar, size: 18),
                        label: Text(
                          disc.isSearching
                              ? 'Recherche sur le Wi-Fi en cours...'
                              : 'Rechercher automatiquement sur le Wi-Fi',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Séparateur
                    Row(
                      children: [
                        const Expanded(
                          child: Divider(color: Color(0xFF334155)),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            'OU SAISIE MANUELLE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white.withValues(alpha: 0.4),
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        const Expanded(
                          child: Divider(color: Color(0xFF334155)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Champ adresse IP
                    const Text(
                      'Adresse IP du serveur PC (ex: 192.168.11.135:3000)',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: controller,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                      ),
                      decoration: InputDecoration(
                        hintText: '192.168.11.135:3000',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                        filled: true,
                        fillColor: const Color(0xFF1E293B),
                        prefixIcon: const Icon(
                          Icons.laptop,
                          color: Color(0xFF38BDF8),
                          size: 18,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF334155),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF334155),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF38BDF8),
                          ),
                        ),
                      ),
                    ),
                    if (disc.lastError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        disc.lastError!,
                        style: const TextStyle(
                          color: Color(0xFFF87171),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text(
                    'Fermer',
                    style: TextStyle(color: Color(0xFF94A3B8)),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: disc.isSearching
                      ? null
                      : () async {
                          final success = await disc.setManualServerUrl(
                            controller.text,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  success
                                      ? 'Connexion réussie au serveur !'
                                      : 'Échec de connexion à ${controller.text}',
                                ),
                                backgroundColor: success
                                    ? const Color(0xFF059669)
                                    : const Color(0xFFDC2626),
                              ),
                            );
                            if (success) {
                              Navigator.of(dialogContext).pop();
                            }
                          }
                        },
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Tester & Valider'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
