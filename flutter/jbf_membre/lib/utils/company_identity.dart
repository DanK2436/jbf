import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../services/auth_service.dart';

/// Identité de l'établissement pour factures et fiches de paie.
/// Valeurs lues dans `config_cles_api`. Aucun NIF / RCCM inventé.
class CompanyIdentity {
  /// Nom déjà utilisé dans les mentions légales et pages du projet.
  static const String fallbackNom = 'JBF Service SARL';

  final String nom;
  final String adresse;
  final String email;
  final String telephone;
  final String nif;
  final String rccm;
  final String idnat;
  final String tvaTaux;

  const CompanyIdentity({
    required this.nom,
    required this.adresse,
    required this.email,
    required this.telephone,
    required this.nif,
    required this.rccm,
    required this.idnat,
    required this.tvaTaux,
  });

  static const empty = CompanyIdentity(
    nom: fallbackNom,
    adresse: '',
    email: '',
    telephone: '',
    nif: '',
    rccm: '',
    idnat: '',
    tvaTaux: '',
  );

  String displayOrBlank(String value) {
    final v = value.trim();
    return v.isEmpty ? 'Non renseigné' : v;
  }

  String get nifLabel => displayOrBlank(nif);
  String get rccmLabel => displayOrBlank(rccm);
  String get idnatLabel => displayOrBlank(idnat);
  String get adresseLabel => displayOrBlank(adresse);
  String get emailLabel => displayOrBlank(email);
  String get telephoneLabel => displayOrBlank(telephone);
  String get tvaTauxLabel => displayOrBlank(tvaTaux);

  static Future<CompanyIdentity> load() async {
    try {
      final res = await http
          .get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/config_cles_api?select=cle_nom,cle_valeur'),
            headers: AuthService.restHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return empty;
      final list = jsonDecode(res.body);
      if (list is! List) return empty;
      final map = <String, String>{};
      for (final row in list) {
        if (row is Map && row['cle_nom'] != null) {
          map[row['cle_nom'].toString()] = (row['cle_valeur'] ?? '').toString();
        }
      }
      final nom = (map['entreprise_nom'] ?? '').trim();
      return CompanyIdentity(
        nom: nom.isNotEmpty ? nom : fallbackNom,
        adresse: (map['entreprise_adresse'] ?? map['contact_adresse'] ?? '').trim(),
        email: (map['entreprise_email'] ?? map['contact_email'] ?? '').trim(),
        telephone: (map['entreprise_telephone'] ?? map['contact_appels'] ?? map['contact_whatsapp'] ?? '').trim(),
        nif: (map['entreprise_nif'] ?? '').trim(),
        rccm: (map['entreprise_rccm'] ?? '').trim(),
        idnat: (map['entreprise_idnat'] ?? '').trim(),
        tvaTaux: (map['entreprise_tva_taux'] ?? '').trim(),
      );
    } catch (_) {
      return empty;
    }
  }
}
