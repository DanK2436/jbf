import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/client_models.dart';

String _generateUuidV4() {
  final random = Random.secure();
  final values = List<int>.generate(16, (i) => random.nextInt(256));
  values[6] = (values[6] & 0x0f) | 0x40; // Version 4
  values[8] = (values[8] & 0x3f) | 0x80; // Variant RFC4122
  return [
    values.sublist(0, 4).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    values.sublist(4, 6).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    values.sublist(6, 8).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    values.sublist(8, 10).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    values.sublist(10, 16).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
  ].join('-');
}

class AuthService {
  static AuthService? instance;
  static String? _sharedAccessToken;

  static void setSharedAccessToken(String? token) {
    final t = (token ?? '').trim();
    if (t.isNotEmpty && !t.startsWith('token-') && !t.startsWith('jbf-token-')) {
      _sharedAccessToken = t;
    } else {
      _sharedAccessToken = null;
    }
  }

  AuthService() {
    instance = this;
    setSharedAccessToken(currentAccessToken);
  }

  static Map<String, String> restHeaders({Map<String, String>? extra}) {
    final token = _sharedAccessToken ?? instance?.currentAccessToken;
    final usable = token != null &&
        token.isNotEmpty &&
        !token.startsWith('token-') &&
        !token.startsWith('jbf-token-');
    final headers = <String, String>{
      'apikey': AppConfig.supabaseAnonKey,
      'Authorization': 'Bearer ${usable ? token! : AppConfig.supabaseAnonKey}',
      'Content-Type': 'application/json',
    };
    if (extra != null) headers.addAll(extra);
    return headers;
  }


  static const String _sessionKey = 'jbf_client_session_data';
  ClientUser? _currentUser;

  ClientUser? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  String? get currentAccessToken => _currentUser?.token;

  bool _isUsableAccessToken(String? token) {
    final t = (token ?? '').trim();
    return t.isNotEmpty && !t.startsWith('token-');
  }

  bool _isClientRole(String role) {
    final r = role.toLowerCase();
    return r == 'client' || r.contains('partenaire');
  }

