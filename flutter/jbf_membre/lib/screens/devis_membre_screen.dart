import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/membre_models.dart';
import '../services/materiaux_local_service.dart';
import '../services/supabase_service.dart';
import 'devis_document.dart';
import 'devis_envoyes_screen.dart';
import 'devis_styles.dart';

class DevisLigne {
  String? materiauId;
  String designation;
  String unite;
  double quantite;
  double prixUnitaire;

  DevisLigne({
    this.materiauId,
    required this.designation,
    required this.unite,
    required this.quantite,
    required this.prixUnitaire,
  });

  double get total => quantite * prixUnitaire;

  Map<String, dynamic> toJson() => {
        'designation': designation,
        'unite': unite,
        'quantite': quantite,
        'prix_unitaire': prixUnitaire,
        'total': total,
      };
}

class DevisMembreScreen extends StatefulWidget {
  final MembreUser user;

  const DevisMembreScreen({super.key, required this.user});

  @override
  State<DevisMembreScreen> createState() => _DevisMembreScreenState();
}

class _DevisMembreScreenState extends State<DevisMembreScreen> {
  final List<MateriauItem> _catalogueLocal = [];
  bool _isLoading = true;
  late final MateriauxLocalService _materiauxService;

  final _clientCtrl = TextEditingController();
  final _projetCtrl = TextEditingController();
  final _siteCtrl = TextEditingController(text: 'Kolwezi / Lualaba');
  final _mainDOeuvreCtrl = TextEditingController(text: '150.00');
  final _explicationsCtrl = TextEditingController(
    text: 'Prestation chiffrée selon cahier des charges et spécifications techniques JBF Services SARL. Main d\'œuvre qualifiée et équipements certifiés HSE inclus.',
  );

  List<MembreMission> _assignedMissions = [];
  MembreMission? _selectedMission;

  final List<DevisLigne> _lignes = [];
  String _etablissement = 'JBF SERVICES SARL';
  String _logo = '';
  List<Map<String, String>> _documentsEntreprise = [];
  String _styleId = 'classique';

  @override
  void initState() {
    super.initState();
    final owner = widget.user.id.trim().isNotEmpty ? widget.user.id.trim() : widget.user.email.trim();
    _materiauxService = MateriauxLocalService(owner);
    _loadCatalogue();
    _loadAssignedMissions();
    _loadEntreprise();
  }

  Future<void> _loadAssignedMissions() async {
    try {
      final mList = await SupabaseService().fetchMissions(
        agentNom: widget.user.fullName,
        agentId: widget.user.id,
        agentMatricule: widget.user.matricule,
      );
      if (mounted) setState(() => _assignedMissions = mList);
    } catch (_) {}
  }

  Future<void> _loadCatalogue() async {
    final list = await _materiauxService.getMateriaux();
    if (!mounted) return;
    setState(() {
      _catalogueLocal
        ..clear()
        ..addAll(list);
      _isLoading = false;
    });
  }

