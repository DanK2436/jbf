import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/membre_models.dart';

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


  static const String _sessionKey = 'jbf_membre_session_data';
  MembreUser? _currentUser;
  String? _pendingEmail;

  MembreUser? get currentUser => _currentUser;
  String? get pendingEmail => _pendingEmail;
  bool get isLoggedIn => _currentUser != null;
  String? get currentAccessToken => _currentUser?.token;

  bool _isUsableAccessToken(String token) {
    return token.isNotEmpty && !token.startsWith('token-');
  }

  bool _isMembreRole(String role) {
    final r = role.toLowerCase();
    if (r.isEmpty) return false;
    if (r.contains('admin') || r.contains('direction') || r == 'client' || r.contains('partenaire')) {
      return false;
    }
    return r.contains('membre') ||
        r.contains('member') ||
        r.contains('collaborateur') ||
        r.contains('agent') ||
        r.contains('employ') ||
        r.contains('technicien');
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
      final user = MembreUser.fromJson(map);
      if (!_isUsableAccessToken(user.token) || !_isMembreRole(user.role)) {
        await logout();
        return false;
      }
      final valid = await _accessTokenIsValid(user.token);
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

  /// Authentification Réelle Collaborateur JBF via Supabase
  Future<Map<String, dynamic>> verifyPasswordOnly(String identifier, String password) async {
    final cleanId = identifier.trim();
    final cleanPass = password.trim();

    if (cleanId.isEmpty || cleanPass.isEmpty) {
      return {'success': false, 'error': 'Veuillez saisir votre matricule ou email et votre mot de passe.'};
    }

    final lowerId = cleanId.toLowerCase();

    try {
      // Refus uniquement si le compte figure dans admin_accounts (rôle réel), pas une liste d'e-mails figée.
      try {
        final adminCheck = await http.get(
          Uri.parse('${AppConfig.supabaseUrl}/rest/v1/admin_accounts?email=eq.$lowerId&select=email'),
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          },
        ).timeout(const Duration(seconds: 3));
        if (adminCheck.statusCode == 200) {
          final List aList = jsonDecode(adminCheck.body);
          if (aList.isNotEmpty) {
            return {
              'success': false,
              'error': 'Les identifiants administrateurs ne sont pas autorisés sur l\'espace Membre. Veuillez utiliser JBF Admin.'
            };
          }
        }
      } catch (_) {}

      String emailToAuth = cleanId.toLowerCase();
      final isEmail = cleanId.contains('@');

      // 1. Si matricule ou téléphone fourni, retrouver l'email associé
      if (!isEmail) {
        final lookupUrl = '${AppConfig.supabaseUrl}/rest/v1/profiles?or=(matricule.ilike.${Uri.encodeComponent(cleanId)},phone.ilike.${Uri.encodeComponent(cleanId)},telephone.ilike.${Uri.encodeComponent(cleanId)},email.ilike.${Uri.encodeComponent(cleanId)})&select=*';
        final lookupRes = await http.get(
          Uri.parse(lookupUrl),
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          },
        ).timeout(const Duration(seconds: 5));

        if (lookupRes.statusCode == 200) {
          final List<dynamic> list = jsonDecode(lookupRes.body);
          if (list.isNotEmpty) {
            final p = list.first;
            if (p['is_disabled'] == true || p['statut_compte'] == 'desactive') {
              return {'success': false, 'error': 'Votre compte a été désactivé par l\'administrateur JBF.'};
            }
            if (p['email'] != null && (p['email'] as String).isNotEmpty) {
              emailToAuth = (p['email'] as String).trim().toLowerCase();
            }
          }
        }
      }

      // 2. Authentification auprès de Supabase Auth
      final authUrl = '${AppConfig.supabaseUrl}/auth/v1/token?grant_type=password';
      final authRes = await http.post(
        Uri.parse(authUrl),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': emailToAuth,
          'password': cleanPass,
        }),
      ).timeout(const Duration(seconds: 6));

      if (authRes.statusCode == 200) {
        final authData = jsonDecode(authRes.body);
        final accessToken = authData['access_token'];
        final userId = authData['user']?['id'];

        // 3. Charger le profil réel
        List<dynamic> profList = [];
        final profileUrl = '${AppConfig.supabaseUrl}/rest/v1/profiles?id=eq.$userId&select=*';
        final profRes = await http.get(
          Uri.parse(profileUrl),
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer $accessToken',
          },
        );

        if (profRes.statusCode == 200) {
          profList = jsonDecode(profRes.body);
        }

        if (profList.isEmpty && userId != null) {
          final byUserId = await http.get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?user_id=eq.$userId&select=*'),
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer $accessToken',
            },
          );
          if (byUserId.statusCode == 200) {
            profList = jsonDecode(byUserId.body);
          }
        }

        // Si non trouvé par ID, chercher par email
        if (profList.isEmpty) {
          final profByEmailRes = await http.get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?email=eq.$emailToAuth&select=*'),
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
            },
          );
          if (profByEmailRes.statusCode == 200) {
            final List<dynamic> emailList = jsonDecode(profByEmailRes.body);
            if (emailList.isNotEmpty) {
              profList = emailList;
            }
          }
        }

        if (profList.isNotEmpty) {
          final profile = profList.first;
          final role = (profile['role'] ?? '').toString().toLowerCase();
          if (!_isMembreRole(role)) {
            return {
              'success': false,
              'error': 'Ce compte n\'a pas le rôle collaborateur requis pour l\'espace membre.',
            };
          }

          if (profile['is_disabled'] == true || profile['statut_compte'] == 'desactive') {
            return {'success': false, 'error': 'Votre compte a été désactivé par la Direction JBF.'};
          }

          profile['token'] = accessToken;
          _currentUser = MembreUser.fromJson(profile);
          setSharedAccessToken(currentAccessToken);
          _pendingEmail = profile['email'];
          await completeLogin();
          return {'success': true, 'user': _currentUser, 'email': _pendingEmail};
        } else {
          return {
            'success': false,
            'error': 'Aucun profil collaborateur n\'est associé à ce compte Auth.',
          };
        }
      }

      return {
        'success': false,
        'error': 'Matricule/Email ou mot de passe incorrect.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de connexion au serveur : ${e.toString()}',
      };
    }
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
      if (list.isEmpty && _currentUser!.matricule.isNotEmpty) {
        list = await load('matricule=eq.${Uri.encodeComponent(_currentUser!.matricule)}');
      }
      if (list.isEmpty) return;
      final profile = Map<String, dynamic>.from(list.first as Map);
      profile['token'] = token;
      final refreshed = MembreUser.fromJson(profile);
      _currentUser = refreshed;
      setSharedAccessToken(token);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, jsonEncode(refreshed.toJson()));
    } catch (_) {}
  }

  Future<void> completeLogin() async {
    if (_currentUser == null) return;
    setSharedAccessToken(currentAccessToken);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(_currentUser!.toJson()));
  }

  Future<void> updateCurrentUser(MembreUser updated) async {
    _currentUser = updated;
    setSharedAccessToken(currentAccessToken);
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
