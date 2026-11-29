import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../config/app_config.dart';
import '../models/client_models.dart';
import '../services/auth_service.dart';

class SupportScreen extends StatefulWidget {
  final ClientUser? client;
  const SupportScreen({super.key, this.client});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _tickets = [];
  bool _isLoading = false;
  bool _ticketsLoading = false;
  String? _ticketsError;
  String? _chatError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadChat();
    _loadTickets();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _msgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _clientCanalId() => (widget.client?.id ?? '').trim();

  String _clientCanalEmail() => (widget.client?.email ?? '').trim().toLowerCase();

  Future<void> _loadChat() async {
    final clientId = _clientCanalId();
    final clientEmail = _clientCanalEmail();

    if (clientId.isEmpty && clientEmail.isEmpty) {
      if (!mounted) return;
      setState(() {
        _messages = [];
        _isLoading = false;
        _chatError = 'Connectez-vous pour voir la conversation avec la Direction Générale JBF.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _chatError = null;
    });

    try {
      final queryParams = clientId.isNotEmpty && clientEmail.isNotEmpty
          ? 'canal_type=in.(client_$clientId,client_$clientEmail)'
          : (clientId.isNotEmpty ? 'canal_type=eq.client_$clientId' : 'canal_type=eq.client_$clientEmail');

      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat?$queryParams&order=created_at.asc'),
        headers: AuthService.restHeaders(),
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        if (!mounted) return;
        setState(() {
          _messages = list.map((json) {
            final expId = json['expediteur_id']?.toString() ?? '';
            final isClient = (clientId.isNotEmpty && expId == clientId) ||
                json['expediteur_avatar'] == 'CLI';
            final createdAt = json['created_at']?.toString() ?? '';
            String timeStr = '';
            if (createdAt.isNotEmpty) {
              try {
                final dt = DateTime.parse(createdAt).toLocal();
                timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
              } catch (_) {}
            }
            return {
              'id': json['id']?.toString() ?? '',
              'sender': json['expediteur_nom'] ?? (isClient ? 'Vous' : 'Direction Générale JBF'),
              'text': json['message'] ?? '',
              'time': timeStr.isNotEmpty ? timeStr : '',
              'isClient': isClient,
              'pending': false,
              'raw': json,
            };
          }).toList();
          _isLoading = false;
          _chatError = null;
        });
        _scrollToBottom();
        return;
      }

      if (!mounted) return;
      setState(() {
        _messages = [];
        _isLoading = false;
        _chatError = "Impossible de charger la conversation (erreur ${res.statusCode}).";
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages = [];
        _isLoading = false;
        _chatError = "Impossible de charger la conversation. Vérifiez votre connexion et réessayez.";
      });
    }
  }

  Future<void> _sendMessage([String? quickText]) async {
    final text = (quickText ?? _msgController.text).trim();
    if (text.isEmpty) return;

    final clientId = _clientCanalId();
    if (clientId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Connectez-vous pour envoyer un message à la Direction Générale JBF.")),
      );
      return;
    }

    final clientName = widget.client?.companyName ?? widget.client?.fullName ?? 'Client Partenaire';
    final now = DateTime.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempId = 'msg-${now.millisecondsSinceEpoch}';

    setState(() {
      _messages.add({
        'id': tempId,
        'sender': 'Vous',
        'text': text,
        'time': timeStr,
        'isClient': true,
        'pending': true,
      });
      if (quickText == null) _msgController.clear();
    });
    _scrollToBottom();

