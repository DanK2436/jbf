// Envoi OTP via le backend JBF uniquement. L'écran OTP membre n'est pas une porte de connexion.
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';

class OtpService {
  static final OtpService _instance = OtpService._internal();
  factory OtpService() => _instance;
  OtpService._internal();

  String? _targetEmail;
  String? _challenge;
  String _purpose = 'login';

  String? get targetEmail => _targetEmail;
  String? get currentOtpForDev => null;
  String? get lastChallenge => _challenge;

  Future<void> setTargetEmail(String email) async {
    _targetEmail = email.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jbf_membre_otp_target_email', _targetEmail!);
  }

  Future<String?> getSavedTargetEmail() async {
    final prefs = await SharedPreferences.getInstance();
    _targetEmail = prefs.getString('jbf_membre_otp_target_email');
    return _targetEmail;
  }

  Future<Map<String, dynamic>> sendOtpEmail(String email, {String? agentNom, String purpose = 'login'}) async {
    await setTargetEmail(email);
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
            body: jsonEncode({'email': email.trim().toLowerCase(), 'purpose': purpose}),
          )
          .timeout(const Duration(seconds: 15));
      final data = _decode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
        _challenge = data['challenge']?.toString();
        return {
          'success': true,
          'email': email.trim().toLowerCase(),
          'challenge': _challenge,
          'message': data['message'] ?? 'Code envoyé.',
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

  Future<Map<String, dynamic>> verifyServerOtp(String email, String code, {String? purpose}) async {
    try {
      final res = await http
          .post(
            AppConfig.otpApiUri('/auth/otp/verify'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'token': code.trim(),
              'purpose': purpose ?? _purpose,
              'challenge': _challenge,
            }),
          )
          .timeout(const Duration(seconds: 15));
      final data = _decode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && data['success'] == true) {
        return data;
      }
      return {
        'success': false,
        'error': (data['error'] ?? 'Code OTP incorrect ou expiré.').toString(),
      };
    } catch (_) {
      return {'success': false, 'error': 'Impossible de vérifier le code OTP auprès du serveur.'};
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
