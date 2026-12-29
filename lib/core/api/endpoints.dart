class Endpoints {
  // URL de base par défaut du backend Node.js
  // 192.168.11.135 est l'adresse Wi-Fi du serveur sur le réseau local
  static const String _defaultUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.11.135:3000',
  );

  static String _baseUrl = _defaultUrl;

  static String get baseUrl => _baseUrl;

  static void setBaseUrl(String url) {
    var sanitized = url.trim();
    if (sanitized.endsWith('/')) {
      sanitized = sanitized.substring(0, sanitized.length - 1);
    }
    _baseUrl = sanitized;
  }

  // Santé & Détection
  static String get health => '$_baseUrl/health';

  // Authentification
  static String get login => '$_baseUrl/auth/login';
  static String get me => '$_baseUrl/auth/me';
  static String get register => '$_baseUrl/auth/register';

  // Sites
  static String get sites => '$_baseUrl/sites';
  static String get inscriptionSite => '$_baseUrl/sites/inscription';
  static String siteDetails(String id) => '$_baseUrl/sites/$id';
  static String updateSiteStatus(String id) => '$_baseUrl/sites/$id/statut';
  static String testSiteConnection(String id) => '$_baseUrl/sites/$id/test-connexion';
  static String profilsDisponibles(String siteId) => '$_baseUrl/sites/$siteId/profils-disponibles';
  static String stockSite(String siteId) => '$_baseUrl/sites/$siteId/stock';

  // Onboarding & Script RouterOS
  static String scriptOnboarding(String siteId, {String? customLanIp}) {
    if (customLanIp != null && customLanIp.trim().isNotEmpty) {
      return '$_baseUrl/sites/$siteId/script-onboarding?customLanIp=${Uri.encodeComponent(customLanIp.trim())}';
    }
    return '$_baseUrl/sites/$siteId/script-onboarding';
  }
  static String get webhookCheckin => '$_baseUrl/onboarding/checkin';

  // Tickets
  static String get genererTicket => '$_baseUrl/tickets/generer';
  static String get genererLotTickets => '$_baseUrl/tickets/generer-lot';
  static String get marquerTicketsImprimes => '$_baseUrl/tickets/marquer-imprimes';
  static String get acheterTicket => '$_baseUrl/tickets/acheter';
  static String get tickets => '$_baseUrl/tickets';
  static String ticketDetails(String id) => '$_baseUrl/tickets/$id';
  static String vendreTicket(String id) => '$_baseUrl/tickets/$id/vendre';

  // Paiement Mobile Money (SiraPay par défaut + repli SMS Orange Money)
  static String get configPaiements => '$_baseUrl/paiements/config';
  static String get initierPaiement => '$_baseUrl/paiements/initier';
  static String suiviPaiement(String jeton) => '$_baseUrl/paiements/suivi/$jeton';
  static String annulerPaiement(String jeton) => '$_baseUrl/paiements/suivi/$jeton/annuler';
  static String transactionPaiement(String jeton) => '$_baseUrl/paiements/suivi/$jeton/transaction';
  static String get paiements => '$_baseUrl/paiements';
  static String synchroniserPaiement(String id) => '$_baseUrl/paiements/$id/synchroniser';
  static String confirmerPaiement(String id) => '$_baseUrl/paiements/$id/confirmer';
  static String get passerellePing => '$_baseUrl/paiements/passerelle/ping';
  static String get passerelleSms => '$_baseUrl/paiements/sms';

  // Réseau du propriétaire (toutes ses stations reliées)
  static String get reseauApercu => '$_baseUrl/reseau/apercu';
  static String get synchroniserProfils => '$_baseUrl/reseau/profils/synchroniser';

  // Antennes, points d'accès et liens radio
  static String get catalogueEquipements => '$_baseUrl/equipements/catalogue';
  static String get equipements => '$_baseUrl/equipements';
  static String equipement(String id) => '$_baseUrl/equipements/$id';
  static String configurationEquipement(String id) => '$_baseUrl/equipements/$id/configuration';
  static String autoConfigurerEquipement(String id) => '$_baseUrl/equipements/$id/auto-configurer';
  static String verifierEquipement(String id) => '$_baseUrl/equipements/$id/verifier';

  // Statistiques
  static String get statsGlobales => '$_baseUrl/stats/globales';
  static String statsSite(String id) => '$_baseUrl/stats/site/$id';
}
