import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/membre_models.dart';
import 'devis_document.dart';
import 'devis_styles.dart';

class DevisEnvoyeArchive {
  static String _key(String owner) {
    final clean = owner.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9@._-]'), '_');
    return 'jbf_devis_envoyes_${clean.isEmpty ? 'compte' : clean}';
  }

  static Future<void> remember(String owner, Map<String, dynamic> devis) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await load(owner);
    current.removeWhere((item) => item['numero'] == devis['numero']);
    current.insert(0, devis);
    await prefs.setString(_key(owner), jsonEncode(current));
  }

  static Future<List<Map<String, dynamic>>> load(String owner) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(owner));
    if (raw == null || raw.isEmpty) return [];
    final parsed = jsonDecode(raw);
    if (parsed is! List) return [];
    return parsed.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }
}

class DevisEnvoyesScreen extends StatefulWidget {
  final MembreUser user;

  const DevisEnvoyesScreen({super.key, required this.user});

  @override
  State<DevisEnvoyesScreen> createState() => _DevisEnvoyesScreenState();
}

class _DevisEnvoyesScreenState extends State<DevisEnvoyesScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _devis = [];

  String get _owner => widget.user.id.trim().isNotEmpty ? widget.user.id.trim() : widget.user.email.trim();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final local = await DevisEnvoyeArchive.load(_owner);
    final remote = await _loadRemote();
    final merged = <String, Map<String, dynamic>>{};
    for (final item in [...remote, ...local]) {
      final numero = (item['numero'] ?? item['numero_devis'] ?? '').toString();
      if (numero.isEmpty) continue;
      merged[numero] = _normalize(item);
    }
    final list = merged.values.toList()
      ..sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
    if (!mounted) return;
    setState(() {
      _devis = list;
      _loading = false;
    });
  }

  Future<List<Map<String, dynamic>>> _loadRemote() async {
    try {
      final name = Uri.encodeComponent(widget.user.fullName);
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/devis_membres?nom_collaborateur=eq.$name&order=created_at.desc'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      );
      if (res.statusCode != 200) return [];
      final rows = jsonDecode(res.body);
      if (rows is! List) return [];
      return rows.map((row) => Map<String, dynamic>.from(row as Map)).where((row) {
        final author = (row['nom_collaborateur'] ?? '').toString();
        return author == widget.user.fullName;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Map<String, dynamic> _normalize(Map<String, dynamic> raw) {
    if (raw.containsKey('client') && raw.containsKey('lignes')) return raw;
    final packed = raw['lignes_elements'];
    Map<String, dynamic> meta = {};
    List<dynamic> lignes = [];
    if (packed is Map) {
      meta = Map<String, dynamic>.from(packed['meta'] as Map? ?? {});
      lignes = packed['lignes'] as List? ?? [];
    } else if (packed is List) {
      lignes = packed;
    } else if (packed is String && packed.isNotEmpty) {
      final decoded = jsonDecode(packed);
      if (decoded is Map) {
        meta = Map<String, dynamic>.from(decoded['meta'] as Map? ?? {});
        lignes = decoded['lignes'] as List? ?? [];
      } else if (decoded is List) {
        lignes = decoded;
      }
    }
    return {
      'numero': raw['numero'] ?? raw['numero_devis'] ?? '',
      'client': raw['client'] ?? raw['nom_client'] ?? '',
      'projet': raw['projet'] ?? raw['projet_prestation'] ?? '',
      'site': raw['site'] ?? raw['site_intervention'] ?? '',
      'auteur': raw['auteur'] ?? raw['nom_collaborateur'] ?? widget.user.fullName,
      'matricule': raw['matricule'] ?? meta['matricule'] ?? widget.user.matricule,
      'poste': raw['poste'] ?? meta['poste'] ?? '',
      'explications': raw['explications'] ?? meta['explications'] ?? '',
      'etablissement': raw['etablissement'] ?? meta['etablissement'] ?? 'JBF SERVICES SARL',
      'logo': raw['logo'] ?? meta['logo'] ?? '',
      'documents': raw['documents'] ?? meta['documents'] ?? [],
      'lignes': lignes,
      'main_oeuvre': raw['main_oeuvre'] ?? meta['main_oeuvre'] ?? 0,
      'total': raw['total'] ?? raw['total_ht'] ?? 0,
      'sceau': raw['sceau'] ?? raw['sceau_numerique_hash'] ?? '',
      'style': raw['style'] ?? meta['style'] ?? 'classique',
      'statut': raw['statut'] ?? 'transmis_admin',
      'created_at': raw['created_at'] ?? '',
    };
  }

  DevisDocData _toDoc(Map<String, dynamic> item) {
    final docs = (item['documents'] as List? ?? []).map((doc) {
      final map = doc is Map ? Map<String, dynamic>.from(doc) : <String, dynamic>{};
      return {'nom': (map['nom'] ?? '').toString(), 'url': (map['url'] ?? '').toString()};
    }).toList();
    final lignes = (item['lignes'] as List? ?? []).map((line) => Map<String, dynamic>.from(line as Map)).toList();
    return DevisDocData(
      numero: (item['numero'] ?? '').toString(),
      etablissement: (item['etablissement'] ?? '').toString(),
      logo: (item['logo'] ?? '').toString(),
      documents: docs,
      client: (item['client'] ?? '').toString(),
      projet: (item['projet'] ?? '').toString(),
      site: (item['site'] ?? '').toString(),
      auteur: (item['auteur'] ?? '').toString(),
      matricule: (item['matricule'] ?? '').toString(),
      poste: (item['poste'] ?? '').toString(),
      explications: (item['explications'] ?? '').toString(),
      lignes: lignes,
      mainOeuvre: (item['main_oeuvre'] as num?)?.toDouble() ?? 0,
      total: (item['total'] as num?)?.toDouble() ?? 0,
      sceau: (item['sceau'] ?? '').toString(),
      styleId: (item['style'] ?? 'classique').toString(),
    );
  }

  void _open(Map<String, dynamic> item) {
    final style = devisStyleById(item['style']?.toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${item['numero']} · ${style.nom}'),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(child: DevisDocumentView(data: _toDoc(item))),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
    if (_devis.isEmpty) {
      return const Center(child: Text('Aucun devis transmis pour ce compte.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: _devis.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = _devis[index];
          final style = devisStyleById(item['style']?.toString());
          final total = (item['total'] as num?)?.toDouble() ?? 0;
          return Material(
            color: Colors.white,
            child: ListTile(
              onTap: () => _open(item),
              title: Text((item['numero'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${item['client']} · ${item['projet']}\n${style.nom} · ${(item['statut'] ?? '').toString().replaceAll('_', ' ')}'),
              isThreeLine: true,
              trailing: Text('${total.toStringAsFixed(2)} USD', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          );
        },
      ),
    );
  }
}
