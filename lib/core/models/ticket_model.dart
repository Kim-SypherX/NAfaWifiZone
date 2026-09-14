import 'profil_model.dart';

enum TicketStatus { disponible, actif, expire }

class TicketModel {
  final String id;
  final String code;
  final String profilId;
  final ProfilModel? profil;
  final String siteId;
  final String? siteNom;
  final TicketStatus statut;
  final String modePaiement;
  final String? agentNom;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final String? qrCodeDataUrl;

  TicketModel({
    required this.id,
    required this.code,
    required this.profilId,
    this.profil,
    required this.siteId,
    this.siteNom,
    required this.statut,
    this.modePaiement = 'ESPECES',
    this.agentNom,
    required this.createdAt,
    this.expiresAt,
    this.qrCodeDataUrl,
  });

  factory TicketModel.fromJson(Map<String, dynamic> json) {
    TicketStatus parsedStatus;
    final statusStr = (json['statut'] ?? 'DISPONIBLE').toString().toUpperCase();
    if (statusStr == 'ACTIF') {
      parsedStatus = TicketStatus.actif;
    } else if (statusStr == 'EXPIRE') {
      parsedStatus = TicketStatus.expire;
    } else {
      parsedStatus = TicketStatus.disponible;
    }

    ProfilModel? profil;
    if (json['profil'] != null && json['profil'] is Map) {
      profil = ProfilModel.fromJson(json['profil'] as Map<String, dynamic>);
    }

    String? siteNom;
    if (json['site'] != null && json['site'] is Map) {
      siteNom = json['site']['nom']?.toString();
    }

    String? agentNom;
    if (json['agent'] != null && json['agent'] is Map) {
      agentNom = json['agent']['nom']?.toString();
    }

    return TicketModel(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      profilId: json['profilId']?.toString() ?? '',
      profil: profil,
      siteId: json['siteId']?.toString() ?? '',
      siteNom: siteNom,
      statut: parsedStatus,
      modePaiement: json['modePaiement']?.toString() ?? 'ESPECES',
      agentNom: agentNom,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      expiresAt: json['expiresAt'] != null
          ? DateTime.tryParse(json['expiresAt'].toString())
          : null,
      qrCodeDataUrl: json['qrCodeDataUrl']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'profilId': profilId,
      'siteId': siteId,
      'statut': statut.name.toUpperCase(),
      'modePaiement': modePaiement,
      'createdAt': createdAt.toIso8601String(),
      'expiresAt': expiresAt?.toIso8601String(),
      'qrCodeDataUrl': qrCodeDataUrl,
    };
  }

  String get statutDisplayName {
    switch (statut) {
      case TicketStatus.disponible:
        return 'Disponible';
      case TicketStatus.actif:
        return 'En cours d\'utilisation';
      case TicketStatus.expire:
        return 'Expiré';
    }
  }
}
