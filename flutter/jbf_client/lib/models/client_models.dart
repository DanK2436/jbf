class ClientUser {
  final String id;
  final String fullName;
  final String companyName;
  final String email;
  final String phone;
  final String sector;
  final String site;
  final String role;
  final String? token;

  ClientUser({
    required this.id,
    required this.fullName,
    required this.companyName,
    required this.email,
    required this.phone,
    this.sector = '',
    this.site = '',
    this.role = 'client',
    this.token,
  });

  factory ClientUser.fromJson(Map<String, dynamic> json) {
    return ClientUser(
      id: json['id']?.toString() ?? json['user_id']?.toString() ?? '',
      fullName: (json['full_name'] ?? json['nom_complet'] ?? json['nom'] ?? json['contact_name'] ?? '').toString(),
      companyName: (json['company'] ?? json['company_name'] ?? json['entreprise'] ?? json['societe'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? json['telephone'] ?? '').toString(),
      sector: (json['secteur'] ?? json['sector'] ?? '').toString(),
      site: (json['province'] ?? json['city'] ?? json['ville'] ?? json['site'] ?? json['localite'] ?? '').toString(),
      role: (json['role'] ?? 'client').toString(),
      token: json['token']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'company_name': companyName,
        'email': email,
        'phone': phone,
        'sector': sector,
        'site': site,
        'role': role,
        'token': token,
      };
}

class ClientDevis {
  final String id;
  final String reference;
  final String service;
  final String site;
  final double montantEstime;
  final String statut; // nouveau, en_etude, valide, refuse
  final String date;
  final String description;

  ClientDevis({
    required this.id,
    required this.reference,
    required this.service,
    required this.site,
    required this.montantEstime,
    required this.statut,
    required this.date,
    required this.description,
  });

  factory ClientDevis.fromJson(Map<String, dynamic> json) {
    final rawId = json['id']?.toString() ?? '';
    final shortRef = rawId.length > 5 ? rawId.substring(rawId.length - 5) : rawId;
    return ClientDevis(
      id: rawId,
      reference: json['reference'] ?? 'DEV-$shortRef',
      service: (json['services'] is List && (json['services'] as List).isNotEmpty)
          ? (json['services'] as List).first.toString()
          : (json['service'] ?? json['prestation'] ?? 'Sous-traitance Minière'),
      site: json['site'] ?? json['localite'] ?? 'Kolwezi / Lubumbashi',
      montantEstime: double.tryParse(json['montant']?.toString() ?? json['montant_estime']?.toString() ?? '0') ?? 0.0,
      statut: json['statut'] ?? 'en_etude',
      date: json['date'] ?? json['created_at']?.toString().split('T').first ?? '2026-03-01',
      description: json['message'] ?? json['description'] ?? 'Demande d\'intervention JBF Service',
    );
  }
}

class ClientMission {
  final String id;
  final String reference;
  final String titre;
  final String site;
  final String chef;
  final int avancement;
  final String statut; // en_cours, termine, planifie
  final String dateDebut;
  final String dateFin;

  ClientMission({
    required this.id,
    required this.reference,
    required this.titre,
    required this.site,
    required this.chef,
    required this.avancement,
    required this.statut,
    required this.dateDebut,
    required this.dateFin,
  });

  int get progressionPct => avancement;
  String get codeMission => reference;
  String get siteIntervention => site;
  String get chefEquipe => chef;
  String get dernierRapport => '';

  factory ClientMission.fromJson(Map<String, dynamic> json) {
    final rawId = json['id']?.toString() ?? '';
    final shortRef = rawId.length > 5 ? rawId.substring(rawId.length - 5) : rawId;
    return ClientMission(
      id: rawId,
      reference: 'MSN-$shortRef',
      titre: json['titre'] ?? json['service_nom'] ?? json['service'] ?? 'Chantier Minier',
      site: json['site_intervention'] ?? json['site'] ?? 'Lualaba Mining Zone',
      chef: json['chef'] ?? 'Superviseur JBF',
      avancement: int.tryParse(json['avancement']?.toString() ?? '50') ?? 50,
      statut: json['statut'] ?? 'en_cours',
      dateDebut: json['date_debut'] ?? '2026-02-15',
      dateFin: json['date_fin'] ?? '2026-05-30',
    );
  }
}

class ClientFacture {
  final String id;
  final String reference;
  final String libelle;
  final double montantUsd;
  final String date;
  final String echeance;
  final String statut; // payee, en_attente, echeance
  final Map<String, dynamic> raw;

  ClientFacture({
    required this.id,
    required this.reference,
    required this.libelle,
    required this.montantUsd,
    required this.date,
    required this.echeance,
    required this.statut,
    this.raw = const {},
  });

  factory ClientFacture.fromJson(Map<String, dynamic> json) {
    final montant = json['montant_ttc'] ?? json['montant_usd'] ?? json['montant'] ?? json['montant_ht'] ?? 0;
    final date = json['date_emission'] ?? json['date'] ?? json['created_at'] ?? '';
    final echeance = json['date_echeance'] ?? json['echeance'] ?? '';
    final rawStatut = (json['statut'] ?? 'en_attente').toString();
    String statut = rawStatut;
    if (rawStatut == 'payee' || rawStatut == 'paye' || rawStatut == 'acquittee') {
      statut = 'payee';
    } else if (rawStatut == 'en_retard') {
      statut = 'echeance';
    }
    final libelle = (json['libelle'] ??
            json['designation'] ??
            json['client_nom'] ??
            json['description'] ??
            '')
        .toString();
    return ClientFacture(
      id: json['id']?.toString() ?? '',
      reference: (json['numero_facture'] ?? json['reference'] ?? '').toString(),
      libelle: libelle.isNotEmpty ? libelle : 'Non renseigné',
      montantUsd: double.tryParse(montant.toString()) ?? 0.0,
      date: date.toString(),
      echeance: echeance.toString(),
      statut: statut,
      raw: Map<String, dynamic>.from(json),
    );
  }
}

class ClientAvis {
  final String id;
  final String auteur;
  final String entreprise;
  final int note;
  final String commentaire;
  final String date;

  ClientAvis({
    required this.id,
    required this.auteur,
    required this.entreprise,
    required this.note,
    required this.commentaire,
    required this.date,
  });

  factory ClientAvis.fromJson(Map<String, dynamic> json) {
    return ClientAvis(
      id: json['id']?.toString() ?? '',
      auteur: json['auteur'] ?? json['nom'] ?? 'Responsable Achats',
      entreprise: json['entreprise'] ?? json['societe'] ?? 'Compagnie Minière',
      note: int.tryParse(json['note']?.toString() ?? '5') ?? 5,
      commentaire: json['commentaire'] ?? json['avis'] ?? 'Excellente prestation avec respect rigoureux des standards HSE.',
      date: json['date'] ?? json['created_at']?.toString().split('T').first ?? '2026-03-05',
    );
  }
}
