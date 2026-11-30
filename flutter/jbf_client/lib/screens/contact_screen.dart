import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../models/client_models.dart';

class ContactScreen extends StatefulWidget {
  final ClientUser client;
  final VoidCallback onOpenService;
  final VoidCallback onOpenDevis;

  const ContactScreen({
    super.key,
    required this.client,
    required this.onOpenService,
    required this.onOpenDevis,
  });

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  Timer? _poll;

  String get _email => widget.client.email.trim().toLowerCase();

  String get _canal => _email.isNotEmpty ? 'client_$_email' : 'client_${widget.client.id}';

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 12), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat?canal_type=eq.${Uri.encodeComponent(_canal)}&order=created_at.asc'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200 && mounted) {
        final list = jsonDecode(res.body) as List<dynamic>;
        setState(() {
          _messages = list.map((row) => Map<String, dynamic>.from(row as Map)).toList();
          _loading = false;
        });
        _scrollToEnd();
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    final now = DateTime.now().toIso8601String();
    try {
      await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({
          'canal_type': _canal,
          'expediteur_id': widget.client.id,
          'expediteur_nom': widget.client.fullName.isNotEmpty ? widget.client.fullName : widget.client.email,
          'expediteur_avatar': 'CLI',
          'section_nom': widget.client.companyName,
          'message': text,
          'created_at': now,
        }),
      ).timeout(const Duration(seconds: 8));
      final idCanal = 'client_${widget.client.id}';
      if (idCanal != _canal) {
        await http.post(
          Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat'),
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
            'Content-Type': 'application/json',
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({
            'canal_type': idCanal,
            'expediteur_id': widget.client.id,
            'expediteur_nom': widget.client.fullName.isNotEmpty ? widget.client.fullName : widget.client.email,
            'expediteur_avatar': 'CLI',
            'section_nom': widget.client.companyName,
            'message': text,
            'created_at': now,
          }),
        ).timeout(const Duration(seconds: 8));
      }
    } catch (_) {}
    await _load(silent: true);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
    });
  }

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse(
      'https://wa.me/243970349724?text=${Uri.encodeComponent('Bonjour Direction JBF Service, je suis ${widget.client.companyName}. Je vous contacte au sujet de mon devis.')}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final chat = _chatCard();
    final actions = _actionColumn();

    return Container(
      color: const Color(0xFFF4F5F7),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: chat),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: actions),
                ],
              )
            : ListView(
                children: [
                  SizedBox(height: 460, child: chat),
                  const SizedBox(height: 12),
                  actions,
                ],
              ),
      ),
    );
  }

  Widget _chatCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Chat de devis', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      SizedBox(height: 2),
                      Text(
                        'Même conversation que l\'administration ouvre quand le devis est accepté.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'Actualiser'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppConfig.brandPink))
                : _messages.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Aucun message pour le moment. La direction ouvre cette conversation dès qu\'un devis est accepté.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.black54),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(14),
                        itemCount: _messages.length,
                        itemBuilder: (context, i) {
                          final row = _messages[i];
                          final mine = row['expediteur_id']?.toString() != 'admin' &&
                              !(row['expediteur_nom']?.toString() ?? '').contains('Direction');
                          return Align(
                            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              constraints: const BoxConstraints(maxWidth: 420),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: mine ? AppConfig.brandPink : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                row['message']?.toString() ?? '',
                                style: TextStyle(color: mine ? Colors.white : AppConfig.blackText, fontSize: 13.5),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Écrire à la direction au sujet de votre devis…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: AppConfig.brandPink),
                  onPressed: _send,
                  icon: const Icon(Icons.send, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionColumn() {
    return Column(
      children: [
        _actionTile(
          icon: Icons.chat,
          color: AppConfig.whatsappGreen,
          title: 'WhatsApp',
          subtitle: '+243 970 349 724 — direction commerciale',
          onTap: _openWhatsApp,
        ),
        const SizedBox(height: 10),
        _actionTile(
          icon: Icons.headset_mic,
          color: AppConfig.brandPink,
          title: 'Service client',
          subtitle: 'Tickets, permanence et assistance chantier',
          onTap: widget.onOpenService,
        ),
        const SizedBox(height: 10),
        _actionTile(
          icon: Icons.description,
          color: AppConfig.brandPink,
          title: 'Mes devis',
          subtitle: 'Suivre une demande ou en ouvrir une nouvelle',
          onTap: widget.onOpenDevis,
        ),
      ],
    );
  }

  Widget _actionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
