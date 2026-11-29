import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../theme/app_layout.dart';
import '../services/auth_service.dart';

class TicketsSupportAdminScreen extends StatefulWidget {
  const TicketsSupportAdminScreen({super.key});

  @override
  State<TicketsSupportAdminScreen> createState() => _TicketsSupportAdminScreenState();
}

class _TicketsSupportAdminScreenState extends State<TicketsSupportAdminScreen> {
  bool _isLoading = true;
  String? _loadError;
  List<Map<String, dynamic>> _tickets = [];

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/tickets_support?select=*&order=created_at.desc'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': AuthService.restHeaders()['Authorization']!,
        },
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode != 200) {
        if (!mounted) return;
        setState(() {
          _tickets = [];
          _loadError = 'Impossible de lire tickets_support (HTTP ${res.statusCode}).';
          _isLoading = false;
        });
        return;
      }

      final List<dynamic> list = jsonDecode(res.body);
      if (!mounted) return;
      setState(() {
        _tickets = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _tickets = [];
        _loadError = 'Erreur de connexion : $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _updateTicket(String id, {String? statut, String? reponse}) async {
    final body = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (statut != null) body['statut'] = statut;
    if (reponse != null) body['reponse_admin'] = reponse;

    try {
      final res = await http.patch(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/tickets_support?id=eq.${Uri.encodeComponent(id)}'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': AuthService.restHeaders()['Authorization']!,
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 8));

      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ticket mis à jour.'),
            backgroundColor: AppConfig.successGreen,
          ),
        );
        await _loadTickets();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('La mise à jour a échoué (HTTP ${res.statusCode}).'),
            backgroundColor: AppConfig.dangerRed,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Mise à jour impossible : $e'),
          backgroundColor: AppConfig.dangerRed,
        ),
      );
    }
  }

  void _showReplyDialog(Map<String, dynamic> ticket) {
    final ctrl = TextEditingController(text: ticket['reponse_admin']?.toString() ?? '');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Répondre au ticket'),
        content: SizedBox(
          width: AppLayout.dialogWidth(ctx, 480),
          child: TextField(
            controller: ctrl,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Réponse de la Direction',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
            onPressed: () {
              Navigator.of(ctx).pop();
              _updateTicket(
                ticket['id'].toString(),
                statut: 'en_traitement',
                reponse: ctrl.text.trim(),
              );
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String statut) {
    switch (statut) {
      case 'resolu':
      case 'ferme':
        return AppConfig.successGreen;
      case 'en_traitement':
      case 'en_cours':
        return AppConfig.warningOrange;
      default:
        return AppConfig.brandPink;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadTickets, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
    }

    if (_tickets.isEmpty) {
      return const Center(
        child: Text('Aucun ticket support web enregistré pour le moment.'),
      );
    }

    return RefreshIndicator(
      color: AppConfig.brandPink,
      onRefresh: _loadTickets,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _tickets.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final t = _tickets[index];
          final statut = (t['statut'] ?? 'ouvert').toString();
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t['sujet']?.toString() ?? 'Ticket support',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _statusColor(statut).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statut,
                          style: TextStyle(color: _statusColor(statut), fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${t['client_nom'] ?? 'Client'} • ${t['client_email'] ?? ''} • ${t['canal'] ?? 'web'} • ${t['priorite'] ?? 'normale'}',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Text(t['message']?.toString() ?? ''),
                  if ((t['reponse_admin'] ?? '').toString().trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Réponse : ${t['reponse_admin']}', style: const TextStyle(color: AppConfig.grayDark)),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(onPressed: () => _showReplyDialog(t), child: const Text('Répondre')),
                      TextButton(
                        onPressed: () => _updateTicket(t['id'].toString(), statut: 'en_traitement'),
                        child: const Text('En traitement'),
                      ),
                      TextButton(
                        onPressed: () => _updateTicket(t['id'].toString(), statut: 'resolu'),
                        child: const Text('Résolu'),
                      ),
                      TextButton(
                        onPressed: () => _updateTicket(t['id'].toString(), statut: 'ferme'),
                        child: const Text('Fermé'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
