import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../config/app_config.dart';
import '../models/membre_models.dart';
import '../services/supabase_service.dart';

class ScanPresenceScreen extends StatefulWidget {
  final MembreUser user;

  const ScanPresenceScreen({super.key, required this.user});

  @override
  State<ScanPresenceScreen> createState() => _ScanPresenceScreenState();
}

class _ScanPresenceScreenState extends State<ScanPresenceScreen> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  final _manualCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  Future<void> _consume(String raw) async {
    if (_busy || raw.trim().isEmpty) return;
    setState(() => _busy = true);
    final result = await SupabaseService().pointerAvecQr(
      agentNom: widget.user.fullName,
      matricule: widget.user.matricule,
      siteLieu: widget.user.province,
      rawCode: raw,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor: result.ok ? AppConfig.successGreen : AppConfig.dangerRed,
      ),
    );
    if (result.ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanner la présence')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
                    controller: _controller,
                    onDetect: (capture) {
                      final value = capture.barcodes.isEmpty ? '' : (capture.barcodes.first.rawValue ?? '');
                      _consume(value);
                    },
                    errorBuilder: (context, error, child) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('Caméra indisponible sur cet appareil. Collez le code affiché par l\'administration.\n${error.errorDetails?.message ?? ''}'),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Le code affiché par l\'administration expire après ce scan.'),
                const SizedBox(height: 8),
                TextField(
                  controller: _manualCtrl,
                  decoration: const InputDecoration(labelText: 'Ou coller le code JBFPOINT1'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy ? null : () => _consume(_manualCtrl.text),
                  child: Text(_busy ? 'Vérification...' : 'Valider ce code'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
