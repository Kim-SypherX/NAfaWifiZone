import 'profil_model.dart';

enum SiteStatus { enAttente, actif, desactive }

class SiteModel {
  final String id;
  final String nom;
  final String? adresse;
  final int subnetOctet;
  final String? mikrotikHost;
  final int mikrotikPort;
  final SiteStatus statut;
  final String? tunnelIp;
  final String? onboardingToken;
  final DateTime? lastSeenAt;
  final String? proprietaireNom;
  final List<ProfilModel> profils;
  final int ticketsCount;
  final int ventesCount;

  SiteModel({
    required this.id,
    required this.nom,
    this.adresse,
    required this.subnetOctet,
    this.mikrotikHost,
    this.mikrotikPort = 8728,
    required this.statut,
    this.tunnelIp,
    this.onboardingToken,
    this.lastSeenAt,
    this.proprietaireNom,
    this.profils = const [],
    this.ticketsCount = 0,
    this.ventesCount = 0,
  });

  factory SiteModel.fromJson(Map<String, dynamic> json) {
    SiteStatus parsedStatus;
    final statusStr = (json['statut'] ?? 'EN_ATTENTE').toString().toUpperCase();
    if (statusStr == 'ACTIF') {
      parsedStatus = SiteStatus.actif;
    } else if (statusStr == 'DESACTIVE') {
      parsedStatus = SiteStatus.desactive;
    } else {
      parsedStatus = SiteStatus.enAttente;
    }

    final profilsList = (json['profils'] as List<dynamic>?)
            ?.map((p) => ProfilModel.fromJson(Map<String, dynamic>.from(p as Map)))
            .toList() ??
        [];

    final countMap = json['_count'] is Map
        ? Map<String, dynamic>.from(json['_count'] as Map)
        : null;

    return SiteModel(
      id: json['id']?.toString() ?? '',
      nom: json['nom']?.toString() ?? '',
      adresse: json['adresse']?.toString(),
      subnetOctet: json['subnetOctet'] is int
          ? json['subnetOctet']
          : int.tryParse(json['subnetOctet']?.toString() ?? '10') ?? 10,
      mikrotikHost: json['mikrotikHost']?.toString(),
      mikrotikPort: json['mikrotikPort'] is int
          ? json['mikrotikPort']
          : int.tryParse(json['mikrotikPort']?.toString() ?? '8728') ?? 8728,
      statut: parsedStatus,
      tunnelIp: json['tunnelIp']?.toString(),
      onboardingToken: json['onboardingToken']?.toString(),
      lastSeenAt: json['lastSeenAt'] != null
          ? DateTime.tryParse(json['lastSeenAt'].toString())
          : null,
      proprietaireNom: json['proprietaire'] != null && json['proprietaire'] is Map
          ? json['proprietaire']['nom']?.toString()
          : null,
      profils: profilsList,
      ticketsCount: countMap?['tickets'] ?? 0,
      ventesCount: countMap?['ventes'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nom': nom,
      'adresse': adresse,
      'subnetOctet': subnetOctet,
      'mikrotikHost': mikrotikHost,
      'mikrotikPort': mikrotikPort,
      'statut': statut.name.toUpperCase(),
      'tunnelIp': tunnelIp,
      'onboardingToken': onboardingToken,
      'lastSeenAt': lastSeenAt?.toIso8601String(),
      'profils': profils.map((p) => p.toJson()).toList(),
    };
  }

  String get statutDisplayName {
    switch (statut) {
      case SiteStatus.actif:
        return 'Validée';
      case SiteStatus.enAttente:
        return 'En attente de configuration';
      case SiteStatus.desactive:
        return 'Désactivé';
    }
  }

  bool get isOnline => statut == SiteStatus.actif;

  /// Le routeur a donné signe de vie récemment (même fenêtre de 12 min que le backend, routes/reseau.routes.js).
  bool get joignable => lastSeenAt != null && DateTime.now().difference(lastSeenAt!) < const Duration(minutes: 12);
}