  Future<bool> _accessTokenIsValid(String token) async {
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/auth/v1/user'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 6));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> tryAutoLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_sessionKey);
      if (jsonStr == null) return false;
      final map = jsonDecode(jsonStr);
      final user = ClientUser.fromJson(map);
      if (!_isUsableAccessToken(user.token) || !_isClientRole(user.role)) {
        await logout();
        return false;
      }
      final valid = await _accessTokenIsValid(user.token!);
      if (!valid) {
        await logout();
        return false;
      }
      _currentUser = user;
      setSharedAccessToken(currentAccessToken);
      await _refreshProfileFromDatabase();
      if (_currentUser == null) return false;
      _verifyAccountStatus();
      return true;
    } catch (_) {}
    return false;
  }

  Future<void> _refreshProfileFromDatabase() async {
    if (_currentUser == null) return;
    final token = currentAccessToken;
    if (token == null || token.isEmpty) return;
    try {
      Future<List<dynamic>> load(String filter) async {
        final res = await http.get(
          Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?$filter&select=*'),
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) return [];
        final decoded = jsonDecode(res.body);
        return decoded is List ? decoded : [];
      }

      List<dynamic> list = [];
      if (_currentUser!.id.isNotEmpty) {
        list = await load('id=eq.${_currentUser!.id}');
        if (list.isEmpty) list = await load('user_id=eq.${_currentUser!.id}');
      }
      if (list.isEmpty && _currentUser!.email.isNotEmpty) {
        list = await load('email=ilike.${Uri.encodeComponent(_currentUser!.email)}');
      }
      if (list.isEmpty) return;
      final profile = Map<String, dynamic>.from(list.first as Map);
      profile['token'] = token;
      final refreshed = ClientUser.fromJson(profile);
      _currentUser = refreshed;
      setSharedAccessToken(token);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, jsonEncode(refreshed.toJson()));
    } catch (_) {}
  }

  Future<bool> _profileEmailExists(String email) async {
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?email=ilike.${Uri.encodeComponent(email)}&select=id'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return false;
      final decoded = jsonDecode(res.body);
      return decoded is List && decoded.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String _alreadyExistsMessage() => 'Un compte existe déjà avec cette adresse.';

  bool _authSignupLooksExisting(int status, dynamic body) {
    if (body is Map) {
      final identities = body['user']?['identities'] ?? body['identities'];
      if (identities is List && identities.isEmpty && (body['user']?['id'] != null || body['id'] != null)) {
        return true;
      }
      final msg = (body['msg'] ?? body['error_description'] ?? body['error'] ?? body['message'] ?? '').toString().toLowerCase();
      if (msg.contains('already') || msg.contains('registered') || msg.contains('déjà') || msg.contains('exists')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _verifyAccountStatus() async {
    if (_currentUser == null) return;
    try {
      final url = '${AppConfig.supabaseUrl}/rest/v1/profiles?id=eq.${_currentUser!.id}&select=is_disabled,statut_compte';
      final res = await http.get(
        Uri.parse(url),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      ).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        if (list.isNotEmpty) {
          final p = list.first;
          if (p['is_disabled'] == true || p['statut_compte'] == 'desactive') {
            await logout();
          }
        }
      }
    } catch (_) {}
  }

  /// Connexion Client Réelle via Supabase Auth
  Future<Map<String, dynamic>> login(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPass = password.trim();

    if (cleanEmail.isEmpty || cleanPass.isEmpty) {
      return {'success': false, 'error': 'Veuillez renseigner votre email et mot de passe.'};
    }

    try {
      // 1. Appel Supabase Auth
      final authUrl = '${AppConfig.supabaseUrl}/auth/v1/token?grant_type=password';
      final authRes = await http.post(
        Uri.parse(authUrl),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': cleanEmail,
          'password': cleanPass,
        }),
      ).timeout(const Duration(seconds: 6));

      if (authRes.statusCode == 200) {
        final authData = jsonDecode(authRes.body);
        final accessToken = authData['access_token'];
        final userId = authData['user']?['id'];

        Future<List<dynamic>> loadProfiles(String filter) async {
          final res = await http.get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?$filter&select=*'),
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer $accessToken',
            },
          );
          if (res.statusCode != 200) return [];
          final decoded = jsonDecode(res.body);
          return decoded is List ? decoded : [];
        }

        List<dynamic> profList = [];
        if (userId != null) {
          profList = await loadProfiles('id=eq.$userId');
          if (profList.isEmpty) {
            profList = await loadProfiles('user_id=eq.$userId');
          }
        }
        if (profList.isEmpty) {
          profList = await loadProfiles('email=eq.$cleanEmail');
        }

        if (profList.isEmpty) {
          return {
            'success': false,
            'error': 'Aucun profil client n\'est associé à ce compte Auth.',
          };
        }

        final profile = profList.first;
        if (profile['is_disabled'] == true || profile['statut_compte'] == 'desactive') {
          return {'success': false, 'error': 'Votre compte client a été désactivé par l\'administration JBF.'};
        }
        final role = (profile['role'] ?? '').toString();
        if (!_isClientRole(role)) {
          return {
            'success': false,
            'error': 'Ce compte n\'a pas le rôle client requis pour cet espace.',
          };
        }

        profile['token'] = accessToken;
        _currentUser = ClientUser.fromJson(profile);
        setSharedAccessToken(currentAccessToken);
        await completeLogin();
        return {'success': true};
      }

      return {
        'success': false,
        'error': 'Adresse email ou mot de passe incorrect.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Impossible de joindre le serveur d\'authentification : ${e.toString()}',
      };
    }
  }

  /// Envoi d'un code OTP à 6 chiffres pour connexion client sans mot de passe
  Future<Map<String, dynamic>> sendLoginOtp(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return {'success': false, 'error': 'Veuillez saisir une adresse email valide.'};
    }
    try {
      final res = await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/auth/v1/otp'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'email': cleanEmail}),
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return {'success': true, 'message': 'Un code de connexion a été envoyé par email.'};
      }
      return {
        'success': false,
        'error': 'Impossible d\'envoyer un code Auth pour le moment. Utilisez votre mot de passe.',
      };
    } catch (e) {
      return {'success': false, 'error': 'Impossible de joindre le serveur d\'authentification.'};
    }
  }

  /// Validation du code OTP via Supabase Auth, puis chargement du profil.
  Future<Map<String, dynamic>> verifyOtpAndLogin(String email, String code) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();

    if (cleanCode.length != 6) {
      return {'success': false, 'error': 'Veuillez renseigner les 6 chiffres du code OTP.'};
    }

    try {
      final verifyRes = await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/auth/v1/verify'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'type': 'email',
          'email': cleanEmail,
          'token': cleanCode,
        }),
      ).timeout(const Duration(seconds: 8));

      if (verifyRes.statusCode != 200) {
        return {'success': false, 'error': 'Code OTP invalide ou expiré.'};
      }

      final authData = jsonDecode(verifyRes.body);
      final accessToken = (authData['access_token'] ?? '').toString();
      final userId = authData['user']?['id']?.toString();
      if (accessToken.isEmpty) {
        return {'success': false, 'error': 'La session Auth n\'a pas pu être établie.'};
      }

      Future<List<dynamic>> loadProfiles(String filter) async {
        final res = await http.get(
          Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?$filter&select=*'),
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer $accessToken',
          },
        );
        if (res.statusCode != 200) return [];
        final decoded = jsonDecode(res.body);
        return decoded is List ? decoded : [];
      }

      List<dynamic> profList = [];
      if (userId != null) {
        profList = await loadProfiles('id=eq.$userId');
        if (profList.isEmpty) profList = await loadProfiles('user_id=eq.$userId');
      }
      if (profList.isEmpty) {
        profList = await loadProfiles('email=eq.$cleanEmail');
      }
      if (profList.isEmpty) {
        return {'success': false, 'error': 'Aucun profil client n\'est associé à ce compte Auth.'};
      }

      final profile = Map<String, dynamic>.from(profList.first as Map);
      if (profile['is_disabled'] == true || profile['statut_compte'] == 'desactive') {
        return {'success': false, 'error': 'Votre compte client a été désactivé par l\'administration JBF.'};
      }
      if (!_isClientRole((profile['role'] ?? '').toString())) {
        return {'success': false, 'error': 'Ce compte n\'a pas le rôle client requis pour cet espace.'};
      }

      profile['token'] = accessToken;
      _currentUser = ClientUser.fromJson(profile);
      setSharedAccessToken(currentAccessToken);
      await completeLogin();
      return {'success': true};
    } catch (e) {
      return {'success': false, 'error': 'Erreur lors de la connexion OTP.'};
    }
  }

  Future<void> completeLogin() async {
    if (_currentUser == null) return;
    setSharedAccessToken(currentAccessToken);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(_currentUser!.toJson()));
  }

  /// Inscription d'un nouveau compte client dans Supabase
  Future<Map<String, dynamic>> register({
    required String companyName,
    required String contactName,
    required String email,
    required String phone,
    required String password,
    required String sector,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPass = password.trim();

    if (cleanEmail.isEmpty || cleanPass.isEmpty || contactName.trim().isEmpty) {
      return {'success': false, 'error': 'Veuillez remplir tous les champs obligatoires.'};
    }

    if (await _profileEmailExists(cleanEmail)) {
      return {'success': false, 'error': _alreadyExistsMessage()};
    }

    try {
      final signupUrl = '${AppConfig.supabaseUrl}/auth/v1/signup';
      final res = await http.post(
        Uri.parse(signupUrl),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': cleanEmail,
          'password': cleanPass,
          'data': {
            'full_name': contactName.trim(),
            'company_name': companyName.trim(),
            'phone': phone.trim(),
            'sector': sector,
            'role': 'client',
          }
        }),
      ).timeout(const Duration(seconds: 8));

      dynamic authJson;
      try {
        authJson = jsonDecode(res.body);
      } catch (_) {
        authJson = {};
      }

      if (_authSignupLooksExisting(res.statusCode, authJson)) {
        return {'success': false, 'error': _alreadyExistsMessage()};
      }

      if (res.statusCode != 200 && res.statusCode != 201) {
        return {
          'success': false,
          'error': (authJson is Map ? (authJson['msg'] ?? authJson['error_description'] ?? authJson['error'] ?? authJson['message']) : null) ?? 'Erreur lors de l\'inscription.',
        };
      }

      final String? clientUserId = (authJson is Map ? (authJson['user']?['id'] ?? authJson['id']) : null)?.toString();
      if (clientUserId == null || clientUserId.isEmpty) {
        return {'success': false, 'error': 'Supabase Auth n\'a pas renvoyé d\'identifiant utilisateur.'};
      }

      final profileRes = await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({
          'id': clientUserId,
          'user_id': clientUserId,
          'email': cleanEmail,
          'full_name': contactName.trim(),
          'nom_complet': contactName.trim(),
          'company': companyName.trim(),
          'entreprise': companyName.trim(),
          'phone': phone.trim(),
          'telephone': phone.trim(),
          'secteur': sector,
          'role': 'client',
          'statut_compte': 'actif',
          'statut': 'actif',
          'is_disabled': false,
          'is_verified': false,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        }),
      );

      if (profileRes.statusCode >= 400) {
        final lower = profileRes.body.toLowerCase();
        if (lower.contains('duplicate') || lower.contains('unique') || lower.contains('already')) {
          return {'success': false, 'error': _alreadyExistsMessage()};
        }
        return {
          'success': false,
          'error': 'Le compte Auth a été créé, mais le profil n\'a pas pu être enregistré. Contactez le support avant de réessayer.',
        };
      }

      final loginRes = await login(cleanEmail, cleanPass);
      if (loginRes['success'] == true) return loginRes;
      return {
        'success': true,
        'pending_confirmation': true,
        'message': 'Compte créé. Confirmez votre e-mail, puis connectez-vous. Vos informations de profil sont enregistrées et ne seront pas écrasées à la prochaine connexion.',
      };
    } catch (e) {
      return {'success': false, 'error': 'Impossible de contacter le serveur : ${e.toString()}'};
    }
  }

  Future<void> updateCurrentUser(ClientUser updated) async {
    _currentUser = updated;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, jsonEncode(updated.toJson()));
    } catch (_) {}
  }

  Future<void> logout() async {
    _currentUser = null;
    setSharedAccessToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }
}