  Future<void> _loadEntreprise() async {
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/config_cles_api?select=cle_nom,cle_valeur&cle_nom=in.(entreprise_nom,entreprise_logo,entreprise_documents_json)'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      );
      if (res.statusCode != 200 || !mounted) return;
      final rows = jsonDecode(res.body) as List<dynamic>;
      var nom = _etablissement;
      var logo = '';
      var docs = <Map<String, String>>[];
      for (final row in rows) {
        final key = (row['cle_nom'] ?? '').toString();
        final value = (row['cle_valeur'] ?? '').toString();
        if (key == 'entreprise_nom' && value.trim().isNotEmpty) nom = value.trim();
        if (key == 'entreprise_logo') logo = value.trim();
        if (key == 'entreprise_documents_json' && value.trim().isNotEmpty) {
          final parsed = jsonDecode(value);
          if (parsed is List) {
            docs = parsed.map((item) {
              final map = Map<String, dynamic>.from(item as Map);
              return {'nom': (map['nom'] ?? '').toString(), 'url': (map['url'] ?? '').toString()};
            }).where((item) => item['nom']!.isNotEmpty).toList();
          }
        }
      }
      setState(() {
        _etablissement = nom;
        _logo = logo;
        _documentsEntreprise = docs;
      });
    } catch (_) {}
  }

  Widget _logoWidget({double height = 52}) {
    if (_logo.startsWith('data:')) {
      try {
        final raw = _logo.split(',').last;
        return Image.memory(base64Decode(raw), height: height, fit: BoxFit.contain);
      } catch (_) {}
    }
    if (_logo.startsWith('http')) {
      return Image.network(_logo, height: height, fit: BoxFit.contain, errorBuilder: (_, __, ___) => _logoFallback(height));
    }
    return _logoFallback(height);
  }

  Widget _logoFallback(double height) {
    final letters = _etablissement.trim().isEmpty ? 'JBF' : _etablissement.trim().substring(0, _etablissement.trim().length >= 3 ? 3 : 1).toUpperCase();
    return Container(
      height: height,
      width: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: AppConfig.brandPink, borderRadius: BorderRadius.circular(8)),
      child: Text(letters, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
    );
  }

  Widget _enteteDevis() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _logoWidget(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_etablissement, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppConfig.brandPink)),
                  Text('Devis officiel', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                ],
              ),
            ),
          ],
        ),
        if (_documentsEntreprise.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('Documents de l\'entreprise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ..._documentsEntreprise.map((doc) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• ${doc['nom']}', style: const TextStyle(fontSize: 12)),
              )),
        ],
      ],
    );
  }

  Map<String, dynamic> _devisPayload(String devisRef) => {
        'format': 'jbf-devis',
        'application': 'JBF',
        'numero': devisRef,
        'etablissement': _etablissement,
        'logo': _logo,
        'documents': _documentsEntreprise,
        'client': _clientCtrl.text.trim(),
        'projet': _projetCtrl.text.trim(),
        'site': _siteCtrl.text.trim(),
        'lignes': _lignes.map((l) => l.toJson()).toList(),
        'main_oeuvre': _mainDOeuvre,
        'total': _totalGeneral,
        'auteur': widget.user.fullName,
        'compte': widget.user.id,
        'style': _styleId,
        'explications': _explicationsCtrl.text.trim(),
        'matricule': widget.user.matricule,
        'poste': widget.user.poste,
        'sceau': '',
      };

  String _packJbf(Map<String, dynamic> payload) => 'JBFDOC1\n${base64Encode(utf8.encode(jsonEncode(payload)))}\n';

  Map<String, dynamic>? _unpackJbf(String raw) {
    final text = raw.trim();
    if (!text.startsWith('JBFDOC1')) return null;
    try {
      final encoded = text.split('\n').skip(1).join().trim();
      final decoded = jsonDecode(utf8.decode(base64Decode(encoded)));
      if (decoded is Map && decoded['format'] == 'jbf-devis') return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  Future<void> _downloadJbf() async {
    if (_clientCtrl.text.isEmpty || _lignes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez le client et au moins une ligne avant de télécharger le .jbf.')));
      return;
    }
    final ref = 'DEV-MBR-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final dir = _downloadsDir();
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$ref.jbf');
    await file.writeAsString(_packJbf(_devisPayload(ref)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Devis enregistré : ${file.path}. Il s\'ouvre dans les applications JBF.')));
  }

  Directory _downloadsDir() {
    if (Platform.isAndroid) return Directory('/storage/emulated/0/Download');
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? Directory.current.path;
    return Directory('$home${Platform.pathSeparator}Downloads');
  }

  Future<void> _openJbf() async {
    String? path;
    if (Platform.isAndroid) {
      final dir = _downloadsDir();
      if (!await dir.exists()) return;
      final files = dir.listSync().whereType<File>().where((file) => file.path.toLowerCase().endsWith('.jbf')).toList();
      if (!mounted || files.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun devis .jbf dans le dossier Téléchargements.')));
        }
        return;
      }
      path = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Ouvrir un devis JBF'),
          children: files.map((file) {
            final name = file.uri.pathSegments.last;
            return SimpleDialogOption(onPressed: () => Navigator.of(ctx).pop(file.path), child: Text(name));
          }).toList(),
        ),
      );
    } else if (Platform.isWindows) {
      final script = r'''
Add-Type -AssemblyName System.Windows.Forms
$dialog = New-Object System.Windows.Forms.OpenFileDialog
$dialog.Filter = "Devis JBF (*.jbf)|*.jbf"
$dialog.Title = "Ouvrir un devis JBF"
if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { [Console]::Out.Write($dialog.FileName) }
''';
      final result = await Process.run('powershell', ['-NoProfile', '-STA', '-Command', script]);
      path = result.stdout.toString().trim();
    }
    if (path == null || path.isEmpty) return;
    final raw = await File(path).readAsString();
    final data = _unpackJbf(raw);
    if (!mounted) return;
    if (data == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ce fichier ne peut pas être ouvert ici. Seuls les documents .jbf créés par JBF sont acceptés.')));
      return;
    }
    final lignes = (data['lignes'] as List<dynamic>? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(data['etablissement']?.toString() ?? 'Devis JBF'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('N° ${data['numero'] ?? ''}'),
                Text('Client : ${data['client'] ?? ''}'),
                Text('Projet : ${data['projet'] ?? ''}'),
                const SizedBox(height: 8),
                ...lignes.map((l) => Text('${l['designation']} — ${l['quantite']} ${l['unite']} × ${l['prix_unitaire']} = ${l['total']}')),
                const SizedBox(height: 8),
                Text('Total : ${data['total'] ?? ''} USD', style: const TextStyle(fontWeight: FontWeight.bold)),
                if (data['documents'] is List && (data['documents'] as List).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Documents de l\'entreprise', style: TextStyle(fontWeight: FontWeight.bold)),
                  ...(data['documents'] as List).map((doc) {
                    final map = doc is Map ? doc : {};
                    return Text('• ${map['nom'] ?? ''}');
                  }),
                ],
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer'))],
      ),
    );
  }

  double get _totalMateriaux => _lignes.fold(0.0, (sum, l) => sum + l.total);
  double get _mainDOeuvre => double.tryParse(_mainDOeuvreCtrl.text) ?? 0.0;
  double get _totalGeneral => _totalMateriaux + _mainDOeuvre;

  void _showAddMateriauDialog() {
    final desCtrl = TextEditingController();
    final uniteCtrl = TextEditingController(text: 'pièce');
    final prixCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'Matériel Général');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.inventory_2_outlined, color: AppConfig.brandPink),
            SizedBox(width: 8),
            Text('Ajouter à ma BDD Locale'),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: desCtrl,
                decoration: const InputDecoration(labelText: 'Désignation de l\'article *', hintText: 'ex: Disque tronçonnage 230mm'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: uniteCtrl,
                      decoration: const InputDecoration(labelText: 'Unité (sac, m, kg, pièce...)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: prixCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Prix Unitaire (USD) *', hintText: 'ex: 12.50'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: catCtrl,
                decoration: const InputDecoration(labelText: 'Catégorie'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
            onPressed: () async {
              if (desCtrl.text.isEmpty || prixCtrl.text.isEmpty) return;
              final newItem = MateriauItem(
                id: 'mat-${DateTime.now().millisecondsSinceEpoch}',
                designation: desCtrl.text.trim(),
                unite: uniteCtrl.text.trim(),
                prixUnitaire: double.tryParse(prixCtrl.text) ?? 0.0,
                categorie: catCtrl.text.trim(),
              );
              await _materiauxService.addMateriau(newItem);
              Navigator.of(ctx).pop();
              _loadCatalogue();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Matériel mémorisé dans votre BDD locale avec succès !'), backgroundColor: AppConfig.successGreen),
              );
            },
            child: const Text('Mémoriser dans ma BDD'),
          ),
        ],
      ),
    );
  }

  void _showEditMateriauDialog(MateriauItem item) {
    final desCtrl = TextEditingController(text: item.designation);
    final uniteCtrl = TextEditingController(text: item.unite);
    final prixCtrl = TextEditingController(text: item.prixUnitaire.toStringAsFixed(2));
    final catCtrl = TextEditingController(text: item.categorie);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.edit, color: AppConfig.brandPink),
            SizedBox(width: 8),
            Text('Modifier dans ma BDD Locale'),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: desCtrl,
                decoration: const InputDecoration(labelText: 'Désignation de l\'article *'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: uniteCtrl,
                      decoration: const InputDecoration(labelText: 'Unité (sac, m, pièce...)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: prixCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Prix Unitaire (USD) *'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: catCtrl,
                decoration: const InputDecoration(labelText: 'Catégorie'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
            onPressed: () async {
              if (desCtrl.text.isEmpty || prixCtrl.text.isEmpty) return;
              final updated = MateriauItem(
                id: item.id,
                designation: desCtrl.text.trim(),
                unite: uniteCtrl.text.trim(),
                prixUnitaire: double.tryParse(prixCtrl.text) ?? 0.0,
                categorie: catCtrl.text.trim(),
              );
              await _materiauxService.updateMateriau(updated);
              Navigator.of(ctx).pop();
              _loadCatalogue();
              _showLocalDatabaseViewer();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Matériel mis à jour avec succès !'), backgroundColor: AppConfig.successGreen),
              );
            },
            child: const Text('Enregistrer modifications'),
          ),
        ],
      ),
    );
  }

  void _showLocalDatabaseViewer() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.storage, color: AppConfig.brandPink),
                SizedBox(width: 8),
                Text('Ma Base de Données Locale de Prix'),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.add_circle, color: AppConfig.brandPink),
              tooltip: 'Ajouter un matériel',
              onPressed: () {
                Navigator.of(ctx).pop();
                _showAddMateriauDialog();
              },
            ),
          ],
        ),
        content: SizedBox(
          width: 620,
          height: 420,
          child: _catalogueLocal.isEmpty
              ? const Center(child: Text('Aucun matériel enregistré.'))
              : ListView.separated(
                  itemCount: _catalogueLocal.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final item = _catalogueLocal[i];
                    return ListTile(
                      title: Text(item.designation, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                      subtitle: Text('Catégorie : ${item.categorie} • Unité : ${item.unite}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${item.prixUnitaire.toStringAsFixed(2)} USD',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppConfig.successGreen),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, color: Colors.blue, size: 20),
                            tooltip: 'Modifier ce matériel',
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _showEditMateriauDialog(item);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppConfig.dangerRed, size: 20),
                            tooltip: 'Supprimer ce matériel',
                            onPressed: () async {
                              await _materiauxService.deleteMateriau(item.id);
                              _loadCatalogue();
                              Navigator.of(ctx).pop();
                              _showLocalDatabaseViewer();
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')),
        ],
      ),
    );
  }

  Future<void> _showHistoriqueDevisDialog() async {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.history, color: AppConfig.brandPink),
                SizedBox(width: 8),
                Text('Historique de mes Devis Transmis (BDD Supabase)'),
              ],
            ),
            content: SizedBox(
              width: 650,
              height: 420,
              child: FutureBuilder<http.Response>(
                future: http.get(
                  Uri.parse('${AppConfig.supabaseUrl}/rest/v1/devis_membres?nom_collaborateur=eq.${Uri.encodeComponent(widget.user.fullName)}&order=created_at.desc'),
                  headers: {
                    'apikey': AppConfig.supabaseAnonKey,
                    'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
                  },
                ),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
                  }
                  if (!snapshot.hasData || snapshot.data!.statusCode != 200) {
                    return const Center(child: Text('Aucun devis enregistré pour ce profil.'));
                  }
                  final List list = jsonDecode(snapshot.data!.body);
                  if (list.isEmpty) {
                    return const Center(child: Text('Vous n\'avez pas encore transmis de devis.'));
                  }
                  return ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final d = list[i];
                      final id = d['id']?.toString() ?? '';
                      final client = d['nom_client'] ?? 'Client';
                      final projet = d['projet_prestation'] ?? 'Prestation';
                      final montant = (d['total_ht'] as num?)?.toDouble() ?? 0.0;
                      final statut = d['statut'] ?? 'transmis_admin';

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppConfig.brandPinkTint,
                          child: const Icon(Icons.description, color: AppConfig.brandPink),
                        ),
                        title: Text('$client — $projet', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        subtitle: Text('Réf: ${d['numero_devis'] ?? ''} • Statut: $statut\nSite: ${d['site_intervention'] ?? ''}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${montant.toStringAsFixed(2)} \$',
                              style: const TextStyle(fontWeight: FontWeight.w900, color: AppConfig.successGreen, fontSize: 14),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: AppConfig.dangerRed, size: 20),
                              tooltip: 'Supprimer ce devis de la BDD',
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Supprimer ce devis ?'),
                                    content: Text('Voulez-vous supprimer définitivement le devis de $client de la base de données ?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuler')),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: AppConfig.dangerRed),
                                        onPressed: () => Navigator.of(c).pop(true),
                                        child: const Text('Supprimer'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  try {
                                    await http.delete(
                                      Uri.parse('${AppConfig.supabaseUrl}/rest/v1/devis_membres?id=eq.$id'),
                                      headers: {
                                        'apikey': AppConfig.supabaseAnonKey,
                                        'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
                                      },
                                    );
                                  } catch (_) {}
                                  Navigator.of(ctx).pop();
                                  _showHistoriqueDevisDialog();
                                }
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')),
            ],
          );
        },
      ),
    );
  }

  void _addNewLine() {
    if (_catalogueLocal.isNotEmpty) {
      final first = _catalogueLocal.first;
      setState(() {
        _lignes.add(DevisLigne(
          materiauId: first.id,
          designation: first.designation,
          unite: first.unite,
          quantite: 1,
          prixUnitaire: first.prixUnitaire,
        ));
      });
    } else {
      setState(() {
        _lignes.add(DevisLigne(
          designation: 'Article personnalisé',
          unite: 'pièce',
          quantite: 1,
          prixUnitaire: 0.0,
        ));
      });
    }
  }

  DevisDocData _docData(String devisRef, String saut) {
    return DevisDocData(
      numero: devisRef,
      etablissement: _etablissement,
      logo: _logo,
      documents: List<Map<String, String>>.from(_documentsEntreprise),
      client: _clientCtrl.text.trim(),
      projet: _projetCtrl.text.trim(),
      site: _siteCtrl.text.trim(),
      auteur: widget.user.fullName,
      matricule: widget.user.matricule,
      poste: widget.user.poste,
      explications: _explicationsCtrl.text.trim(),
      lignes: _lignes.map((l) => l.toJson()).toList(),
      mainOeuvre: _mainDOeuvre,
      total: _totalGeneral,
      sceau: saut,
      styleId: _styleId,
    );
  }

  bool _isUuid(String value) {
    return RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$').hasMatch(value);
  }

  Future<http.Response> _postFlexible(String table, Map<String, dynamic> body) async {
    final payload = Map<String, dynamic>.from(body);
    late http.Response last;
    for (var attempt = 0; attempt < 8; attempt++) {
      last = await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/$table'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          'Content-Type': 'application/json; charset=utf-8',
          'Prefer': 'return=minimal',
        },
        body: utf8.encode(jsonEncode(payload)),
      );
      if (last.statusCode >= 200 && last.statusCode < 300) return last;
      final match = RegExp(r"Could not find the '([^']+)' column").firstMatch(last.body);
      final column = match?.group(1);
      if (column == null || !payload.containsKey(column)) return last;
      payload.remove(column);
    }
    return last;
  }

  Future<String?> _resolveMembreId() async {
    if (_isUuid(widget.user.id)) return widget.user.id;
    final email = widget.user.email.trim();
    if (email.isEmpty) return null;
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/profiles?select=id&email=eq.${Uri.encodeComponent(email)}&limit=1'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      );
      if (res.statusCode != 200) return null;
      final rows = jsonDecode(res.body);
      if (rows is List && rows.isNotEmpty) {
        final id = rows.first['id']?.toString() ?? '';
        if (_isUuid(id)) return id;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _transmettre(String devisRef, String saut) async {
    final membreId = await _resolveMembreId();
    final snapshot = {
      'meta': {
        'style': _styleId,
        'explications': _explicationsCtrl.text.trim(),
        'main_oeuvre': _mainDOeuvre,
        'etablissement': _etablissement,
        'logo': _logo,
        'documents': _documentsEntreprise,
        'matricule': widget.user.matricule,
        'poste': widget.user.poste,
        'email': widget.user.email,
        'compte': widget.user.id,
      },
      'lignes': _lignes.map((l) => l.toJson()).toList(),
    };
    final body = <String, dynamic>{
      'numero_devis': devisRef,
      'nom_collaborateur': widget.user.fullName,
      'nom_client': _clientCtrl.text.trim(),
      'projet_prestation': _projetCtrl.text.trim(),
      'site_intervention': _siteCtrl.text.trim().isEmpty ? 'RDC' : _siteCtrl.text.trim(),
      'lignes_elements': snapshot,
      'total_ht': _totalGeneral,
      'devise': 'USD',
      'sceau_numerique_hash': saut,
      'statut': 'transmis_admin',
    };
    if (membreId != null) body['membre_id'] = membreId;

    var response = await _postFlexible('devis_membres', body);
    if (response.statusCode >= 400 && response.body.contains('membre_id')) {
      body.remove('membre_id');
      response = await _postFlexible('devis_membres', body);
    }
    if (response.statusCode >= 400 && response.body.contains('statut')) {
      body['statut'] = 'brouillon';
      response = await _postFlexible('devis_membres', body);
    }

    var ok = response.statusCode >= 200 && response.statusCode < 300;
    var detail = response.body;
    if (!ok) {
      final fallback = await _postFlexible('demandes_devis', {
        'nom': widget.user.fullName,
        'client_nom': _clientCtrl.text.trim(),
        'societe': _clientCtrl.text.trim(),
        'email': widget.user.email,
        'telephone': widget.user.phone.trim().isEmpty ? '+243970349724' : widget.user.phone.trim(),
        'services': ['Devis Membre: ${_projetCtrl.text.trim()}'],
        'prestation': _projetCtrl.text.trim(),
        'site_intervention': _siteCtrl.text.trim(),
        'localite': _siteCtrl.text.trim(),
        'details_besoin': jsonEncode(snapshot),
        'message': 'Chiffrage officiel $devisRef par ${widget.user.fullName}. Total ${_totalGeneral.toStringAsFixed(2)} USD.',
        'statut': 'nouveau',
        'montant_estime': _totalGeneral,
      });
      ok = fallback.statusCode >= 200 && fallback.statusCode < 300;
      detail = fallback.body;
    }

    if (ok) {
      final archive = _devisPayload(devisRef);
      archive['sceau'] = saut;
      archive['statut'] = 'transmis_admin';
      archive['created_at'] = DateTime.now().toIso8601String();
      archive['numero'] = devisRef;
      final owner = widget.user.id.trim().isNotEmpty ? widget.user.id.trim() : widget.user.email.trim();
      await DevisEnvoyeArchive.remember(owner, archive);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Devis $devisRef transmis à la direction.' : 'Le devis n\'a pas été transmis. ${detail.length > 180 ? detail.substring(0, 180) : detail}'),
        backgroundColor: ok ? AppConfig.successGreen : AppConfig.dangerRed,
      ),
    );
  }

  void _previewAndGeneratePdf() {
    if (_clientCtrl.text.isEmpty || _projetCtrl.text.isEmpty || _lignes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez renseigner le client, le projet et au moins une ligne chiffrée.')),
      );
      return;
    }

    final devisRef = 'DEV-MBR-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final sautNumerique = 'JBF-SEAL-SHA256-${widget.user.matricule}-${DateTime.now().millisecondsSinceEpoch.toRadixString(16).toUpperCase()}';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text('Aperçu · ${devisStyleById(_styleId).nom}', overflow: TextOverflow.ellipsis),
            ),
            IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
          ],
        ),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(
            child: DevisDocumentView(data: _docData(devisRef, sautNumerique)),
          ),
        ),
        actions: [
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _transmettre(devisRef, sautNumerique);
            },
            icon: const Icon(Icons.send),
            label: const Text('Transmettre à la Direction Admin'),
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FA),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _enteteDevis(),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Module Devis & BDD Locale de Matériaux',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppConfig.blackText),
                    ),
                    Text(
                      'Chiffrage hors-ligne. Le devis se télécharge en .jbf et s\'ouvre dans les applications JBF.',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _downloadJbf,
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Télécharger .jbf'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConfig.brandPink,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openJbf,
                      icon: const Icon(Icons.folder_open, size: 16),
                      label: const Text('Ouvrir .jbf'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _showHistoriqueDevisDialog,
                      icon: const Icon(Icons.history, size: 16),
                      label: const Text('Mes Devis Transmis'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E293B),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _showLocalDatabaseViewer,
                      icon: const Icon(Icons.storage, size: 16),
                      label: Text('Consulter Ma BDD Locale (${_catalogueLocal.length})'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade800,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _showAddMateriauDialog,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Enregistrer un Matériel'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConfig.brandPink,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Formulaire Informations Générales
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('1. Informations du Projet & Client / Propriétaire', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: _styleId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Style du document (21 modèles)',
                      prefixIcon: Icon(Icons.style, color: AppConfig.brandPink),
                    ),
                    items: devisDocStyles.map((style) {
                      return DropdownMenuItem(value: style.id, child: Text('${style.nom} — ${style.description}'));
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _styleId = value);
                    },
                  ),
                  const SizedBox(height: 14),
                  if (_assignedMissions.isNotEmpty) ...[
                    DropdownButtonFormField<MembreMission>(
                      value: _selectedMission,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Lier à un projet / mission transféré par l\'Admin',
                        prefixIcon: Icon(Icons.assignment_turned_in, color: AppConfig.brandPink),
                        helperText: 'Renseigne automatiquement le nom du client propriétaire, l\'intitulé et le site d\'intervention.',
                      ),
                      hint: const Text('Sélectionner une mission affectée par la Direction...'),
                      items: _assignedMissions.map((m) {
                        return DropdownMenuItem(
                          value: m,
                          child: Text('${m.titre} — Propriétaire : ${m.client} (${m.siteIntervention})', overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (m) {
                        if (m != null) {
                          setState(() {
                            _selectedMission = m;
                            _clientCtrl.text = m.client; // Nom du propriétaire automatique !
                            _projetCtrl.text = m.titre;
                            _siteCtrl.text = m.siteIntervention;
                            if (m.description.isNotEmpty) {
                              _explicationsCtrl.text = 'Prestation liée à l\'ordre de mission : ${m.titre}.\nCahier des charges : ${m.description}';
                            }
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _clientCtrl,
                          decoration: const InputDecoration(labelText: 'Nom du Client Propriétaire *', hintText: 'ex: Mutanda Mining SARL'),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _projetCtrl,
                          decoration: const InputDecoration(labelText: 'Intitulé des Travaux / Prestation *', hintText: 'ex: Réfection Tuyauterie Usine'),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _siteCtrl,
                          decoration: const InputDecoration(labelText: 'Site d\'Intervention', hintText: 'ex: Kolwezi (Tenke)'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Table des lignes de devis
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('2. Postes Chiffrés (Matériaux & Main d\'œuvre)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ElevatedButton.icon(
                        onPressed: _addNewLine,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Ajouter une Ligne'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue.shade700,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (_lignes.isEmpty)
                    const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('Aucune ligne. Cliquez sur "Ajouter une Ligne".')))
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _lignes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final l = _lignes[index];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              // Sélecteur auto-complété depuis BDD locale
                              Expanded(
                                flex: 4,
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('choix-$index-${l.materiauId}'),
                                  value: _catalogueLocal.any((item) => item.id == l.materiauId) ? l.materiauId : null,
                                  isExpanded: true,
                                  hint: Text(l.designation),
                                  decoration: const InputDecoration(labelText: 'Matériel (BDD Locale)', isDense: true),
                                  items: _catalogueLocal.map((m) {
                                    return DropdownMenuItem(
                                      value: m.id,
                                      child: Text('${m.designation} (${m.prixUnitaire.toStringAsFixed(2)} \$ / ${m.unite})', style: const TextStyle(fontSize: 12)),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      final found = _catalogueLocal.firstWhere((m) => m.id == val);
                                      setState(() {
                                        l.materiauId = found.id;
                                        l.designation = found.designation;
                                        l.unite = found.unite;
                                        l.prixUnitaire = found.prixUnitaire;
                                      });
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  initialValue: l.quantite.toStringAsFixed(0),
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Quantité', isDense: true),
                                  onChanged: (v) {
                                    setState(() {
                                      l.quantite = double.tryParse(v) ?? 1;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  key: ValueKey('prix-$index-${l.materiauId}'),
                                  initialValue: l.prixUnitaire.toStringAsFixed(2),
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(labelText: 'Prix Unit. (\$)', isDense: true),
                                  onChanged: (v) {
                                    setState(() {
                                      l.prixUnitaire = double.tryParse(v) ?? 0;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 14),
                              SizedBox(
                                width: 110,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text('Sous-total', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                    Text('${l.total.toStringAsFixed(2)} \$', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: AppConfig.dangerRed, size: 20),
                                onPressed: () => setState(() => _lignes.removeAt(index)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Section 3 : Main d'œuvre modifiable & Explications
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('3. Main d\'œuvre Qualifiée & Explications Détaillées',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _mainDOeuvreCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Coût Main d\'œuvre (USD) *',
                            prefixIcon: Icon(Icons.engineering, color: AppConfig.brandPink),
                            helperText: 'Montant modifiable pour la main d\'œuvre et prestations techniques.',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 4,
                        child: TextField(
                          controller: _explicationsCtrl,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Explications & Modalités par rapport au devis',
                            prefixIcon: Icon(Icons.notes, color: AppConfig.brandPink),
                            helperText: 'Précisez la méthodologie, garanties, délais et normes HSE appliquées.',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Récapitulatif Final & Bouton Générer PDF
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('Fournitures: ${_totalMateriaux.toStringAsFixed(2)} \$',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                          const Text('  •  ', style: TextStyle(color: Colors.grey)),
                          Text('Main d\'œuvre: ${_mainDOeuvre.toStringAsFixed(2)} \$',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Text('Total Net HT : ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.grey)),
                          Text(
                            '${_totalGeneral.toStringAsFixed(2)} USD',
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppConfig.blackText),
                          ),
                        ],
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: _previewAndGeneratePdf,
                    icon: const Icon(Icons.verified, size: 18),
                    label: const Text('Générer le Devis PDF & Saut Numérique'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppConfig.brandPink,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
