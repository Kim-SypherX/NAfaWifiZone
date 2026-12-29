import 'package:flutter/material.dart';
import '../core/models/user_model.dart';
import '../features/admin/dashboard_admin_screen.dart';
import '../features/agent/generation_ticket_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/client/connexion_client_screen.dart';
import '../features/proprietaire/suivi_site_screen.dart';

class AppRouter {
  static const String login = '/login';
  static const String admin = '/admin';
  static const String agent = '/agent';
  static const String proprietaire = '/proprietaire';
  static const String connexion = '/connexion';

  static Map<String, WidgetBuilder> get routes => {
        login: (context) => const LoginScreen(),
        admin: (context) => const DashboardAdminScreen(),
        agent: (context) => const GenerationTicketScreen(),
        proprietaire: (context) => const SuiviSiteScreen(),
        connexion: (context) => const ConnexionClientScreen(),
      };

  static void navigateByRole(BuildContext context, UserRole role) {
    String destination;
    switch (role) {
      case UserRole.admin:
        destination = admin;
        break;
      case UserRole.agent:
        destination = agent;
        break;
      case UserRole.proprietaire:
        destination = proprietaire;
        break;
    }

    Navigator.of(context).pushNamedAndRemoveUntil(destination, (route) => false);
  }
}
