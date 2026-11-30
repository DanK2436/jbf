import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../utils/file_picker_helper.dart';

class EntrepriseDocumentsScreen extends StatefulWidget {
  const EntrepriseDocumentsScreen({super.key});

  @override
  State<EntrepriseDocumentsScreen> createState() => _EntrepriseDocumentsScreenState();
}

class _EntrepriseDocumentsScreenState extends State<EntrepriseDocumentsScreen> {
  final _nomCtrl = TextEditingController(text: 'JBF SERVICES SARL');
  final _logoCtrl = TextEditingController();
  final List<Map<String, String>> _documents = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _logoCtrl.dispose();
    super.dispose();
  }

  Map<String, String> get _headers => {
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        'Content-Type': 'application/json; charset=utf-8',
      };

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/config_cles_api?select=cle_nom,cle_valeur&cle_nom=in.(entreprise_nom,entreprise_logo,entreprise_documents_json)'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final rows = jsonDecode(res.body) as List<dynamic>;
        for (final row in rows) {
          final key = (row['cle_nom'] ?? '').toString();
          final value = (row['cle_valeur'] ?? '').toString();
          if (key == 'entreprise_nom' && value.trim().isNotEmpty) _nomCtrl.text = value.trim();
          if (key == 'entreprise_logo') _logoCtrl.text = value.trim();
          if (key == 'entreprise_documents_json' && value.trim().isNotEmpty) {
            final parsed = jsonDecode(value);
            _documents.clear();
            if (parsed is List) {
              for (final item in parsed) {
                final map = Map<String, dynamic>.from(item as Map);
                final nom = (map['nom'] ?? '').toString();
                if (nom.isEmpty) continue;
                _documents.add({'nom': nom, 'url': (map['url'] ?? '').toString()});
              }
            }
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveKey(String key, String value) async {
    final body = utf8.encode(jsonEncode({'cle_nom': key, 'cle_valeur': value}));
    final res = await http.post(
      Uri.parse('${AppConfig.supabaseUrl}/rest/v1/config_cles_api?on_conflict=cle_nom'),
      headers: {..._headers, 'Prefer': 'resolution=merge-duplicates'},
      body: body,
    );
    if (res.statusCode >= 400) {
      await http.patch(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/config_cles_api?cle_nom=eq.${Uri.encodeComponent(key)}'),
        headers: _headers,
        body: jsonEncode({'cle_valeur': value}),
      );
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await _saveKey('entreprise_nom', _nomCtrl.text.trim());
    await _saveKey('entreprise_logo', _logoCtrl.text.trim());
    await _saveKey('entreprise_documents_json', jsonEncode(_documents));
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Identité et documents enregistrés. Ils apparaîtront sur les devis.'), backgroundColor: AppConfig.successGreen),
    );
  }

  Future<void> _pickLogo() async {
    final picked = await FilePickerHelper.pickFile(title: 'Logo de l\'établissement', filter: 'Images (*.png;*.jpg)|*.png;*.jpg');
    if (picked == null) return;
    final uploaded = await FilePickerHelper.uploadToSupabase(file: picked, bucket: 'documents');
    if (uploaded == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le logo n\'a pas pu être enregistré. Utilisez une image de moins de 400 Ko ou un lien.')));
      return;
    }
    setState(() => _logoCtrl.text = uploaded);
  }

  Future<void> _addDocument() async {
    final nomCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajouter un document'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Nom du document')),
            TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Lien du document')),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final picked = await FilePickerHelper.pickFile(title: 'Document de l\'entreprise');
                  if (picked == null) return;
                  final uploaded = await FilePickerHelper.uploadToSupabase(file: picked, bucket: 'documents');
                  if (uploaded != null) {
                    urlCtrl.text = uploaded;
                    if (nomCtrl.text.isEmpty) nomCtrl.text = picked.name;
                  }
                },
                icon: const Icon(Icons.upload_file),
                label: const Text('Choisir un fichier'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Ajouter')),
        ],
      ),
    );
    if (ok == true && nomCtrl.text.trim().isNotEmpty && urlCtrl.text.trim().isNotEmpty) {
      setState(() => _documents.add({'nom': nomCtrl.text.trim(), 'url': urlCtrl.text.trim()}));
    }
    nomCtrl.dispose();
    urlCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
    return Padding(
      padding: const EdgeInsets.all(20),
      child: ListView(
        children: [
          const Text('Identité de l\'établissement', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('Ce nom, ce logo et ces documents s\'affichent en tête des devis membres.', style: TextStyle(color: Colors.grey.shade700)),
          const SizedBox(height: 16),
          TextField(controller: _nomCtrl, decoration: const InputDecoration(labelText: 'Nom de l\'établissement')),
          const SizedBox(height: 12),
          TextField(controller: _logoCtrl, decoration: const InputDecoration(labelText: 'Logo (lien ou fichier)')),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _pickLogo, icon: const Icon(Icons.image), label: const Text('Choisir le logo'))),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(child: Text('Documents de l\'entreprise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              ElevatedButton.icon(onPressed: _addDocument, icon: const Icon(Icons.add), label: const Text('Ajouter')),
            ],
          ),
          const SizedBox(height: 8),
          if (_documents.isEmpty) const Text('Aucun document pour le moment.'),
          ..._documents.asMap().entries.map((entry) => ListTile(
                title: Text(entry.value['nom'] ?? ''),
                subtitle: Text(entry.value['url'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppConfig.dangerRed),
                  onPressed: () => setState(() => _documents.removeAt(entry.key)),
                ),
              )),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
            child: Text(_saving ? 'Enregistrement...' : 'Enregistrer pour les devis'),
          ),
        ],
      ),
    );
  }
}
