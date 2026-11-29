// Envoi et vérification OTP via le backend JBF (Brevo puis Resend).
// Aucune clé fournisseur dans l'application. Le code n'est jamais exposé.
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';

class OtpService {
  static final OtpService _instance = OtpService._internal();
  factory OtpService() => _instance;
  OtpService._internal();

  static const String _prefOtpKey = 'jbf_admin_configured_otp_email';

  String? _targetEmail;
  String? _challenge;
  String _purpose = 'admin_2fa';

  String? get targetEmail => _targetEmail;
  String? get currentOtpForDev => null;
  String? get lastChallenge => _challenge;

  Future<String?> getConfiguredOtpEmail() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString(_prefOtpKey)?.trim();
      if (email != null && email.isNotEmpty && email.contains('@')) {
        _targetEmail = email.toLowerCase();
        return _targetEmail;
      }
    } catch (_) {}
    _targetEmail = null;
    return null;
  }

  Future<bool> isOtpConfigured() async {
    final email = await getConfiguredOtpEmail();
    return email != null && email.isNotEmpty;
  }

  Future<void> setConfiguredOtpEmail(String? email) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = email?.trim().toLowerCase();
    if (clean == null || clean.isEmpty) {
      await prefs.remove(_prefOtpKey);
      _targetEmail = null;
    } else {
      await prefs.setString(_prefOtpKey, clean);
      _targetEmail = clean;
    }
  }

  Future<void> removeConfiguredOtpEmail() async {
    await setConfiguredOtpEmail(null);
  }

  Future<void> setTargetEmail(String email) => setConfiguredOtpEmail(email);
  Future<String?> getSavedTargetEmail() => getConfiguredOtpEmail();

  Future<Map<String, dynamic>> sendOtpEmail(String email, {String purpose = 'admin_2fa'}) async {
    final clean = email.trim().toLowerCase();
    _targetEmail = clean;
    _purpose = purpose;
    _challenge = null;
    try {
      final res = await http
          .post(
            AppConfig.otpApiUri('/auth/otp/send'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'email': clean, 'purpose': purpose}),
          )
          .timeout(const Duration(seconds: 15));
      final data = _decode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
        _challenge = data['challenge']?.toString();
        return {
          'success': true,
          'email': clean,
          'challenge': _challenge,
          'message': data['message'] ?? 'Code de vérification envoyé à $clean.',
        };
      }
      return {
        'success': false,
        'error': (data['error'] ?? "L'envoi du code OTP a échoué.").toString(),
      };
    } catch (_) {
      return {
        'success': false,
        'error': "Impossible de joindre le serveur d'envoi d'e-mail.",
      };
    }
  }

  Future<Map<String, dynamic>> verifyServerOtp(
    String email,
    String code, {
    String? purpose,
    bool expectSession = false,
  }) async {
    final clean = email.trim().toLowerCase();
    final token = code.trim();
    if (token.length < 6) {
      return {'success': false, 'error': 'Saisissez le code à 6 chiffres reçu par e-mail.'};
    }
    try {
      final res = await http
          .post(
            AppConfig.otpApiUri('/auth/otp/verify'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'email': clean,
              'token': token,
              'purpose': purpose ?? _purpose,
              'challenge': _challenge,
            }),
          )
          .timeout(const Duration(seconds: 15));
      final data = _decode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
        if (expectSession && (data['session'] is! Map || (data['session']['access_token'] ?? '').toString().isEmpty)) {
          return {
            'success': false,
            'error': "Le code est valide mais la session Auth n'a pas pu être établie.",
          };
        }
        return data;
      }
      return {
        'success': false,
        'error': (data['error'] ?? 'Code OTP incorrect ou expiré.').toString(),
      };
    } catch (_) {
      return {
        'success': false,
        'error': 'Impossible de vérifier le code OTP auprès du serveur.',
      };
    }
  }

  /// Plus aucun code n'est conservé dans l'application.
  bool verifyOtp(String inputCode) {
    return false;
  }

  Map<String, dynamic> _decode(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        decoded.remove('code');
        return decoded;
      }
      if (decoded is Map) return Map<String, dynamic>.from(decoded)..remove('code');
    } catch (_) {}
    return <String, dynamic>{};
  }
}
