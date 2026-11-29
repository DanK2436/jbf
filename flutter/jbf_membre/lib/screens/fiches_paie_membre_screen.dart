import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../services/auth_service.dart';
import '../utils/company_identity.dart';
import '../utils/document_pdf.dart';
import '../utils/lubumbashi_time.dart';

class FichesPaieMembreScreen extends StatefulWidget {
  const FichesPaieMembreScreen({super.key});

  @override
  State<FichesPaieMembreScreen> createState() => _FichesPaieMembreScreenState();
}

class _FichesPaieMembreScreenState extends State<FichesPaieMembreScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _slips = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = AuthService.instance?.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _error = 'Connectez-vous pour consulter vos fiches de paie.';
        _slips = [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final filters = <String>[];
      if (user.id.isNotEmpty) filters.add('membre_id.eq.${Uri.encodeComponent(user.id)}');
      if (user.matricule.isNotEmpty) filters.add('matricule.eq.${Uri.encodeComponent(user.matricule)}');
      final filter = filters.isEmpty ? '' : 'or=(${filters.join(',')})&';
      final res = await http
          .get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/fiches_paie?${filter}select=*&order=periode_annee.desc,periode_mois.desc'),
            headers: AuthService.restHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body);
        if (!mounted) return;
        setState(() {
          _slips = list is List ? list.map((e) => Map<String, dynamic>.from(e)).toList() : [];
          _loading = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _slips = [];
        _error = res.statusCode == 404
            ? 'Les fiches de paie ne sont pas encore disponibles (migration non appliquée).'
            : 'Impossible de charger vos fiches (erreur ${res.statusCode}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _slips = [];
        _error = 'Impossible de charger vos fiches de paie. Vérifiez la connexion.';
      });
    }
  }

  Future<void> _download(Map<String, dynamic> row) async {
    try {
      final company = await CompanyIdentity.load();
      final bytes = await DocumentPdf.buildPayslip(PayslipDocument.fromRow(row, company));
      final mois = (row['periode_mois'] ?? 0).toString().padLeft(2, '0');
      await DocumentPdf.share(bytes, 'fiche-paie-${row['periode_annee']}-$mois.pdf');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Le téléchargement n'a pas pu être effectué.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Mes fiches de paie', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
              IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: AppConfig.brandPink)),
            ],
          ),
          Text('Téléchargement par mois, uniquement pour vos fiches réellement émises.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5)),
          const SizedBox(height: 16),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppConfig.brandPink))
                : _error != null
                    ? Center(child: Text(_error!, textAlign: TextAlign.center))
                    : _slips.isEmpty
                        ? const Center(child: Text('Aucune fiche de paie n\'est disponible pour le moment.'))
                        : ListView.separated(
                            itemCount: _slips.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final s = _slips[i];
                              final annee = int.tryParse('${s['periode_annee']}') ?? 0;
                              final mois = int.tryParse('${s['periode_mois']}') ?? 0;
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(LubumbashiTime.monthYear(annee, mois), style: const TextStyle(fontWeight: FontWeight.bold)),
                                          Text(
                                            'Net : ${s['net_a_payer'] ?? '—'} ${s['devise'] ?? 'USD'}',
                                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () => _download(s),
                                      icon: const Icon(Icons.download, size: 16),
                                      label: const Text('Télécharger'),
                                      style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
