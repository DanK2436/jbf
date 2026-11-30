import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../config/app_config.dart';
import '../models/admin_models.dart';
import '../services/supabase_service.dart';
import '../services/pointage_qr.dart';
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
  PresenceQr? _qr;
  Timer? _qrTimer;

  @override
  void initState() {
    super.initState();
    _loadPointages();
    _refreshQr();
    _qrTimer = Timer.periodic(const Duration(seconds: 1), (_) => _refreshQr());
  }

  @override
  void dispose() {
    _qrTimer?.cancel();
    super.dispose();
  }

  bool _refreshingQr = false;

  Future<void> _refreshQr() async {
    if (_refreshingQr) return;
    _refreshingQr = true;
    try {
      final qr = await _supabase.currentPresenceQr();
      if (!mounted) return;
      setState(() => _qr = qr);
    } finally {
      _refreshingQr = false;
    }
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
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Présence du jour par QR',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text('Le code change tout seul et expire dès qu\'un membre le scanne.',
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: AppConfig.brandPink),
                  tooltip: 'Actualiser',
                  onPressed: _loadPointages,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Seulement alertes VPN'),
                selected: _onlyVpnAlerts,
                selectedColor: const Color(0xFFFEE2E2),
                checkmarkColor: AppConfig.dangerRed,
                onSelected: (val) => setState(() => _onlyVpnAlerts = val),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final code = _qr == null
                        ? const SizedBox(width: 180, height: 180, child: Center(child: CircularProgressIndicator(color: AppConfig.brandPink)))
                        : _qr!.payload.isEmpty
                            ? const SizedBox(width: 180, height: 180, child: Center(child: Text('Code indisponible')))
                            : QrImageView(data: _qr!.payload, version: QrVersions.auto, size: 180, backgroundColor: Colors.white);
                    final text = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('QR de présence à montrer aux membres', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        Text(_qr == null ? 'Préparation du code...' : 'Expire dans ${_qr!.secondsLeft} s, ou immédiatement après un scan.'),
                        const SizedBox(height: 6),
                        const Text('Le premier scan du jour est l\'entrée. Le second est la sortie. Un ancien code ne peut pas être réutilisé.'),
                      ],
                    );
                    if (constraints.maxWidth < 560) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [code, const SizedBox(height: 12), text]);
                    }
                    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [code, const SizedBox(width: 16), Expanded(child: text)]);
                  },
                ),
              ),
            ),
            const SizedBox(height: 18),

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
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final identity = Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.agentNom, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                      Text('Matricule : ${p.matricule} • ${p.siteLieu}',
                                          style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                                    ],
                                  );
                                  final details = Column(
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
                                      Text('${p.dateHeure.hour.toString().padLeft(2, '0')}:${p.dateHeure.minute.toString().padLeft(2, '0')} (Lubumbashi)',
                                          style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                                      Text('IP : ${p.ipAddress}', style: TextStyle(fontSize: 12, color: p.isVpn ? AppConfig.dangerRed : Colors.grey.shade800)),
                                      Text('GPS : ${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}',
                                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                    ],
                                  );
                                  final actions = Wrap(
                                    spacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      StatBadge(
                                        label: p.isVpn ? 'ALERTE VPN' : 'IP CONFORME',
                                        status: p.isVpn ? 'alerte_vpn' : 'valide',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.check_circle, color: AppConfig.successGreen),
                                        tooltip: 'Valider dans la BDD',
                                        onPressed: () async {
                                          await _supabase.updatePointageStatut(p.id, 'valide');
                                          _loadPointages();
                                          if (!context.mounted) return;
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
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Pointage de ${p.agentNom} marqué rejeté dans Supabase')),
                                          );
                                        },
                                      ),
                                    ],
                                  );
                                  final leading = Container(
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
                                  );
                                  if (constraints.maxWidth < 720) {
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(children: [leading, const SizedBox(width: 12), Expanded(child: identity)]),
                                        const SizedBox(height: 8),
                                        details,
                                        actions,
                                      ],
                                    );
                                  }
                                  return Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      leading,
                                      const SizedBox(width: 14),
                                      Expanded(flex: 3, child: identity),
                                      Expanded(flex: 2, child: details),
                                      actions,
                                    ],
                                  );
                                },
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
