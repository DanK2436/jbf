import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../services/auth_service.dart';
import '../utils/company_identity.dart';
import '../utils/document_pdf.dart';
import '../utils/lubumbashi_time.dart';

class FichesPaieScreen extends StatefulWidget {
  const FichesPaieScreen({super.key});

  @override
  State<FichesPaieScreen> createState() => _FichesPaieScreenState();
}

class _FichesPaieScreenState extends State<FichesPaieScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _slips = [];
  late int _annee;
  late int _mois;
  bool _issuing = false;

  @override
  void initState() {
    super.initState();
    final now = LubumbashiTime.of(DateTime.now());
    _annee = now.year;
    _mois = now.month;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await http
          .get(
            Uri.parse(
              '${AppConfig.supabaseUrl}/rest/v1/fiches_paie?select=*&periode_annee=eq.$_annee&periode_mois=eq.$_mois&order=agent_nom.asc',
            ),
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
        _slips = [];
        _loading = false;
        _error = res.statusCode == 404
            ? 'La table des fiches de paie n\'est pas encore disponible (migration non appliquée).'
            : 'Impossible de charger les fiches de paie (erreur ${res.statusCode}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _slips = [];
        _loading = false;
        _error = 'Impossible de charger les fiches de paie. Vérifiez la connexion.';
      });
    }
  }

  Future<void> _issueMonth() async {
    setState(() => _issuing = true);
    try {
      final rhRes = await http
          .get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/rh_collaborateurs?select=*'),
            headers: AuthService.restHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      if (rhRes.statusCode != 200) {
        throw 'source_${rhRes.statusCode}';
      }
      final rhList = jsonDecode(rhRes.body);
      if (rhList is! List || rhList.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aucun salaire de collaborateur n\'est enregistré dans rh_collaborateurs.')),
        );
        return;
      }

      final profilesRes = await http
          .get(
            Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?select=id,full_name,nom_complet,nom,matricule,poste,role'),
            headers: AuthService.restHeaders(),
          )
          .timeout(const Duration(seconds: 10));
      final profiles = <String, Map<String, dynamic>>{};
      if (profilesRes.statusCode == 200) {
        final plist = jsonDecode(profilesRes.body);
        if (plist is List) {
          for (final p in plist) {
            final m = Map<String, dynamic>.from(p);
            final id = (m['id'] ?? '').toString();
            if (id.isNotEmpty) profiles[id] = m;
          }
        }
      }

      int created = 0;
      int skipped = 0;
      int failed = 0;
      final issuer = AuthService.instance?.currentUser?.id;
      for (final raw in rhList) {
        final rh = Map<String, dynamic>.from(raw);
        final pid = (rh['profile_id'] ?? '').toString();
        final prof = profiles[pid];
        final nom = (prof?['full_name'] ??
                prof?['nom_complet'] ??
                prof?['nom'] ??
                rh['matricule'] ??
                '')
            .toString()
            .trim();
        final matricule = (rh['matricule'] ?? prof?['matricule'] ?? '').toString();
        final poste = (rh['niveau_qualification'] ?? prof?['poste'] ?? rh['type_contrat'] ?? '').toString();
        final brut = num.tryParse((rh['salaire_base'] ?? '').toString()) ?? 0;
        final devise = (rh['devise_salaire'] ?? 'USD').toString();
        final payload = {
          'membre_id': pid.isNotEmpty ? pid : null,
          'matricule': matricule,
          'agent_nom': nom.isNotEmpty ? nom : 'Collaborateur',
          'poste': poste,
          'periode_annee': _annee,
          'periode_mois': _mois,
          'salaire_brut': brut,
          'net_a_payer': brut,
          'devise': devise,
          if (issuer != null) 'emitted_by': issuer,
        };
        try {
          final ins = await http
              .post(
                Uri.parse('${AppConfig.supabaseUrl}/rest/v1/fiches_paie'),
                headers: {
                  ...AuthService.restHeaders(),
                  'Prefer': 'return=minimal,resolution=ignore-duplicates',
                },
                body: jsonEncode(payload),
              )
              .timeout(const Duration(seconds: 8));
          if (ins.statusCode == 201 || ins.statusCode == 200) {
            created++;
          } else if (ins.statusCode == 409) {
            skipped++;
          } else if (ins.statusCode >= 200 && ins.statusCode < 300) {
            created++;
          } else {
            failed++;
          }
        } catch (_) {
          failed++;
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Émission de ${LubumbashiTime.monthYear(_annee, _mois)} : $created fiche(s) créée(s)'
            '${skipped > 0 ? ', $skipped déjà existante(s)' : ''}'
            '${failed > 0 ? ', $failed échec(s)' : ''}.',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().contains('source_')
          ? 'Impossible de lire les salaires enregistrés. La table rh_collaborateurs est peut-être absente.'
          : 'L\'émission des fiches a échoué.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _issuing = false);
    }
  }

  Future<void> _download(Map<String, dynamic> row) async {
    try {
      final company = await CompanyIdentity.load();
      final bytes = await DocumentPdf.buildPayslip(PayslipDocument.fromRow(row, company));
      final mois = (row['periode_mois'] ?? _mois).toString().padLeft(2, '0');
      final nom = (row['agent_nom'] ?? 'membre').toString().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      await DocumentPdf.share(bytes, 'fiche-paie-${row['periode_annee']}-$mois-$nom.pdf');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Le téléchargement de la fiche n'a pas pu être effectué.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = LubumbashiTime.of(DateTime.now());
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Fiches de paie mensuelles', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _mois,
                items: List.generate(
                  12,
                  (i) => DropdownMenuItem(value: i + 1, child: Text(LubumbashiTime.moisFr[i])),
                ),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _mois = v);
                  _load();
                },
              ),
              SizedBox(
                width: 90,
                child: TextFormField(
                  initialValue: '$_annee',
                  decoration: const InputDecoration(labelText: 'Année', isDense: true),
                  keyboardType: TextInputType.number,
                  onFieldSubmitted: (v) {
                    final y = int.tryParse(v);
                    if (y == null || y < 2000 || y > now.year + 1) return;
                    setState(() => _annee = y);
                    _load();
                  },
                ),
              ),
              ElevatedButton.icon(
                onPressed: _issuing ? null : _issueMonth,
                style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
                icon: _issuing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.post_add, size: 18),
                label: Text('Émettre ${LubumbashiTime.monthYear(_annee, _mois)}'),
              ),
              IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: AppConfig.brandPink)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Les fiches sont créées uniquement à partir des salaires déjà enregistrés (rh_collaborateurs). Aucune retenue INSS/IPRF n\'est inventée.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppConfig.brandPink))
                : _error != null
                    ? Center(child: Text(_error!, textAlign: TextAlign.center))
                    : _slips.isEmpty
                        ? Center(
                            child: Text(
                              'Aucune fiche pour ${LubumbashiTime.monthYear(_annee, _mois)}. Émettez le mois à partir des salaires enregistrés, ou choisissez un autre mois.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.separated(
                            itemCount: _slips.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final s = _slips[i];
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(s['agent_nom']?.toString() ?? 'Collaborateur', style: const TextStyle(fontWeight: FontWeight.bold)),
                                          Text(
                                            'Matricule : ${s['matricule'] ?? 'Non renseigné'}  •  Net : ${s['net_a_payer'] ?? '—'} ${s['devise'] ?? 'USD'}',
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
