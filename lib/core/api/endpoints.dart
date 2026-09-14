class Endpoints {
  // URL de base du backend Node.js (facilement modifiable ou injectable via --dart-define)
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
  );

  // Authentification
  static const String login = '$baseUrl/auth/login';
  static const String me = '$baseUrl/auth/me';
  static const String register = '$baseUrl/auth/register';

  // Sites
  static const String sites = '$baseUrl/sites';
  static const String inscriptionSite = '$baseUrl/sites/inscription';
  static String siteDetails(String id) => '$baseUrl/sites/$id';
  static String updateSiteStatus(String id) => '$baseUrl/sites/$id/statut';
  static String testSiteConnection(String id) => '$baseUrl/sites/$id/test-connexion';

  // Onboarding & Script RouterOS
  static String scriptOnboarding(String siteId) => '$baseUrl/sites/$siteId/script-onboarding';
  static const String webhookCheckin = '$baseUrl/onboarding/checkin';

  // Tickets
  static const String genererTicket = '$baseUrl/tickets/generer';
  static const String tickets = '$baseUrl/tickets';
  static String ticketDetails(String id) => '$baseUrl/tickets/$id';

  // Statistiques
  static const String statsGlobales = '$baseUrl/stats/globales';
  static String statsSite(String id) => '$baseUrl/stats/site/$id';
}
