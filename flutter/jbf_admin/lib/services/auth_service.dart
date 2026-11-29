import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/admin_models.dart';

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


  static const String _sessionKey = 'jbf_admin_session_data';
  AdminUser? _currentUser;

  AdminUser? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  String? get currentAccessToken => _currentUser?.token;

  bool _isAdminRole(String role) {
    final r = role.toLowerCase();
    return r.contains('admin') || r.contains('direction') || r.contains('super');
  }

  bool _isUsableAccessToken(String token) {
    return token.isNotEmpty && !token.startsWith('token-');
  }

  Future<bool> _accessTokenIsValid(String token) async {
    if (!_isUsableAccessToken(token)) return false;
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

  Future<Map<String, dynamic>?> _fetchProfile({
    required String accessToken,
    String? userId,
    required String email,
  }) async {
    Future<Map<String, dynamic>?> query(String filter) async {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?$filter&select=*'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer $accessToken',
        },
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final List list = jsonDecode(res.body);
      if (list.isEmpty) return null;
      return Map<String, dynamic>.from(list.first as Map);
    }

    if (userId != null && userId.isNotEmpty) {
      final byId = await query('id=eq.${Uri.encodeComponent(userId)}');
      if (byId != null) return byId;
      final byUserId = await query('user_id=eq.${Uri.encodeComponent(userId)}');
      if (byUserId != null) return byUserId;
    }
    if (email.isNotEmpty) {
      return query('email=eq.${Uri.encodeComponent(email)}');
    }
    return null;
  }

  Future<bool> tryAutoLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_sessionKey);
      if (jsonStr == null) return false;
      final map = jsonDecode(jsonStr);
      final token = (map['token'] ?? '').toString();
      if (!_isUsableAccessToken(token)) {
        await logout();
        return false;
      }
      final valid = await _accessTokenIsValid(token);
      if (!valid) {
        await logout();
        return false;
      }
      _currentUser = AdminUser.fromJson(map);
      setSharedAccessToken(currentAccessToken);
      if (!_isAdminRole(_currentUser!.role)) {
        await logout();
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Vérifie le mot de passe auprès de Supabase Auth uniquement.
  Future<Map<String, dynamic>> verifyPasswordOnly(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPass = password.trim();

    if (cleanEmail.isEmpty || cleanPass.isEmpty) {
      return {'success': false, 'error': 'Veuillez saisir votre email et votre mot de passe administrateur.'};
    }

    try {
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
      ).timeout(const Duration(seconds: 8));

      if (authRes.statusCode != 200) {
        return {
          'success': false,
          'error': 'Identifiants administrateur incorrects, ou compte Auth introuvable.',
        };
      }

      final authData = jsonDecode(authRes.body);
      final accessToken = (authData['access_token'] ?? '').toString();
      final userId = authData['user']?['id']?.toString();
      if (accessToken.isEmpty) {
        return {'success': false, 'error': 'La session Auth n\'a pas pu être établie.'};
      }

      final profile = await _fetchProfile(accessToken: accessToken, userId: userId, email: cleanEmail);
      if (profile == null) {
        return {
          'success': false,
          'error': 'Aucun profil administrateur n\'est associé à ce compte Auth.',
        };
      }

      if (profile['is_disabled'] == true || profile['statut_compte'] == 'desactive') {
        return {'success': false, 'error': 'Ce compte administrateur a été désactivé.'};
      }

      final role = (profile['role'] ?? '').toString();
      if (!_isAdminRole(role)) {
        return {
          'success': false,
          'error': 'Ce compte n\'a pas un rôle administrateur ou direction.',
        };
      }

      profile['token'] = accessToken;
      _currentUser = AdminUser.fromJson(profile);
      setSharedAccessToken(currentAccessToken);

      // Seul l'admin général doit encore valider un OTP Auth. Un sous-admin
      // entre après le mot de passe, sans étape OTP, session persistée ici.
      final requiresOtp = _currentUser!.isGeneralAdmin;
      if (!requiresOtp) {
        await completeLogin();
      }
      return {'success': true, 'requiresOtp': requiresOtp};
    } catch (e) {
      return {
        'success': false,
        'error': 'Impossible de joindre le serveur d\'authentification.',
      };
    }
  }

  String _otpErrorMessage(http.Response res, String fallback) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        final msg = (decoded['error_description'] ??
                decoded['msg'] ??
                decoded['message'] ??
                decoded['error'] ??
                '')
            .toString()
            .trim();
        if (msg.isEmpty) return fallback;
        final lower = msg.toLowerCase();
        if (lower.contains('disabled') ||
            lower.contains('not enabled') ||
            lower.contains('email logins') ||
            lower.contains('otp') && lower.contains('not')) {
          return 'L\'envoi ou la vérification de codes OTP par e-mail n\'est pas activé sur le projet Supabase. Activez Email OTP dans Authentication, puis réessayez.';
        }
        return msg;
      }
    } catch (_) {}
    return fallback;
  }

  /// Envoie un OTP e-mail Supabase Auth au compte de l'admin général déjà authentifié par mot de passe.
  Future<Map<String, dynamic>> sendGeneralAdminOtp() async {
    final user = _currentUser;
    if (user == null || !user.isGeneralAdmin) {
      return {
        'success': false,
        'error': 'Le code OTP n\'est exigé que pour l\'administrateur général.',
      };
    }
    final email = user.email.trim().toLowerCase();
    if (email.isEmpty) {
      return {
        'success': false,
        'error': 'Aucun e-mail Auth n\'est associé à ce compte administrateur général.',
      };
    }

    try {
      final headers = <String, String>{
        'apikey': AppConfig.supabaseAnonKey,
        'Content-Type': 'application/json',
      };
      if (_isUsableAccessToken(user.token)) {
        headers['Authorization'] = 'Bearer ${user.token}';
      }
      final res = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/auth/v1/otp'),
            headers: headers,
            body: jsonEncode({
              'email': email,
              'create_user': false,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'email': email};
      }
      return {
        'success': false,
        'error': _otpErrorMessage(
          res,
          'L\'envoi du code OTP a échoué. Vérifiez que l\'OTP e-mail est activé sur le projet Supabase.',
        ),
      };
    } catch (_) {
      return {
        'success': false,
        'error': 'Impossible de joindre le serveur d\'authentification pour envoyer le code OTP.',
      };
    }
  }

  /// Vérifie le code OTP Auth, puis persiste la session de l'admin général.
  Future<Map<String, dynamic>> verifyGeneralAdminOtp(String code) async {
    final user = _currentUser;
    if (user == null || !user.isGeneralAdmin) {
      return {
        'success': false,
        'error': 'Le code OTP n\'est exigé que pour l\'administrateur général.',
      };
    }
    final email = user.email.trim().toLowerCase();
    final token = code.trim();
    if (token.length < 6) {
      return {
        'success': false,
        'error': 'Saisissez le code à 6 chiffres reçu par e-mail.',
      };
    }

    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/auth/v1/verify'),
            headers: {
              'apikey': AppConfig.supabaseAnonKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'type': 'email',
              'email': email,
              'token': token,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) {
        return {
          'success': false,
          'error': _otpErrorMessage(res, 'Code OTP incorrect ou expiré.'),
        };
      }

      final data = jsonDecode(res.body);
      final accessToken = (data['access_token'] ??
              (data['session'] is Map ? data['session']['access_token'] : null) ??
              '')
          .toString();
      if (accessToken.isNotEmpty) {
        _currentUser = user.copyWith(token: accessToken);
        setSharedAccessToken(currentAccessToken);
      }
      await completeLogin();
      return {'success': true};
    } catch (_) {
      return {
        'success': false,
        'error': 'Impossible de vérifier le code OTP auprès du serveur d\'authentification.',
      };
    }
  }

  Future<void> completeLogin() async {
    if (_currentUser == null) return;
    setSharedAccessToken(currentAccessToken);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(_currentUser!.toJson()));
  }

  Future<void> logout() async {
    _currentUser = null;
    setSharedAccessToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }
}
