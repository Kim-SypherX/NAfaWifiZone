import 'profil_model.dart';

enum TicketStatus { disponible, reserve, vendu, actif, expire }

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

  // Nouveaux champs pour la gestion avancée des canaux, impression et fidélité
  final String canalVente; // 'EN_LIGNE' ou 'PHYSIQUE'
  final bool estImprime; // true si le ticket a déjà été imprimé sur papier
  final String typeTicket; // 'STANDARD', 'FAMILLE', 'FIDELITE_CLIENT', 'BONUS_NAFAVISION'
  final String? beneficiaire; // Ex: "Maman", "Gérant", "Client Fidèle Amadou"
  final double redevanceNafavision; // Part NafaVision (FCFA)
  final String? modeleFacturation; // 'PACK_PREPAYE', 'COMMISSION_VENTE', 'GRATUIT'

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
    this.canalVente = 'EN_LIGNE',
    this.estImprime = false,
    this.typeTicket = 'STANDARD',
    this.beneficiaire,
    this.redevanceNafavision = 0.0,
    this.modeleFacturation,
  });

  bool get isCommissionVente => modeleFacturation == 'COMMISSION_VENTE';
  bool get canBePrinted => modeleFacturation != 'COMMISSION_VENTE';
  bool get isPhysique => (canalVente == 'PHYSIQUE' || estImprime) && !isCommissionVente;
  bool get isEnLigne => !isPhysique;
  bool get isFamille => typeTicket == 'FAMILLE';
  bool get isFidelite => typeTicket == 'FIDELITE_CLIENT' || typeTicket == 'BONUS_NAFAVISION';

  TicketModel copyWith({
    String? id,
    String? code,
    String? profilId,
    ProfilModel? profil,
    String? siteId,
    String? siteNom,
    TicketStatus? statut,
    String? modePaiement,
    String? agentNom,
    DateTime? createdAt,
    DateTime? expiresAt,
    String? qrCodeDataUrl,
    String? canalVente,
    bool? estImprime,
    String? typeTicket,
    String? beneficiaire,
    double? redevanceNafavision,
    String? modeleFacturation,
  }) {
    return TicketModel(
      id: id ?? this.id,
      code: code ?? this.code,
      profilId: profilId ?? this.profilId,
      profil: profil ?? this.profil,
      siteId: siteId ?? this.siteId,
      siteNom: siteNom ?? this.siteNom,
      statut: statut ?? this.statut,
      modePaiement: modePaiement ?? this.modePaiement,
      agentNom: agentNom ?? this.agentNom,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      qrCodeDataUrl: qrCodeDataUrl ?? this.qrCodeDataUrl,
      canalVente: canalVente ?? this.canalVente,
      estImprime: estImprime ?? this.estImprime,
      typeTicket: typeTicket ?? this.typeTicket,
      beneficiaire: beneficiaire ?? this.beneficiaire,
      redevanceNafavision: redevanceNafavision ?? this.redevanceNafavision,
      modeleFacturation: modeleFacturation ?? this.modeleFacturation,
    );
  }

  factory TicketModel.fromJson(Map<String, dynamic> json) {
    TicketStatus parsedStatus;
    final statusStr = (json['statut'] ?? 'DISPONIBLE').toString().toUpperCase();
    if (statusStr == 'ACTIF') {
      parsedStatus = TicketStatus.actif;
    } else if (statusStr == 'RESERVE') {
      parsedStatus = TicketStatus.reserve;
    } else if (statusStr == 'VENDU') {
      parsedStatus = TicketStatus.vendu;
    } else if (statusStr == 'EXPIRE') {
      parsedStatus = TicketStatus.expire;
    } else {
      parsedStatus = TicketStatus.disponible;
    }

    ProfilModel? profil;
    if (json['profil'] != null && json['profil'] is Map) {
      profil = ProfilModel.fromJson(Map<String, dynamic>.from(json['profil'] as Map));
    }

    String? siteNom;
    if (json['site'] != null && json['site'] is Map) {
      siteNom = json['site']['nom']?.toString();
    }

    String? agentNom;
    if (json['agent'] != null && json['agent'] is Map) {
      agentNom = json['agent']['nom']?.toString();
    }

    final bool estImprime = json['estImprime'] == true ||
        json['estImprime'] == 1 ||
        json['imprime'] == true ||
        json['canalVente'] == 'PHYSIQUE';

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
      canalVente: json['canalVente']?.toString() ?? (estImprime ? 'PHYSIQUE' : 'EN_LIGNE'),
      estImprime: estImprime,
      typeTicket: json['typeTicket']?.toString() ?? 'STANDARD',
      beneficiaire: json['beneficiaire']?.toString(),
      redevanceNafavision: (json['redevanceNafavision'] as num?)?.toDouble() ?? 0.0,
      modeleFacturation: json['modeleFacturation']?.toString(),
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
      'canalVente': canalVente,
      'estImprime': estImprime,
      'typeTicket': typeTicket,
      'beneficiaire': beneficiaire,
      'redevanceNafavision': redevanceNafavision,
      'modeleFacturation': modeleFacturation,
    };
  }

  String get statutDisplayName {
    switch (statut) {
      case TicketStatus.disponible:
        return 'Disponible';
      case TicketStatus.reserve:
        return 'Réservé (paiement en cours)';
      case TicketStatus.vendu:
        return 'Vendu (pas encore utilisé)';
      case TicketStatus.actif:
        return 'En cours d\'utilisation';
      case TicketStatus.expire:
        return 'Expiré';
    }
  }
}
