enum UserRole { admin, agent, proprietaire }

class UserModel {
  final String id;
  final String nom;
  final String email;
  final UserRole role;
  final String? siteId;
  final String? siteNom;

  UserModel({
    required this.id,
    required this.nom,
    required this.email,
    required this.role,
    this.siteId,
    this.siteNom,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    UserRole parsedRole;
    final roleStr = (json['role'] ?? 'AGENT').toString().toUpperCase();
    if (roleStr == 'ADMIN') {
      parsedRole = UserRole.admin;
    } else if (roleStr == 'PROPRIETAIRE') {
      parsedRole = UserRole.proprietaire;
    } else {
      parsedRole = UserRole.agent;
    }

    String? siteNom;
    if (json['site'] != null && json['site'] is Map) {
      siteNom = json['site']['nom']?.toString();
    }

    return UserModel(
      id: json['id']?.toString() ?? '',
      nom: json['nom']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: parsedRole,
      siteId: json['siteId']?.toString(),
      siteNom: siteNom,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nom': nom,
      'email': email,
      'role': role.name.toUpperCase(),
      'siteId': siteId,
      'siteNom': siteNom,
    };
  }

  String get roleDisplayName {
    switch (role) {
      case UserRole.admin:
        return 'Administrateur';
      case UserRole.agent:
        return 'Agent Commercial';
      case UserRole.proprietaire:
        return 'Propriétaire de Site';
    }
  }
}
