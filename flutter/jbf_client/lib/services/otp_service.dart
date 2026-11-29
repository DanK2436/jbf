// Envoi et vérification OTP via le backend JBF (Brevo puis Resend).
// Aucune clé fournisseur dans l'application. Le code n'est jamais exposé.
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class OtpService {
  static final OtpService _instance = OtpService._internal();
  factory OtpService() => _instance;
  OtpService._internal();

  String? _targetEmail;
  String? _challenge;
  String _purpose = 'login';

  String? get targetEmail => _targetEmail;
  String? get lastChallenge => _challenge;

  Future<Map<String, dynamic>> sendOtpEmail(String email, {String purpose = 'login'}) async {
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
          'message': data['message'] ?? 'Un code de connexion a été envoyé par email.',
        };
      }
      return {
        'success': false,
        'error': (data['error'] ?? "Impossible d'envoyer un code pour le moment.").toString(),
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
    if (token.length != 6) {
      return {'success': false, 'error': 'Veuillez renseigner les 6 chiffres du code OTP.'};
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
            'error': "La session Auth n'a pas pu être établie.",
          };
        }
        return data;
      }
      return {
        'success': false,
        'error': (data['error'] ?? 'Code OTP invalide ou expiré.').toString(),
      };
    } catch (_) {
      return {'success': false, 'error': 'Erreur lors de la connexion OTP.'};
    }
  }

  bool verifyOtp(String inputCode) => false;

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
