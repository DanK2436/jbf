import 'dart:convert';
import 'auth_service.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/membre_models.dart';

class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  static const String _baseUrl = '${AppConfig.supabaseUrl}/rest/v1';
  Map<String, String> get _headers => AuthService.restHeaders();

  // -------------------------------------------------------------
  // MISSIONS DU MEMBRE
  // -------------------------------------------------------------
  Future<List<MembreMission>> fetchMissions({String? agentNom, String? agentId, String? agentMatricule}) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/missions?select=*&order=created_at.desc'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((j) {
          final chef = (j['assigned_to'] ?? j['responsable_jbf'] ?? '').toString();
          return MembreMission(
            id: j['id']?.toString() ?? '',
            titre: j['titre'] ?? 'Mission Terrain',
            client: j['client'] ?? j['client_nom'] ?? 'Client Partenaire',
            siteIntervention: j['site_intervention'] ?? j['site_lieu'] ?? 'RDC',
            serviceNom: j['service_nom'] ?? j['service'] ?? j['prestation'] ?? 'Sous-traitance',
            dateDebut: DateTime.tryParse(j['date_debut'] ?? '') ?? DateTime.now(),
            dateFin: DateTime.tryParse(j['date_fin'] ?? ''),
            description: j['description'] ?? j['observations'] ?? '',
            statut: j['statut'] ?? 'en_cours',
            chefEquipe: chef,
            effectif: int.tryParse(j['effectif']?.toString() ?? '1') ?? 1,
            progression: (j['progression_pct'] as num?)?.toDouble() ?? 0.0,
            rapport: j['rapport'] ?? '',
          );
        }).toList();
      }
    } catch (e) {
      print('Erreur fetchMissions membre: $e');
    }
    return [];
  }

  Future<bool> updateMissionRapport(String id, String rapport, String statut) async {
    try {
      final res = await http.patch(
        Uri.parse('$_baseUrl/missions?id=eq.$id'),
        headers: _headers,
        body: jsonEncode({
          'rapport': rapport,
          'statut': statut,
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur updateMissionRapport: $e');
      return false;
    }
  }

  // -------------------------------------------------------------
  // POINTAGES & HORODATAGE GPS
  // -------------------------------------------------------------
  Future<List<PointageRecord>> fetchPointages({String? matricule}) async {
    try {
      final user = AuthService.instance?.currentUser;
      final mat = (matricule != null && matricule.isNotEmpty) ? matricule : user?.matricule;
      final userId = user?.id;
      String url;
      if (mat != null && mat.isNotEmpty) {
        url = '$_baseUrl/pointages?matricule=eq.${Uri.encodeComponent(mat)}&order=date_heure.desc';
      } else if (userId != null && userId.isNotEmpty) {
        url = '$_baseUrl/pointages?or=(user_id.eq.${Uri.encodeComponent(userId)},agent_id.eq.${Uri.encodeComponent(userId)})&order=date_heure.desc';
      } else {
        return [];
      }
      final res = await http.get(Uri.parse(url), headers: _headers);
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((j) => PointageRecord(
              id: j['id']?.toString() ?? '',
              dateHeure: DateTime.tryParse(j['date_heure'] ?? '') ?? DateTime.now(),
              typePointage: j['type_pointage'] ?? 'entree',
              siteLieu: (j['site_lieu'] ?? '').toString(),
              latitude: (j['latitude'] as num?)?.toDouble() ?? 0,
              longitude: (j['longitude'] as num?)?.toDouble() ?? 0,
              ipAddress: (j['ip_address'] ?? '').toString(),
              isVpn: j['is_vpn'] == true,
              statutValidation: (j['statut_validation'] ?? '').toString(),
              heuresNormales: (j['heures_normales'] as num?)?.toDouble() ?? 0.0,
              heuresSup: (j['heures_supplementaires'] as num?)?.toDouble() ?? 0.0,
            )).toList();
      }
    } catch (e) {
      print('Erreur fetchPointages membre: $e');
    }
    return [];
  }

  Future<PointageRecord?> recordPointage({
    required String agentNom,
    required String matricule,
    required String siteLieu,
    required String typePointage,
  }) async {
    try {
      final now = DateTime.now();
      final userId = AuthService.instance?.currentUser?.id;
      final body = <String, dynamic>{
        'agent_nom': agentNom,
        'matricule': matricule,
        'site_lieu': siteLieu,
        'type_pointage': typePointage,
        'date_heure': now.toIso8601String(),
      };
      if (userId != null && userId.isNotEmpty) {
        body['user_id'] = userId;
      }
      // Pas de GPS, IP, VPN, durée ou id inventés : seules les valeurs réellement saisies sont enregistrées.

      final res = await http.post(
        Uri.parse('$_baseUrl/pointages'),
        headers: {
          ..._headers,
          'Content-Type': 'application/json',
          'Prefer': 'return=representation',
        },
        body: jsonEncode(body),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        String id = '';
        String statut = '';
        try {
          final decoded = jsonDecode(res.body);
          final row = decoded is List && decoded.isNotEmpty ? decoded.first : (decoded is Map ? decoded : null);
          if (row is Map) {
            id = row['id']?.toString() ?? '';
            statut = (row['statut_validation'] ?? '').toString();
          }
        } catch (_) {}
        return PointageRecord(
          id: id,
          dateHeure: now,
          typePointage: typePointage,
          siteLieu: siteLieu,
          latitude: 0,
          longitude: 0,
          ipAddress: '',
          isVpn: false,
          statutValidation: statut,
        );
      }
    } catch (e) {
      print('Erreur recordPointage: $e');
    }
    return null;
  }

  // -------------------------------------------------------------
  // DEMANDES DE CONGÉS
  // -------------------------------------------------------------
  Future<List<LeaveRequest>> fetchLeaves({String? agentNom, String? agentId, String? matricule}) async {
    try {
      final user = AuthService.instance?.currentUser;
      final nom = (agentNom != null && agentNom.isNotEmpty) ? agentNom : user?.fullName;
      final mat = (matricule != null && matricule.isNotEmpty) ? matricule : user?.matricule;
      final id = (agentId != null && agentId.isNotEmpty) ? agentId : user?.id;
      final filters = <String>[];
      if (nom != null && nom.isNotEmpty) {
        filters.add('agent_nom.eq.${Uri.encodeComponent(nom)}');
        filters.add('membre_nom.eq.${Uri.encodeComponent(nom)}');
      }
      if (id != null && id.isNotEmpty) {
        filters.add('membre_id.eq.${Uri.encodeComponent(id)}');
      }
      if (filters.isEmpty) return [];
      final res = await http.get(
        Uri.parse('$_baseUrl/demandes_conges?or=(${filters.join(',')})&select=*&order=created_at.desc'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((j) => LeaveRequest(
              id: j['id']?.toString() ?? '',
              typeConge: j['type_conge'] ?? 'Annuel',
              dateDebut: DateTime.tryParse(j['date_debut'] ?? '') ?? DateTime.now(),
              dateFin: DateTime.tryParse(j['date_fin'] ?? '') ?? DateTime.now(),
              nombreJours: int.tryParse(j['nombre_jours']?.toString() ?? '1') ?? 1,
              motif: j['motif'] ?? '',
              statut: j['statut'] ?? 'en_attente',
              commentaireAdmin: j['commentaire_admin'] ?? '',
            )).toList();
      }
    } catch (e) {
      print('Erreur fetchLeaves: $e');
    }
    return [];
  }

  Future<bool> createLeaveRequest({
    required String agentNom,
    required String typeConge,
    required DateTime debut,
    required DateTime fin,
    required int jours,
    required String motif,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/demandes_conges'),
        headers: _headers,
        body: jsonEncode({
          'agent_nom': agentNom,
          'type_conge': typeConge,
          'date_debut': debut.toIso8601String().split('T')[0],
          'date_fin': fin.toIso8601String().split('T')[0],
          'nombre_jours': jours,
          'motif': motif,
          'statut': 'en_attente',
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur createLeaveRequest: $e');
      return false;
    }
  }

  Future<bool> updateLeaveRequest({
    required String id,
    required String typeConge,
    required DateTime debut,
    required DateTime fin,
    required int jours,
    required String motif,
  }) async {
    try {
      final res = await http.patch(
        Uri.parse('$_baseUrl/demandes_conges?id=eq.$id'),
        headers: _headers,
        body: jsonEncode({
          'type_conge': typeConge,
          'date_debut': debut.toIso8601String().split('T')[0],
          'date_fin': fin.toIso8601String().split('T')[0],
          'nombre_jours': jours,
          'motif': motif,
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur updateLeaveRequest: $e');
      return false;
    }
  }

  Future<bool> deleteLeaveRequest(String id) async {
    try {
      final res = await http.delete(
        Uri.parse('$_baseUrl/demandes_conges?id=eq.$id'),
        headers: _headers,
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur deleteLeaveRequest: $e');
      return false;
    }
  }

  // -------------------------------------------------------------
  // MESSAGES CHAT
  // -------------------------------------------------------------
  Future<List<ChatMessage>> fetchChatMessages(String canal, {String? myName}) async {
    try {
      final url = canal.startsWith('in.')
          ? '$_baseUrl/messages_chat?canal_type=$canal&order=created_at.asc'
          : '$_baseUrl/messages_chat?canal_type=eq.$canal&order=created_at.asc';
      final res = await http.get(
        Uri.parse(url),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((j) => ChatMessage(
              id: j['id']?.toString() ?? '',
              senderName: j['expediteur_nom'] ?? 'Membre',
              avatar: j['expediteur_avatar'] ?? 'MB',
              message: j['message'] ?? '',
              canal: j['canal_type'] ?? canal,
              timestamp: DateTime.tryParse(j['created_at'] ?? '') ?? DateTime.now(),
              isMe: j['expediteur_nom'] == myName,
            )).toList();
      }
    } catch (e) {
      print('Erreur fetchChat: $e');
    }
    return [];
  }

  Future<bool> sendChatMessage({
    required String senderName,
    required String avatar,
    required String message,
    required String canal,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$_baseUrl/messages_chat'),
        headers: _headers,
        body: jsonEncode({
          'expediteur_nom': senderName,
          'expediteur_avatar': avatar,
          'canal_type': canal,
          'message': message,
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur sendChatMessage: $e');
      return false;
    }
  }

  Future<bool> deleteChatMessage(String id) async {
    try {
      final res = await http.delete(
        Uri.parse('$_baseUrl/messages_chat?id=eq.$id'),
        headers: _headers,
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur deleteChatMessage: $e');
      return false;
    }
  }

  Future<bool> clearChatCanal(String canal) async {
    try {
      final res = await http.delete(
        Uri.parse('$_baseUrl/messages_chat?canal_type=eq.$canal'),
        headers: _headers,
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      print('Erreur clearChatCanal: $e');
      return false;
    }
  }

  // -------------------------------------------------------------
  // RESSOURCES HSE
  // -------------------------------------------------------------
  Future<List<ResourceDoc>> fetchResources() async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/ressources_hse?select=*&order=created_at.desc'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((j) => ResourceDoc(
              id: j['id']?.toString() ?? '',
              titre: j['titre'] ?? 'Document Technique',
              categorie: j['categorie'] ?? 'HSE',
              typeFichier: j['type_fichier'] ?? 'PDF',
              taille: j['taille'] ?? '2.0 MB',
              description: j['description'] ?? '',
              downloadUrl: j['fichier_url'] ?? 'https://jbf-service.com',
            )).toList();
      }
    } catch (e) {
      print('Erreur fetchResources: $e');
    }
    return [];
  }
}
