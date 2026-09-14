import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/auth/auth_service.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/dashboard_admin_screen.dart';
import 'features/agent/generation_ticket_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/proprietaire/suivi_site_screen.dart';
import 'core/models/user_model.dart';
import 'routes/app_router.dart';

import 'package:intl/date_symbol_data_local.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await initializeDateFormatting('fr_FR', null);
  } catch (_) {}

  final authService = AuthService();
  await authService.tryAutoLogin();

  runApp(NafaWifiApp(authService: authService));
}

class NafaWifiApp extends StatelessWidget {
  final AuthService? authService;

  const NafaWifiApp({super.key, this.authService});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>(
          create: (_) => authService ?? AuthService(),
        ),
      ],
      child: MaterialApp(
        title: 'Nafa WiFi Zone',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        routes: AppRouter.routes,
        home: Consumer<AuthService>(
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
