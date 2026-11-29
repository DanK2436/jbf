import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/membre_models.dart';
import '../services/supabase_service.dart';
import '../widgets/stat_badge.dart';
import '../services/auth_service.dart';

class MissionsScreen extends StatefulWidget {
  final MembreUser? user;

  const MissionsScreen({super.key, this.user});

  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> {
  final _supabase = SupabaseService();
  bool _isLoading = true;
  List<MembreMission> _missions = [];
  String _filterMode = 'toutes'; // 'mes_missions' ou 'toutes'

  @override
  void initState() {
    super.initState();
    _loadMissions();
  }

  Future<void> _loadMissions() async {
    setState(() => _isLoading = true);
    final list = await _supabase.fetchMissions(
      agentNom: widget.user?.fullName,
      agentId: widget.user?.id,
      agentMatricule: widget.user?.matricule,
    );
    if (!mounted) return;
    setState(() {
      _missions = list;
      _isLoading = false;
    });
  }

  List<MembreMission> get _displayedMissions {
    if (_filterMode == 'toutes' || widget.user == null) {
      return _missions;
    }
    final myName = widget.user!.fullName.toLowerCase();
    final myId = widget.user!.id.toLowerCase();
    final myMat = widget.user!.matricule.toLowerCase();

    return _missions.where((m) {
      final chef = m.chefEquipe.toLowerCase();
      final desc = m.description.toLowerCase();
      final isAssigned = chef == myId ||
          chef == myMat ||
          chef.contains(myName) ||
          desc.contains(myName) ||
          desc.contains(myMat);
      return isAssigned;
    }).toList();
  }

  void _showDelegationDialog(MembreMission m) {
    final agentCtrl = TextEditingController();
    final roleCtrl = TextEditingController(text: 'Superviseur');
    final tacheCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.hub, color: AppConfig.brandPink),
              const SizedBox(width: 8),
              Expanded(child: Text('Délégation Opérationnelle — ${m.titre}', overflow: TextOverflow.ellipsis)),
            ],
          ),
          content: SingleChildScrollView(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 500),
              width: MediaQuery.of(context).size.width * 0.9,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'En tant que Chef d\'équipe, affectez des lots de travail ou déléguez des portions d\'intervention à vos superviseurs et membres simples.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: agentCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom du Membre / Superviseur *',
                      hintText: 'ex: Patrick Mwamba ou Junior Kalala',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: roleCtrl.text,
                    decoration: const InputDecoration(labelText: 'Niveau / Statut dans l\'équipe'),
                    items: const [
                      DropdownMenuItem(value: 'Superviseur', child: Text('Superviseur de Chantier')),
                      DropdownMenuItem(value: 'Membre simple', child: Text('Membre simple (Technicien/Opérateur)')),
                      DropdownMenuItem(value: 'Spécialiste HSE', child: Text('Spécialiste HSE')),
                    ],
                    onChanged: (v) => setDlgState(() => roleCtrl.text = v!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: tacheCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Tâche / Lot de travail confié *',
                      hintText: 'ex: Supervision du montage charpente, contrôle des serrages...',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
              onPressed: () async {
                if (agentCtrl.text.isEmpty || tacheCtrl.text.isEmpty) return;
                Navigator.of(ctx).pop();

                final newAgent = '${agentCtrl.text.trim()} (${roleCtrl.text}) : ${tacheCtrl.text.trim()}';

                // Sauvegarder dans agents_assignes Supabase
                try {
                  await http.patch(
                    Uri.parse('${AppConfig.supabaseUrl}/rest/v1/missions?id=eq.${m.id}'),
                    headers: {
                      'apikey': AppConfig.supabaseAnonKey,
                      'Authorization': AuthService.restHeaders()['Authorization']!,
                      'Content-Type': 'application/json',
                    },
                    body: jsonEncode({
                      'observations': '${m.description.isNotEmpty ? "${m.description}\n" : ""}[Délégation Chef d\'équipe] $newAgent',
                    }),
                  );
                } catch (_) {}

                _loadMissions();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Tâche déléguée à ${agentCtrl.text} enregistrée avec succès.'),
                    backgroundColor: AppConfig.successGreen,
                  ),
                );
              },
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Confirmer la Délégation'),
            ),
          ],
        ),
      ),
    );
  }

  void _showReportDialog(MembreMission m) {
    final reportCtrl = TextEditingController(text: m.rapport);
    String statut = m.statut;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Rapport Terrain — ${m.titre}'),
          content: SingleChildScrollView(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 500),
              width: MediaQuery.of(context).size.width * 0.9,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Client : ${m.client} • Site : ${m.siteIntervention}'),
                  const SizedBox(height: 12),
                  const Text('Statut de la mission', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: statut,
                    items: const [
                      DropdownMenuItem(value: 'en_cours', child: Text('En cours d\'exécution')),
                      DropdownMenuItem(value: 'terminee', child: Text('Terminée avec succès')),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => statut = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text('Observations, Avancement & Compte-Rendu', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: reportCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Détaillez les travaux exécutés, épreuves d\'étanchéité, pièces installées...',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _supabase.updateMissionRapport(m.id, reportCtrl.text, statut);
                _loadMissions();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Rapport transmis et enregistré dans la base de données Supabase')),
                );
              },
              child: const Text('Transmettre dans Supabase'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
    }

    final missions = _displayedMissions;

    return RefreshIndicator(
      onRefresh: _loadMissions,
      color: AppConfig.brandPink,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 450),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Mes Ordres de Mission & Chantiers',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(
                        widget.user != null
                            ? 'Agent : ${widget.user!.fullName} (${widget.user!.matricule}) • ${_missions.length} mission(s)'
                            : 'Données réelles de la table missions Supabase',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'toutes', label: Text('Toutes')),
                        ButtonSegment(value: 'mes_missions', label: Text('Mes Affectations')),
                      ],
                      selected: {_filterMode},
                      onSelectionChanged: (val) => setState(() => _filterMode = val.first),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, color: AppConfig.brandPink),
                      tooltip: 'Actualiser',
                      onPressed: _loadMissions,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            Expanded(
              child: missions.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.assignment_outlined, size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text(
                            _filterMode == 'mes_missions'
                                ? 'Aucune mission directement assignée à votre profil (${widget.user?.fullName}).'
                                : 'Aucune mission trouvée dans la base de données.',
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 10),
                          if (_filterMode == 'mes_missions')
                            ElevatedButton.icon(
                              icon: const Icon(Icons.list),
                              label: const Text('Voir toutes les missions'),
                              onPressed: () => setState(() => _filterMode = 'toutes'),
                            )
                          else
                            ElevatedButton.icon(
                              icon: const Icon(Icons.refresh),
                              label: const Text('Actualiser'),
                              onPressed: _loadMissions,
                            ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: missions.length,
                      itemBuilder: (context, index) {
                        final m = missions[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: Colors.grey.shade200),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: AppConfig.brandPinkTint,
                                      child: const Icon(Icons.assignment, color: AppConfig.brandPink, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 8,
                                            runSpacing: 4,
                                            children: [
                                              Text(m.titre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                              StatBadge(label: m.statut.toUpperCase(), status: m.statut),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text('Client : ${m.client} • Site : ${m.siteIntervention} • Domaine : ${m.serviceNom}',
                                              style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                                          const SizedBox(height: 2),
                                          Text('Date début : ${m.dateDebut.day}/${m.dateDebut.month}/${m.dateDebut.year} • Équipe : ${m.effectif} agent(s)',
                                              style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 18),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF1E293B),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.group_add, size: 15),
                                      label: const Text('Déléguer', style: TextStyle(fontSize: 12)),
                                      onPressed: () => _showDelegationDialog(m),
                                    ),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppConfig.brandPink,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      ),
                                      icon: const Icon(Icons.edit_note, size: 15),
                                      label: const Text('Rapport Terrain', style: TextStyle(fontSize: 12)),
                                      onPressed: () => _showReportDialog(m),
                                    ),
                                  ],
                                ),
                                if (m.description.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Cahier des charges :',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: Colors.grey.shade800),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(m.description, style: TextStyle(fontSize: 12, color: Colors.grey.shade900)),
                                ],
                                if (m.rapport.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF0FDF4),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFBBF7D0)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.check_circle, color: AppConfig.successGreen, size: 16),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Dernier Rapport Transmis : ${m.rapport}',
                                            style: const TextStyle(color: Color(0xFF166534), fontSize: 11.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
