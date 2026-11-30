import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/membre_models.dart';
import 'pointage_qr.dart';

class SupabaseService {
  static final SupabaseService _instance = SupabaseService._internal();
  factory SupabaseService() => _instance;
  SupabaseService._internal();

  static const String _baseUrl = '${AppConfig.supabaseUrl}/rest/v1';
  static const Map<String, String> _headers = {
    'apikey': AppConfig.supabaseAnonKey,
    'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
    'Content-Type': 'application/json',
    'Prefer': 'return=representation',
  };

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
          final named = (j['responsable_jbf'] ?? '').toString().trim();
          final chef = named.isNotEmpty ? named : (j['assigned_to'] ?? '').toString();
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
  Future<int> countPendingLeaves({required String agentNom, String? membreId}) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/demandes_conges?select=statut,membre_nom,agent_nom,membre_id'),
        headers: _headers,
      );
      if (res.statusCode != 200) return 0;
      final List<dynamic> list = jsonDecode(res.body);
      final nom = agentNom.trim().toLowerCase();
      final id = (membreId ?? '').trim().toLowerCase();
      return list.where((row) {
        final map = Map<String, dynamic>.from(row as Map);
        final statut = (map['statut'] ?? '').toString().toLowerCase();
        if (statut != 'en_attente' && statut != 'nouveau') return false;
        final who = '${map['membre_nom'] ?? ''} ${map['agent_nom'] ?? ''} ${map['membre_id'] ?? ''}'.toLowerCase();
        return (nom.isNotEmpty && who.contains(nom)) || (id.isNotEmpty && who.contains(id));
      }).length;
    } catch (_) {
      return 0;
    }
  }

  Future<int> countPointagesThisMonth({String? matricule, String? agentNom}) async {
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, 1).toUtc().toIso8601String();
      var url = '$_baseUrl/pointages?select=id,matricule,agent_nom,date_heure&date_heure=gte.$start';
      final res = await http.get(Uri.parse(url), headers: _headers);
      if (res.statusCode != 200) return 0;
      final List<dynamic> list = jsonDecode(res.body);
      final mat = (matricule ?? '').trim().toLowerCase();
      final nom = (agentNom ?? '').trim().toLowerCase();
      return list.where((row) {
        final map = Map<String, dynamic>.from(row as Map);
        final rowMat = (map['matricule'] ?? '').toString().toLowerCase();
        final rowNom = (map['agent_nom'] ?? '').toString().toLowerCase();
        if (mat.isNotEmpty && rowMat == mat) return true;
        if (nom.isNotEmpty && rowNom.contains(nom)) return true;
        return false;
      }).length;
    } catch (_) {
      return 0;
    }
  }

  Future<List<PointageRecord>> fetchPointages({String? matricule}) async {
    try {
      String url = '$_baseUrl/pointages?select=*&order=date_heure.desc';
      if (matricule != null && matricule.isNotEmpty) {
        url = '$_baseUrl/pointages?matricule=eq.$matricule&order=date_heure.desc';
      }
      final res = await http.get(Uri.parse(url), headers: _headers);
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((j) => PointageRecord(
              id: j['id']?.toString() ?? '',
              dateHeure: DateTime.tryParse(j['date_heure'] ?? '') ?? DateTime.now(),
              typePointage: j['type_pointage'] ?? 'entree',
              siteLieu: j['site_lieu'] ?? 'RDC',
              latitude: (j['latitude'] as num?)?.toDouble() ?? -10.7183,
              longitude: (j['longitude'] as num?)?.toDouble() ?? 25.4729,
              ipAddress: j['ip_address'] ?? '127.0.0.1',
              isVpn: j['is_vpn'] == true,
              statutValidation: j['statut_validation'] ?? 'valide',
              heuresNormales: (j['heures_normales'] as num?)?.toDouble() ?? 8.0,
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
      final body = {
        'agent_nom': agentNom,
        'matricule': matricule,
        'site_lieu': siteLieu,
        'type_pointage': typePointage,
        'date_heure': now.toIso8601String(),
        'latitude': -10.7183,
        'longitude': 25.4729,
        'precision_gps': 8.5,
        'ip_address': '105.101.44.12 (Airtel RDC)',
        'is_vpn': false,
        'statut_validation': 'valide',
        'heures_normales': typePointage == 'sortie' ? 8.0 : 0.0,
        'heures_supplementaires': 0.0,
      };

      final res = await http.post(
        Uri.parse('$_baseUrl/pointages'),
        headers: _headers,
        body: jsonEncode(body),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        return PointageRecord(
          id: 'PT-NEW',
          dateHeure: now,
          typePointage: typePointage,
          siteLieu: siteLieu,
          latitude: -10.7183,
          longitude: 25.4729,
          ipAddress: '105.101.44.12 (Airtel RDC)',
          isVpn: false,
          statutValidation: 'valide',
        );
      }
    } catch (e) {
      print('Erreur recordPointage: $e');
    }
    return null;
  }

  Future<Map<String, String>> _presenceConfig() async {
    final res = await http.get(
      Uri.parse('$_baseUrl/config_cles_api?select=cle_nom,cle_valeur&cle_nom=in.(pointage_qr_token,pointage_qr_until)'),
      headers: _headers,
    );
    final values = <String, String>{};
    if (res.statusCode != 200) return values;
    final rows = jsonDecode(res.body);
    if (rows is! List) return values;
    for (final row in rows) {
      values[(row['cle_nom'] ?? '').toString()] = (row['cle_valeur'] ?? '').toString();
    }
    return values;
  }

  Future<void> _savePresenceKey(String key, String value) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/config_cles_api?on_conflict=cle_nom'),
      headers: {..._headers, 'Prefer': 'resolution=merge-duplicates,return=minimal'},
      body: jsonEncode({'cle_nom': key, 'cle_valeur': value}),
    );
    if (res.statusCode >= 400) {
      await http.patch(
        Uri.parse('$_baseUrl/config_cles_api?cle_nom=eq.$key'),
        headers: _headers,
        body: jsonEncode({'cle_valeur': value}),
      );
    }
  }

  Future<http.Response> _postPointage(Map<String, dynamic> body) async {
    final payload = Map<String, dynamic>.from(body);
    late http.Response last;
    for (var attempt = 0; attempt < 8; attempt++) {
      last = await http.post(
        Uri.parse('$_baseUrl/pointages'),
        headers: _headers,
        body: jsonEncode(payload),
      );
      if (last.statusCode >= 200 && last.statusCode < 300) return last;
      final match = RegExp(r"Could not find the '([^']+)' column").firstMatch(last.body);
      final column = match?.group(1);
      if (column == null || !payload.containsKey(column)) return last;
      payload.remove(column);
    }
    return last;
  }

  Future<PointageScanResult> pointerAvecQr({
    required String agentNom,
    required String matricule,
    required String siteLieu,
    required String rawCode,
  }) async {
    final token = PointageQr.tokenFrom(rawCode);
    if (token == null) {
      return const PointageScanResult(false, 'Ce QR n\'est pas un code de présence JBF.');
    }
    final config = await _presenceConfig();
    final current = config['pointage_qr_token'] ?? '';
    final until = int.tryParse(config['pointage_qr_until'] ?? '') ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (current.isEmpty || current != token || until <= nowMs) {
      return const PointageScanResult(false, 'Ce code a expiré ou a déjà été scanné. Scannez le nouveau QR.');
    }

    final used = await http.get(
      Uri.parse('$_baseUrl/pointages?select=id&ip_address=eq.${Uri.encodeComponent('qr:$token')}&limit=1'),
      headers: _headers,
    );
    if (used.statusCode == 200) {
      final rows = jsonDecode(used.body);
      if (rows is List && rows.isNotEmpty) {
        return const PointageScanResult(false, 'Ce code a déjà servi. Il est remplacé après chaque scan.');
      }
    }

    final mine = await fetchPointages(matricule: matricule);
    final today = DateTime.now();
    final todayRows = mine.where((row) => row.dateHeure.year == today.year && row.dateHeure.month == today.month && row.dateHeure.day == today.day);
    final hasEntree = todayRows.any((row) => row.typePointage == 'entree');
    final hasSortie = todayRows.any((row) => row.typePointage == 'sortie');
    if (hasEntree && hasSortie) {
      return const PointageScanResult(false, 'Votre présence du jour est déjà complète.');
    }
    final type = hasEntree ? 'sortie' : 'entree';

    final res = await _postPointage({
      'agent_nom': agentNom,
      'matricule': matricule,
      'site_lieu': siteLieu.trim().isEmpty ? 'Présence du jour' : siteLieu.trim(),
      'type_pointage': type,
      'date_heure': DateTime.now().toIso8601String(),
      'statut_validation': 'valide',
      'heures_normales': type == 'sortie' ? 8 : 0,
      'heures_supplementaires': 0,
      'is_vpn': false,
      'ip_address': 'qr:$token',
    });
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final detail = res.body.length > 160 ? res.body.substring(0, 160) : res.body;
      return PointageScanResult(false, 'La présence n\'a pas été enregistrée. $detail');
    }

    final fresh = PointageQr.mint();
    final next = DateTime.now().millisecondsSinceEpoch + PointageQr.lifetime.inMilliseconds;
    await _savePresenceKey('pointage_qr_token', fresh);
    await _savePresenceKey('pointage_qr_until', '$next');
    final label = type == 'entree' ? 'Entrée' : 'Sortie';
    return PointageScanResult(true, '$label enregistrée. Le QR a expiré et un nouveau code est affiché.');
  }

  // -------------------------------------------------------------
  // DEMANDES DE CONGÉS
  // -------------------------------------------------------------
  Future<List<LeaveRequest>> fetchLeaves({String? agentNom, String? membreId, String? matricule}) async {
    try {
      final res = await http.get(
        Uri.parse('$_baseUrl/demandes_conges?select=*&order=created_at.desc'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        final nom = (agentNom ?? '').trim().toLowerCase();
        final id = (membreId ?? '').trim().toLowerCase();
        final mat = (matricule ?? '').trim().toLowerCase();
        return list.where((row) {
          final j = Map<String, dynamic>.from(row as Map);
          final who = '${j['agent_nom'] ?? ''} ${j['membre_nom'] ?? ''} ${j['membre_id'] ?? ''} ${j['matricule'] ?? ''}'.toLowerCase();
          if (nom.isNotEmpty && who.contains(nom)) return true;
          if (id.isNotEmpty && who.contains(id)) return true;
          if (mat.isNotEmpty && who.contains(mat)) return true;
          return false;
        }).map((row) {
          final j = Map<String, dynamic>.from(row as Map);
          return LeaveRequest(
            id: j['id']?.toString() ?? '',
            agentNom: (j['agent_nom'] ?? j['membre_nom'] ?? '').toString(),
            typeConge: j['type_conge'] ?? 'Annuel',
            dateDebut: DateTime.tryParse(j['date_debut']?.toString() ?? '') ?? DateTime.now(),
            dateFin: DateTime.tryParse(j['date_fin']?.toString() ?? '') ?? DateTime.now(),
            nombreJours: int.tryParse((j['nombre_jours'] ?? j['jours_ouvrables'] ?? '1').toString()) ?? 1,
            motif: j['motif'] ?? '',
            statut: j['statut'] ?? 'en_attente',
            commentaireAdmin: (j['commentaire_admin'] ?? j['remarques'] ?? j['motif_rejet'] ?? '').toString(),
          );
        }).toList();
      }
    } catch (e) {
      print('Erreur fetchLeaves: $e');
    }
    return [];
  }

  Future<bool> createLeaveRequest({
    required String agentNom,
    required String membreId,
    required String matricule,
    required String typeConge,
    required DateTime debut,
    required DateTime fin,
    required int jours,
    required String motif,
  }) async {
    final payload = <String, dynamic>{
      'agent_nom': agentNom,
      'membre_nom': agentNom,
      'membre_id': membreId,
      'matricule': matricule,
      'type_conge': typeConge,
      'date_debut': debut.toIso8601String().split('T')[0],
      'date_fin': fin.toIso8601String().split('T')[0],
      'nombre_jours': jours,
      'jours_ouvrables': jours,
      'motif': motif,
      'statut': 'en_attente',
    };
    try {
      for (var attempt = 0; attempt < 8; attempt++) {
        final res = await http.post(
          Uri.parse('$_baseUrl/demandes_conges'),
          headers: _headers,
          body: jsonEncode(payload),
        );
        if (res.statusCode >= 200 && res.statusCode < 300) return true;
        String message = res.body;
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['message'] != null) message = decoded['message'].toString();
        } catch (_) {}
        final missing = RegExp(r"Could not find the '([^']+)' column").firstMatch(message);
        if (missing != null && payload.containsKey(missing.group(1))) {
          payload.remove(missing.group(1));
          continue;
        }
        print('Erreur createLeaveRequest: $message');
        return false;
      }
      return false;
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
  Future<List<ChatMessage>> fetchChatMessages(String canal, {String? myName, String? rawFilter}) async {
    try {
      final query = rawFilter ?? 'canal_type=eq.${Uri.encodeComponent(canal)}';
      final res = await http.get(
        Uri.parse('$_baseUrl/messages_chat?$query&order=created_at.asc'),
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
    String? expediteurId,
    String? sectionNom,
  }) async {
    final payload = <String, dynamic>{
      'expediteur_id': expediteurId ?? senderName,
      'expediteur_nom': senderName,
      'expediteur_avatar': avatar,
      'canal_type': canal,
      'section_nom': sectionNom ?? '',
      'message': message,
      'created_at': DateTime.now().toIso8601String(),
    };
    try {
      for (var attempt = 0; attempt < 6; attempt++) {
        final res = await http.post(
          Uri.parse('$_baseUrl/messages_chat'),
          headers: _headers,
          body: jsonEncode(payload),
        );
        if (res.statusCode >= 200 && res.statusCode < 300) return true;
        String error = res.body;
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['message'] != null) error = decoded['message'].toString();
        } catch (_) {}
        final missing = RegExp(r"Could not find the '([^']+)' column").firstMatch(error);
        if (missing != null && payload.containsKey(missing.group(1))) {
          payload.remove(missing.group(1));
          continue;
        }
        print('Erreur sendChatMessage: $error');
        return false;
      }
      return false;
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
