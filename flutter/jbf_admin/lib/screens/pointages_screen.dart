import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import '../config/app_config.dart';
import '../models/admin_models.dart';
import '../services/auth_service.dart';
import '../services/supabase_service.dart';
import '../utils/lubumbashi_time.dart';
import '../widgets/stat_badge.dart';

class PointagesScreen extends StatefulWidget {
  const PointagesScreen({super.key});

  @override
  State<PointagesScreen> createState() => _PointagesScreenState();
}

class _PointagesScreenState extends State<PointagesScreen> {
  final _supabase = SupabaseService();
  bool _isLoading = true;
  List<PointageLog> _pointages = [];
  bool _onlyVpnAlerts = false;
  String? _qrPayload;
  DateTime? _qrExpiresAt;
  String? _qrError;
  bool _qrBusy = false;
  Timer? _qrTicker;

  @override
  void initState() {
    super.initState();
    _loadPointages();
    _issueQrToken();
  }

  @override
  void dispose() {
    _qrTicker?.cancel();
    super.dispose();
  }

  String _newToken() {
    final r = Random.secure();
    const hex = '0123456789abcdef';
    return List.generate(32, (_) => hex[r.nextInt(16)]).join();
  }

  Future<void> _issueQrToken() async {
    setState(() {
      _qrBusy = true;
      _qrError = null;
    });
    final token = _newToken();
    final expires = DateTime.now().toUtc().add(const Duration(minutes: 3));
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/pointage_qr_tokens'),
            headers: {
              ...AuthService.restHeaders(),
              'Prefer': 'return=representation',
            },
            body: jsonEncode({
              'token': token,
              'issued_by': AuthService.instance?.currentUser?.id,
              'expires_at': expires.toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _qrTicker?.cancel();
        setState(() {
          _qrPayload = 'jbf-pointage:$token';
          _qrExpiresAt = expires;
          _qrBusy = false;
          _qrError = null;
        });
        _qrTicker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) return;
          final left = _qrExpiresAt?.difference(DateTime.now().toUtc()) ?? Duration.zero;
          if (left <= Duration.zero) {
            _issueQrToken();
          } else {
            setState(() {});
          }
        });
        return;
      }
      setState(() {
        _qrBusy = false;
        _qrPayload = null;
        _qrError = res.statusCode == 404
            ? 'Les jetons QR ne sont pas encore disponibles (migration non appliquée).'
            : 'Impossible de générer un QR (erreur ${res.statusCode}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _qrBusy = false;
        _qrPayload = null;
        _qrError = 'Impossible de générer un QR. Vérifiez la connexion.';
      });
    }
  }

  Widget _qrPanel() {
    final left = _qrExpiresAt?.difference(DateTime.now().toUtc()) ?? Duration.zero;
    final secs = left.isNegative ? 0 : left.inSeconds;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (_qrPayload != null)
            QrImageView(data: _qrPayload!, size: 148, backgroundColor: Colors.white)
          else
            SizedBox(
              width: 148,
              height: 148,
              child: Center(
                child: _qrBusy
                    ? const CircularProgressIndicator(color: AppConfig.brandPink)
                    : Icon(Icons.qr_code_2, size: 64, color: Colors.grey.shade400),
              ),
            ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('QR de présence (usage unique)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 6),
                Text(
                  _qrError ??
                      ( _qrPayload == null
                          ? 'Aucun code actif.'
                          : 'Présentez ce code au collaborateur. Il expire dans ${secs ~/ 60} min ${secs % 60} s (heure de Lubumbashi, UTC+2). Un scan valide une seule présence.'),
                  style: TextStyle(color: _qrError != null ? AppConfig.dangerRed : Colors.grey.shade700, fontSize: 13),
                ),
                if (_qrExpiresAt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Expiration : ${LubumbashiTime.dateTime(_qrExpiresAt!)}', style: const TextStyle(fontSize: 12)),
                  ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _qrBusy ? null : _issueQrToken,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Générer un nouveau QR'),
                  style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadPointages() async {
    setState(() => _isLoading = true);
    final list = await _supabase.fetchPointages();
    if (!mounted) return;
    setState(() {
      _pointages = list;
      _isLoading = false;
    });
  }

  List<PointageLog> get _filteredPointages {
    if (_onlyVpnAlerts) {
      return _pointages.where((p) => p.isVpn).toList();
    }
    return _pointages;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
    }

    final pointages = _filteredPointages;

    return RefreshIndicator(
      onRefresh: _loadPointages,
      color: AppConfig.brandPink,
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Contrôle des Pointages & Sécurité Anti-VPN (BDD)',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    Text('Données réelles de la table pointages Supabase',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                  ],
                ),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('Seulement Alertes VPN'),
                      selected: _onlyVpnAlerts,
                      selectedColor: const Color(0xFFFEE2E2),
                      checkmarkColor: AppConfig.dangerRed,
                      onSelected: (val) => setState(() => _onlyVpnAlerts = val),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.refresh, color: AppConfig.brandPink),
                      tooltip: 'Actualiser',
                      onPressed: _loadPointages,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            _qrPanel(),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: pointages.isEmpty
                      ? const Center(
                          child: Text('Aucun relevé de pointage dans la base de données.'),
                        )
                      : ListView.separated(
                          itemCount: pointages.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final p = pointages[index];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12.0),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: p.isVpn ? const Color(0xFFFEE2E2) : const Color(0xFFD1FAE5),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      p.isVpn ? Icons.shield_outlined : Icons.verified_user,
                                      color: p.isVpn ? AppConfig.dangerRed : AppConfig.successGreen,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(p.agentNom, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                        Text('Matricule : ${p.matricule} • ${p.siteLieu}',
                                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.typePointage == 'entree' ? 'POINTAGE ENTRÉE' : 'POINTAGE SORTIE',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                            color: p.typePointage == 'entree' ? AppConfig.brandPink : Colors.orange.shade800,
                                          ),
                                        ),
                                        Text(LubumbashiTime.dateTime(p.dateHeure),
                                            style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              p.isVpn ? Icons.vpn_lock : Icons.public,
                                              size: 14,
                                              color: p.isVpn ? AppConfig.dangerRed : Colors.grey.shade700,
                                            ),
                                            const SizedBox(width: 4),
                                            Text('IP : ${p.ipAddress.trim().isEmpty ? 'Non renseigné' : p.ipAddress}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: p.isVpn ? FontWeight.bold : FontWeight.normal,
                                                  color: p.isVpn ? AppConfig.dangerRed : Colors.grey.shade800,
                                                )),
                                          ],
                                        ),
                                        Text(
                                          (p.latitude == 0 && p.longitude == 0)
                                              ? 'GPS : Non renseigné'
                                              : 'GPS : ${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}',
                                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                        ),
                                      ],
                                    ),
                                  ),
                                  StatBadge(
                                    label: p.isVpn ? 'ALERTE VPN' : 'IP CONFORME',
                                    status: p.isVpn ? 'alerte_vpn' : 'valide',
                                  ),
                                  const SizedBox(width: 14),
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.check_circle, color: AppConfig.successGreen),
                                        tooltip: 'Valider dans la BDD',
                                        onPressed: () async {
                                          await _supabase.updatePointageStatut(p.id, 'valide');
                                          _loadPointages();
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Pointage de ${p.agentNom} validé dans Supabase')),
                                          );
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.cancel, color: AppConfig.dangerRed),
                                        tooltip: 'Rejeter / Suspect',
                                        onPressed: () async {
                                          await _supabase.updatePointageStatut(p.id, 'rejete');
                                          _loadPointages();
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Pointage de ${p.agentNom} marqué rejeté dans Supabase')),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