    try {
      final res = await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat'),
        headers: {
          ...AuthService.restHeaders(),
          'Prefer': 'return=representation',
        },
        body: jsonEncode({
          'expediteur_id': clientId,
          'expediteur_nom': clientName,
          'expediteur_avatar': 'CLI',
          'canal_type': 'client_$clientId',
          'message': text,
        }),
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        String realId = tempId;
        try {
          final inserted = jsonDecode(res.body);
          if (inserted is List && inserted.isNotEmpty) {
            realId = inserted.first['id']?.toString() ?? tempId;
          }
        } catch (_) {}
        if (mounted) {
          setState(() {
            final idx = _messages.indexWhere((m) => m['id'] == tempId);
            if (idx != -1) {
              _messages[idx]['id'] = realId;
              _messages[idx]['pending'] = false;
            }
          });
        }
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _messages.removeWhere((m) => m['id'] == tempId);
    });
    if (quickText == null) _msgController.text = text;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Votre message n'a pas pu être transmis. Réessayez.")),
    );
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _editMessage(int index) async {
    if (index < 0 || index >= _messages.length) return;
    final msg = _messages[index];
    final editCtrl = TextEditingController(text: msg['text'] ?? '');

    final newText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifier mon message'),
        content: TextField(
          controller: editCtrl,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Votre message...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(editCtrl.text.trim()),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );

    if (newText != null && newText.isNotEmpty && newText != msg['text']) {
      final msgId = msg['id']?.toString() ?? '';
      if (msgId.isEmpty || msgId.startsWith('msg-')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Ce message n'est pas encore enregistré et ne peut pas être modifié.")),
          );
        }
        return;
      }
      try {
        final res = await http.patch(
          Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat?id=eq.$msgId'),
          headers: {
            ...AuthService.restHeaders(),
            'Prefer': 'return=minimal',
          },
          body: jsonEncode({'message': newText}),
        ).timeout(const Duration(seconds: 6));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          if (mounted) setState(() => _messages[index]['text'] = newText);
          return;
        }
      } catch (_) {}
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("La modification n'a pas pu être enregistrée.")),
        );
      }
    }
  }

  Future<void> _deleteMessage(int index) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce message'),
        content: const Text('Voulez-vous supprimer ce message ?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final msg = _messages[index];
      final msgId = msg['id']?.toString() ?? '';
      if (msgId.isEmpty || msgId.startsWith('msg-')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Ce message n'est pas encore enregistré.")),
          );
        }
        return;
      }
      try {
        final res = await http.delete(
          Uri.parse('${AppConfig.supabaseUrl}/rest/v1/messages_chat?id=eq.$msgId'),
          headers: AuthService.restHeaders(),
        ).timeout(const Duration(seconds: 6));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          if (mounted) setState(() => _messages.removeAt(index));
          return;
        }
      } catch (_) {}
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("La suppression n'a pas pu être effectuée.")),
        );
      }
    }
  }

  Future<void> _loadTickets() async {
    final clientId = widget.client?.id ?? '';
    final clientEmail = (widget.client?.email ?? '').toLowerCase();
    setState(() {
      _ticketsLoading = true;
      _ticketsError = null;
    });
    try {
      final filters = <String>[];
      if (clientId.isNotEmpty) filters.add('client_id.eq.${Uri.encodeComponent(clientId)}');
      if (clientEmail.isNotEmpty) filters.add('client_email.eq.${Uri.encodeComponent(clientEmail)}');
      final query = filters.isEmpty
          ? 'select=*&order=created_at.desc'
          : 'select=*&or=(${filters.join(',')})&order=created_at.desc';
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/tickets_support?$query'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': AuthService.restHeaders()['Authorization']!,
        },
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        if (!mounted) return;
        setState(() {
          _tickets = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _ticketsLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _tickets = [];
          _ticketsError = 'Impossible de charger les tickets (HTTP ${res.statusCode}).';
          _ticketsLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _tickets = [];
        _ticketsError = 'Erreur de connexion.';
        _ticketsLoading = false;
      });
    }
  }

  Future<void> _createTicket() async {
    final sujetCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    String priorite = 'normale';
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Nouveau ticket support'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: sujetCtrl, decoration: const InputDecoration(labelText: 'Sujet')),
                const SizedBox(height: 8),
                TextField(controller: msgCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Message')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: priorite,
                  decoration: const InputDecoration(labelText: 'Priorité'),
                  items: const [
                    DropdownMenuItem(value: 'basse', child: Text('Basse')),
                    DropdownMenuItem(value: 'normale', child: Text('Normale')),
                    DropdownMenuItem(value: 'haute', child: Text('Haute')),
                    DropdownMenuItem(value: 'urgente', child: Text('Urgente')),
                  ],
                  onChanged: (v) => setDlg(() => priorite = v ?? 'normale'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Envoyer'),
            ),
          ],
        ),
      ),
    );
    if (created != true) return;
    final sujet = sujetCtrl.text.trim();
    final message = msgCtrl.text.trim();
    if (sujet.isEmpty || message.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le sujet et le message sont obligatoires.'), backgroundColor: AppConfig.dangerRed),
      );
      return;
    }

    try {
      final res = await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/tickets_support'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': AuthService.restHeaders()['Authorization']!,
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({
          'client_id': widget.client?.id,
          'client_nom': widget.client?.companyName ?? widget.client?.fullName ?? 'Client',
          'client_email': widget.client?.email,
          'sujet': sujet,
          'message': message,
          'canal': 'app',
          'statut': 'ouvert',
          'priorite': priorite,
        }),
      ).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ticket enregistré.'), backgroundColor: AppConfig.successGreen),
        );
        await _loadTickets();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Le ticket n\'a pas pu être enregistré (HTTP ${res.statusCode}).'), backgroundColor: AppConfig.dangerRed),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Envoi impossible : $e'), backgroundColor: AppConfig.dangerRed),
      );
    }
  }

  Widget _buildTicketsTab() {
    if (_ticketsLoading) {
      return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
              onPressed: _createTicket,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nouveau ticket'),
            ),
          ),
          const SizedBox(height: 8),
          if (_ticketsError != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_ticketsError!, style: const TextStyle(color: AppConfig.dangerRed)),
            )
          else if (_tickets.isEmpty)
            const Expanded(
              child: Center(child: Text('Aucun ticket enregistré pour votre compte.')),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: _tickets.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final t = _tickets[index];
                  return Card(
                    child: ListTile(
                      title: Text(t['sujet']?.toString() ?? 'Ticket', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        '${t['statut'] ?? 'ouvert'} • ${t['priorite'] ?? 'normale'}\n${t['message'] ?? ''}'
                        '${(t['reponse_admin'] ?? '').toString().trim().isNotEmpty ? '\nRéponse : ${t['reponse_admin']}' : ''}',
                      ),
                      isThreeLine: true,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openWhatsApp() async {

    final uri = Uri.parse('https://wa.me/243970349724?text=Bonjour%20JBF%20Service,%20je%20souhaite%20une%20assistance%20client');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Messagerie & assistance client',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppConfig.blackText),
                      ),
                      Text(
                        'Interlocuteur direct : Direction Technique & Chefs de Projet JBF Service RDC',
                        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  indicatorColor: AppConfig.brandPink,
                  labelColor: AppConfig.brandPink,
                  unselectedLabelColor: Colors.grey.shade600,
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  tabs: const [
                    Tab(icon: Icon(Icons.chat), text: 'Messagerie Directe'),
                    Tab(icon: Icon(Icons.confirmation_number), text: 'Tickets Support'),
                    Tab(icon: Icon(Icons.phone_in_talk), text: 'Lignes Directes & WhatsApp'),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildLiveChatTab(),
                _buildTicketsTab(),
                _buildHotlineTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveChatTab() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // Chat header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      color: AppConfig.brandPink,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Text('DG', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Direction Générale JBF', style: TextStyle(fontWeight: FontWeight.bold, color: AppConfig.blackText, fontSize: 14)),
                        Text('Conversation officielle de votre dossier', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh, color: AppConfig.brandPink, size: 20),
                    tooltip: 'Actualiser',
                    onPressed: _loadChat,
                  ),
                ],
              ),
            ),

            // Pilules de questions rapides
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFFF8FAFC),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildQuickChip('Statut de mon devis'),
                    const SizedBox(width: 8),
                    _buildQuickChip('Avancement des travaux'),
                    const SizedBox(width: 8),
                    _buildQuickChip('Demande de facture proforma'),
                    const SizedBox(width: 8),
                    _buildQuickChip('Urgence sur notre site minier'),
                  ],
                ),
              ),
            ),

            // Message list
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppConfig.brandPink))
                  : _chatError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.error_outline, size: 44, color: Colors.grey.shade400),
                                const SizedBox(height: 12),
                                Text(_chatError!, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
                                const SizedBox(height: 12),
                                TextButton.icon(
                                  onPressed: _loadChat,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Réessayer'),
                                ),
                              ],
                            ),
                          ),
                        )
                  : _messages.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.chat_bubble_outline, size: 48, color: Colors.grey.shade300),
                              const SizedBox(height: 12),
                              Text(
                                'Aucun message pour le moment.',
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Écrivez à la Direction Générale JBF. Les messages sont enregistrés dans le même fil que l\'espace admin.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(18),
                          itemCount: _messages.length,
                          itemBuilder: (context, i) {
                            final m = _messages[i];
                            final isClient = m['isClient'] == true;

                            return Align(
                              alignment: isClient ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                constraints: const BoxConstraints(maxWidth: 520),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: isClient ? AppConfig.brandPink : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(14),
                                    topRight: const Radius.circular(14),
                                    bottomLeft: Radius.circular(isClient ? 14 : 2),
                                    bottomRight: Radius.circular(isClient ? 2 : 14),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: isClient ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          m['sender'] ?? '',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                            color: isClient ? Colors.white70 : AppConfig.brandPinkDark,
                                          ),
                                        ),
                                        if (isClient) ...[
                                          const SizedBox(width: 8),
                                          InkWell(
                                            onTap: () => _editMessage(i),
                                            child: const Icon(Icons.edit, size: 13, color: Colors.white70),
                                          ),
                                        ],
                                        const SizedBox(width: 6),
                                        InkWell(
                                          onTap: () => _deleteMessage(i),
                                          child: Icon(Icons.close, size: 13, color: isClient ? Colors.white60 : Colors.grey.shade500),
                                        ),
                                      ],
                                    ),
                          const SizedBox(height: 4),
                          Text(
                            m['text'] ?? '',
                            style: TextStyle(fontSize: 13.5, color: isClient ? Colors.white : AppConfig.blackText),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                m['time'] ?? '',
                                style: TextStyle(fontSize: 10, color: isClient ? Colors.white70 : Colors.grey.shade600),
                              ),
                              if (isClient && m['pending'] != true) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.done_all, size: 12, color: Colors.white70),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Input bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgController,
                      decoration: const InputDecoration(
                        hintText: 'Écrire un message à la Direction Générale JBF...',
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppConfig.brandPink),
                    icon: const Icon(Icons.send, size: 16),
                    label: const Text('Envoyer'),
                    onPressed: () => _sendMessage(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickChip(String label) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      backgroundColor: Colors.white,
      side: BorderSide(color: Colors.grey.shade300),
      onPressed: () => _sendMessage(label),
    );
  }

  Widget _buildHotlineTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF25D366), Color(0xFF1EBE5D)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.support_agent, color: Colors.white, size: 36),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Hotline WhatsApp Officielle 24/7',
                            style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '+243 970 349 724 • Ligne d\'astreinte immédiate chantiers miniers',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _openWhatsApp,
                        icon: const Icon(Icons.chat, size: 18),
                        label: const Text('Ouvrir WhatsApp Hotline'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1EBE5D),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
