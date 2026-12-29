import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../routes/app_router.dart';
import 'nafa_ui.dart';

class NavShellItem {
  final IconData icon;
  final IconData? activeIcon;
  final String label;
  final String? badge;

  /// Libellé court pour la barre du bas sur téléphone (un mot, sinon il passe sur deux lignes).
  final String? shortLabel;

  const NavShellItem({
    required this.icon,
    this.activeIcon,
    required this.label,
    this.badge,
    this.shortLabel,
  });
}

class ResponsiveAppShell extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;
  final List<NavShellItem> items;
  final Widget body;
  final List<Widget>? actions;
  final String? roleLabel;
  final Color? roleColor;
  final String? userName;
  final VoidCallback? onLogout;
  final VoidCallback? onRefresh;

  const ResponsiveAppShell({
    super.key,
    required this.title,
    this.subtitle,
    required this.currentIndex,
    required this.onIndexChanged,
    required this.items,
    required this.body,
    this.actions,
    this.roleLabel,
    this.roleColor,
    this.userName,
    this.onLogout,
    this.onRefresh,
  });

  void _handleLogout(BuildContext context) async {
    if (onLogout != null) {
      onLogout!();
    }
    try {
      final auth = Provider.of<AuthService>(context, listen: false);
      await auth.logout();
    } catch (_) {}

    if (context.mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil(AppRouter.login, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 880;

    if (isDesktop) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Row(
          children: [
            // Left Luxury Sidebar
            _buildSidebar(context),
            // Right Main Workspace
            Expanded(
              child: Column(
                children: [
                  _buildDesktopTopBar(context),
                  Expanded(
                    // Aligné en haut : une page courte ne doit pas flotter au milieu de l'écran
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1320),
                        child: body,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Mobile / Compact Layout
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.primaryDark),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          if (roleLabel != null && screenWidth >= 500)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: NafaPill(label: roleLabel!, color: roleColor ?? AppColors.primary),
            ),
          if (actions != null) ...actions!,
          if (onRefresh != null)
            IconButton(
              icon: const Icon(Icons.refresh, size: 19),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: onRefresh,
              tooltip: 'Actualiser',
            ),
          if (onLogout != null)
            IconButton(
              icon: const Icon(Icons.logout, size: 19, color: AppColors.textMuted),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              onPressed: () => _handleLogout(context),
              tooltip: 'Déconnexion',
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: body,
      ),
      bottomNavigationBar: items.length > 1
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: const Border(top: BorderSide(color: AppColors.border)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryDark.withValues(alpha: 0.05),
                    blurRadius: 12,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: NavigationBar(
                selectedIndex: currentIndex,
                // Au-delà de 4 onglets, seul le libellé actif s'affiche (sinon il déborde sur téléphone)
                labelBehavior: items.length > 4
                    ? NavigationDestinationLabelBehavior.onlyShowSelected
                    : NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: onIndexChanged,
                destinations: items.map((item) {
                  return NavigationDestination(
                    icon: item.badge != null
                        ? Badge(label: Text(item.badge!), child: Icon(item.icon))
                        : Icon(item.icon),
                    selectedIcon: item.badge != null
                        ? Badge(label: Text(item.badge!), child: Icon(item.activeIcon ?? item.icon))
                        : Icon(item.activeIcon ?? item.icon),
                    label: item.shortLabel ?? item.label,
                    tooltip: item.label,
                  );
                }).toList(),
              ),
            )
          : null,
    );
  }

  Widget _buildSidebar(BuildContext context) {
    // Barre latérale bleu nuit NafaVision ; textes clairs vérifiés AA sur ce fond
    const texteInactif = Color(0xFFCBD5E1);
    const iconeInactive = Color(0xFF8FA3C2);

    return Container(
      width: 264,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF071A3A), AppColors.primaryDark, Color(0xFF0E2F66)],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x28071A3A),
            blurRadius: 20,
            offset: Offset(4, 0),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Halo bleu ciel très discret en haut à gauche
          Positioned(
            top: -70,
            left: -60,
            child: IgnorePointer(
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.accentBright.withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(22, 24, 22, 18),
                child: Align(alignment: Alignment.centerLeft, child: NafaBrand(size: 36, nameColor: Colors.white)),
              ),
              Divider(height: 1, thickness: 1, indent: 18, endIndent: 18, color: Colors.white.withValues(alpha: 0.08)),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                child: Text(
                  'MENU PRINCIPAL',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.25,
                    color: Colors.white.withValues(alpha: 0.42),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 5),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final actif = index == currentIndex;
                    return Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: InkWell(
                        onTap: () => onIndexChanged(index),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        hoverColor: Colors.white.withValues(alpha: 0.07),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            gradient: actif
                                ? LinearGradient(
                                    colors: [
                                      AppColors.primary.withValues(alpha: 0.52),
                                      AppColors.accentBright.withValues(alpha: 0.14),
                                    ],
                                  )
                                : null,
                            border: Border.all(
                              color: actif ? AppColors.accentBright.withValues(alpha: 0.32) : Colors.transparent,
                            ),
                            boxShadow: actif
                                ? [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(alpha: 0.25),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: actif ? AppColors.accentBright.withValues(alpha: 0.18) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  actif ? (item.activeIcon ?? item.icon) : item.icon,
                                  size: 19,
                                  color: actif ? AppColors.accentBright : iconeInactive,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: actif ? FontWeight.w700 : FontWeight.w500,
                                    color: actif ? Colors.white : texteInactif,
                                  ),
                                ),
                              ),
                              if (item.badge != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentBright,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    item.badge!,
                                    style: const TextStyle(color: AppColors.primaryDark, fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Container(
                margin: const EdgeInsets.all(14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                ),
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [AppColors.accentBright, AppColors.primary],
                            ),
                          ),
                          child: Text(
                            (userName?.isNotEmpty == true) ? userName![0].toUpperCase() : 'U',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: const Color(0xFF22C55E),
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.primaryDark, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            userName ?? 'Utilisateur',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white),
                          ),
                          if (roleLabel != null)
                            Text(
                              roleLabel!,
                              style: const TextStyle(fontSize: 11.5, color: AppColors.accentBright, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                    if (onLogout != null)
                      IconButton(
                        tooltip: 'Déconnexion',
                        icon: const Icon(Icons.logout_rounded, size: 19, color: iconeInactive),
                        style: IconButton.styleFrom(
                          hoverColor: Colors.white.withValues(alpha: 0.1),
                        ),
                        onPressed: () => _handleLogout(context),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopTopBar(BuildContext context) {
    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.94),
        border: const Border(bottom: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDark.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.primaryDark, letterSpacing: -0.4),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                  ),
              ],
            ),
          ),
          if (actions != null) ...actions!,
          if (onRefresh != null) ...[
            const SizedBox(width: 10),
            IconButton.outlined(
              icon: const Icon(Icons.refresh_rounded, size: 19),
              onPressed: onRefresh,
              tooltip: 'Actualiser',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.background,
                side: const BorderSide(color: AppColors.border),
                foregroundColor: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
