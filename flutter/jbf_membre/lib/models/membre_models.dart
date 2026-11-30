class MembreUser {
  final String id;
  final String fullName;
  final String email;
  final String phone;
  final String matricule;
  final String poste;
  final String sectionNom;
  final String province;
  final String role;
  int soldeConges;
  final bool soldeCongesRenseigne;
  final String avatar;
  final String token;

  MembreUser({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone = '+243',
    required this.matricule,
    required this.poste,
    required this.sectionNom,
    this.province = 'Haut-Katanga (Lubumbashi)',
    this.role = 'Membre Collaborateur',
    this.soldeConges = 18,
    this.soldeCongesRenseigne = false,
    required this.avatar,
    required this.token,
  });

  factory MembreUser.fromJson(Map<String, dynamic> json) {
    return MembreUser(
      id: json['id']?.toString() ?? '',
      fullName: json['name'] ?? json['full_name'] ?? json['nom_complet'] ?? 'Collaborateur',
      email: json['email'] ?? '',
      phone: json['phone'] ?? json['telephone'] ?? '',
      matricule: json['matricule'] ?? '',
      poste: json['poste'] ?? 'Collaborateur',
      sectionNom: json['section_nom'] ?? 'Non renseignée',
      province: json['province'] ?? 'Non renseignée',
      role: json['role'] ?? 'membre',
      soldeConges: int.tryParse(json['solde_conges']?.toString() ?? '') ?? 0,
      soldeCongesRenseigne: json['solde_conges'] != null,
      avatar: json['avatar'] ?? 'JM',
      token: json['token'] ?? 'token-membre',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': fullName,
        'email': email,
        'phone': phone,
        'matricule': matricule,
        'poste': poste,
        'section_nom': sectionNom,
        'province': province,
        'role': role,
        'solde_conges': soldeConges,
        'avatar': avatar,
        'token': token,
      };
}

class MembreMission {
  final String id;
  final String titre;
  final String client;
  final String siteIntervention;
  final String serviceNom;
  final DateTime dateDebut;
  final DateTime? dateFin;
  final String description;
  String statut; // planifiee, en_cours, terminee
  final String chefEquipe;
  final int effectif;
  final double progression;
  String rapport;

  String get siteLieu => siteIntervention;

  MembreMission({
    required this.id,
    required this.titre,
    required this.client,
    required this.siteIntervention,
    required this.serviceNom,
    required this.dateDebut,
    this.dateFin,
    this.description = '',
    this.statut = 'en_cours',
    this.chefEquipe = '',
    this.effectif = 1,
    this.progression = 0.0,
    this.rapport = '',
  });
}

class PointageRecord {
  final String id;
  final DateTime dateHeure;
  final String typePointage; // entree, sortie
  final String siteLieu;
  final double latitude;
  final double longitude;
  final String ipAddress;
  final bool isVpn;
  final String statutValidation; // valide, en_attente, rejete
  final double heuresNormales;
  final double heuresSup;

  PointageRecord({
    required this.id,
    required this.dateHeure,
    required this.typePointage,
    required this.siteLieu,
    this.latitude = -10.7183,
    this.longitude = 25.4729,
    this.ipAddress = '105.101.44.12',
    this.isVpn = false,
    this.statutValidation = 'valide',
    this.heuresNormales = 8.0,
    this.heuresSup = 0.0,
  });
}

class LeaveRequest {
  final String id;
  final String agentNom;
  final String typeConge;
  final DateTime dateDebut;
  final DateTime dateFin;
  final int nombreJours;
  final String motif;
  String statut; // en_attente, approuve, refuse
  String commentaireAdmin;

  LeaveRequest({
    required this.id,
    this.agentNom = '',
    required this.typeConge,
    required this.dateDebut,
    required this.dateFin,
    required this.nombreJours,
    required this.motif,
    this.statut = 'en_attente',
    this.commentaireAdmin = '',
  });
}

class ChatMessage {
  final String id;
  final String senderName;
  final String avatar;
  final String message;
  final String canal; // general, hse-securite, missions
  final DateTime timestamp;
  final bool isMe;

  ChatMessage({
    required this.id,
    required this.senderName,
    required this.avatar,
    required this.message,
    required this.canal,
    required this.timestamp,
    this.isMe = false,
  });
}

class ResourceDoc {
  final String id;
  final String titre;
  final String categorie;
  final String typeFichier;
  final String taille;
  final String description;
  final String downloadUrl;

  ResourceDoc({
    required this.id,
    required this.titre,
    required this.categorie,
    required this.typeFichier,
    required this.taille,
    required this.description,
    required this.downloadUrl,
  });
}
