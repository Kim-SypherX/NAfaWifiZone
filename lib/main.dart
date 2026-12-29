import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/auth/auth_service.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/dashboard_admin_screen.dart';
import 'features/agent/generation_ticket_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/client/connexion_client_screen.dart';
import 'features/proprietaire/suivi_site_screen.dart';
import 'core/models/user_model.dart';
import 'routes/app_router.dart';

import 'package:intl/date_symbol_data_local.dart';

import 'core/services/server_discovery_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await initializeDateFormatting('fr_FR', null);
  } catch (_) {}

  // Initialisation et auto-découverte du serveur local Wi-Fi
  final discoveryService = ServerDiscoveryService();
  await discoveryService.init();

  final authService = AuthService();
  await authService.tryAutoLogin();

  runApp(NafaWifiApp(
    authService: authService,
    discoveryService: discoveryService,
  ));
}

class NafaWifiApp extends StatelessWidget {
  final AuthService? authService;
  final ServerDiscoveryService? discoveryService;

  const NafaWifiApp({
    super.key,
    this.authService,
    this.discoveryService,
  });

  /// Regroupe les paramètres d'URL présents avant et après le fragment `#`
  /// (retour de paiement SiraPay ou redirection captive MikroTik).
  static Map<String, String> _portalQueryParameters() {
    final merged = <String, String>{};
    try {
      merged.addAll(Uri.base.queryParameters);
      if (Uri.base.fragment.isNotEmpty) {
        final fragUri = Uri.tryParse(Uri.base.fragment);
        if (fragUri != null) {
          merged.addAll(fragUri.queryParameters);
        }
      }
    } catch (_) {}
    return merged;
  }

  static bool _isPortalOrPaymentReturn(Map<String, String> q) {
    return q.containsKey('jeton') ||
        q.containsKey('sirapay_paiement') ||
        q.containsKey('hotspotId') ||
        q.containsKey('linkLoginOnly');
  }

  @override
  Widget build(BuildContext context) {
    final portalParams = _portalQueryParameters();
    final showPortalDirectly = _isPortalOrPaymentReturn(portalParams);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>(
          create: (_) => authService ?? AuthService(),
        ),
        ChangeNotifierProvider<ServerDiscoveryService>(
          create: (_) => discoveryService ?? ServerDiscoveryService(),
        ),
      ],
      child: MaterialApp(
        title: 'NafaCloud',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.light,
        routes: AppRouter.routes,
        onGenerateRoute: (settings) {
          final uri = Uri.parse(settings.name ?? '/');
          final q = <String, String>{...portalParams, ...uri.queryParameters};
          if (uri.path == '/connexion' || uri.path == '/client') {
            return MaterialPageRoute(
              builder: (context) => ConnexionClientScreen(
                initialSiteId: q['siteId'] ?? q['site'] ?? q['hotspotId'],
                initialMac: q['mac'],
                initialLinkLoginOnly: q['linkLoginOnly'] ?? q['login_url'],
                initialJeton: q['jeton'],
              ),
              settings: settings,
            );
          }
          return null;
        },
        home: showPortalDirectly
            ? ConnexionClientScreen(
                initialSiteId: portalParams['siteId'] ??
                    portalParams['site'] ??
                    portalParams['hotspotId'],
                initialMac: portalParams['mac'],
                initialLinkLoginOnly:
                    portalParams['linkLoginOnly'] ?? portalParams['login_url'],
                initialJeton: portalParams['jeton'],
              )
            : Consumer<AuthService>(
                builder: (context, auth, _) {
                  if (!auth.isAuthenticated) {
                    return const LoginScreen();
                  }

                  switch (auth.currentUser!.role) {
                    case UserRole.admin:
                      return const DashboardAdminScreen();
                    case UserRole.agent:
                      return const GenerationTicketScreen();
                    case UserRole.proprietaire:
                      return const SuiviSiteScreen();
                  }
                },
              ),
      ),
    );
  }
}
