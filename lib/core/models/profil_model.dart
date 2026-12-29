class ProfilModel {
  final String id;
  final String nom;
  final int duree; // en minutes
  final String debit;
  final double prix;
  final String siteId;

  ProfilModel({
    required this.id,
    required this.nom,
    required this.duree,
    required this.debit,
    required this.prix,
    required this.siteId,
  });

  factory ProfilModel.fromJson(Map<String, dynamic> json) {
    return ProfilModel(
      id: json['id']?.toString() ?? '',
      nom: json['nom']?.toString() ?? '',
      duree: json['duree'] is int ? json['duree'] : int.tryParse(json['duree']?.toString() ?? '60') ?? 60,
      debit: json['debit']?.toString() ?? '2M/2M',
      prix: (json['prix'] is num) ? (json['prix'] as num).toDouble() : double.tryParse(json['prix']?.toString() ?? '0') ?? 0.0,
      siteId: json['siteId']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nom': nom,
      'duree': duree,
      'debit': debit,
      'prix': prix,
      'siteId': siteId,
    };
  }

  String get formattedDuree {
    if (duree < 60) return '$duree min';
    if (duree == 60) return '1 Heure';
    if (duree < 1440) return '${duree ~/ 60} Heures';
    if (duree == 1440) return '24 Heures (1 Jour)';
    if (duree < 43200) {
      final days = duree ~/ 1440;
      return '$days Jours';
    }
    final months = duree ~/ 43200;
    return months == 1 ? '1 Mois (30 Jours)' : '$months Mois';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProfilModel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
