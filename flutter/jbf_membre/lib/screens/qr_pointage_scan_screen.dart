import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import '../config/app_config.dart';
import '../services/auth_service.dart';

class QrPointageScanScreen extends StatefulWidget {
  const QrPointageScanScreen({super.key});

  @override
  State<QrPointageScanScreen> createState() => _QrPointageScanScreenState();
}

class _QrPointageScanScreenState extends State<QrPointageScanScreen> {
  final _controller = MobileScannerController();
  String _type = 'entree';
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _extractToken(String raw) {
    final v = raw.trim();
    const prefix = 'jbf-pointage:';
    if (v.startsWith(prefix)) return v.substring(prefix.length).trim();
    // Refus des QR génériques sans préfixe officiel.
    return null;
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy) return;
    final user = AuthService.instance?.currentUser;
    if (user == null) {
      setState(() => _status = 'Connectez-vous pour valider votre présence.');
      return;
    }
    String? raw;
    for (final b in capture.barcodes) {
      if ((b.rawValue ?? '').trim().isNotEmpty) {
        raw = b.rawValue!.trim();
        break;
      }
    }
    if (raw == null) return;
    final token = _extractToken(raw);
    if (token == null) {
      setState(() => _status = 'QR non reconnu. Présentez le code affiché par l\'administrateur JBF.');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Vérification du code…';
    });
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/rpc/valider_pointage_qr'),
            headers: {
              ...AuthService.restHeaders(),
              'Prefer': 'return=representation',
            },
            body: jsonEncode({'p_token': token, 'p_type': _type}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (res.statusCode == 404) {
        setState(() {
          _busy = false;
          _status = 'Le service de validation QR n\'est pas encore disponible (migration non appliquée).';
        });
        return;
      }
      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) body = Map<String, dynamic>.from(decoded);
      } catch (_) {}
      final ok = body?['ok'] == true;
      final err = (body?['error'] ?? '').toString();
      if (res.statusCode >= 200 && res.statusCode < 300 && ok) {
        Navigator.of(context).pop(true);
        return;
      }
      String message;
      switch (err) {
        case 'expired':
          message = 'Ce QR a expiré. Demandez à l\'administrateur d\'afficher un nouveau code.';
          break;
        case 'already_used':
          message = 'Ce QR a déjà été utilisé. Un code ne peut valider qu\'une seule présence.';
          break;
        case 'not_signed_in':
          message = 'Connectez-vous pour valider votre présence.';
          break;
        case 'invalid':
          message = 'QR invalide.';
          break;
        default:
          message = res.statusCode >= 400
              ? 'La validation a échoué (erreur ${res.statusCode}).'
              : 'La présence n\'a pas pu être enregistrée.';
      }
      setState(() {
        _busy = false;
        _status = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'Impossible de vérifier le QR. Vérifiez la connexion.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner le QR de présence'),
        backgroundColor: Colors.white,
        foregroundColor: AppConfig.blackText,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'entree', label: Text('Entrée'), icon: Icon(Icons.login)),
                      ButtonSegment(value: 'sortie', label: Text('Sortie'), icon: Icon(Icons.logout)),
                    ],
                    selected: {_type},
                    onSelectionChanged: (s) => setState(() => _type = s.first),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error, child) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Caméra indisponible ou accès refusé. Autorisez la caméra pour scanner le QR de l\'administrateur.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ),
                    );
                  },
                ),
                if (_busy)
                  Container(
                    color: Colors.black45,
                    child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                  ),
              ],
            ),
          ),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_status!, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}
