import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../theme/app_layout.dart';
import '../services/auth_service.dart';

class AuditLogItem {
  final String id;
  final String action;
  final String details;
  final String userEmail;
  final String userRole;
  final String ipAddress;
  final String severity; // info, warning, danger, success
  final String module; // Securite, Utilisateurs, Devis, Services, CMS, Pointage
  final DateTime timestamp;

  AuditLogItem({
    required this.id,
    required this.action,
    required this.details,
    required this.userEmail,
    required this.userRole,
    required this.ipAddress,
    required this.severity,
    required this.module,
    required this.timestamp,
  });

  factory AuditLogItem.fromJson(Map<String, dynamic> json) {
    return AuditLogItem(
      id: json['id']?.toString() ?? '',
      action: json['action'] ?? json['event_name'] ?? 'Action Inconnue',
      details: json['details']?.toString() ?? json['description']?.toString() ?? '',
      userEmail: json['user_email'] ?? json['actor_email'] ?? '',
      userRole: json['user_role'] ?? json['actor_role'] ?? '',
      ipAddress: json['ip_address'] ?? '',
      severity: json['severity'] ?? json['level'] ?? 'info',
      module: json['module'] ?? json['category'] ?? 'Général',
      timestamp: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  bool _isLoading = true;
  String? _loadError;
  List<AuditLogItem> _logs = [];
  String _selectedSeverity = 'Tous';
  String _selectedModule = 'Tous';
  String _searchQuery = '';

  final List<String> _severityFilters = ['Tous', 'Info', 'Warning', 'Danger', 'Success'];
  final List<String> _moduleFilters = ['Tous', 'Sécurité', 'Utilisateurs', 'Devis', 'Services', 'CMS', 'Système'];

  @override
  void initState() {
    super.initState();
    _fetchAuditLogs();
  }

  Future<void> _fetchAuditLogs() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final url = '${AppConfig.supabaseUrl}/rest/v1/audit_logs?select=*&order=created_at.desc&limit=100';
      final res = await http.get(
        Uri.parse(url),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': AuthService.restHeaders()['Authorization']!,
        },
      ).timeout(const Duration(seconds: 5));

      if (!mounted) return;
      if (res.statusCode == 200) {
        final List<dynamic> data = jsonDecode(res.body);
        setState(() {
          _logs = data.map((j) => AuditLogItem.fromJson(j)).toList();
          _isLoading = false;
          _loadError = _logs.isEmpty ? 'Aucune entrée dans audit_logs.' : null;
        });
        return;
      }
      setState(() {
        _logs = [];
        _isLoading = false;
        _loadError = 'Impossible de lire audit_logs (HTTP ${res.statusCode}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _logs = [];
        _isLoading = false;
        _loadError = 'Impossible de joindre audit_logs.';
      });
    }
  }

  List<AuditLogItem> get _filteredLogs {
    return _logs.where((l) {
      final matchesSearch = _searchQuery.isEmpty ||
          l.action.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.details.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.userEmail.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.ipAddress.toLowerCase().contains(_searchQuery.toLowerCase());

      final matchesSeverity = _selectedSeverity == 'Tous' ||
          l.severity.toLowerCase() == _selectedSeverity.toLowerCase();

      final matchesModule = _selectedModule == 'Tous' ||
          l.module.toLowerCase() == _selectedModule.toLowerCase();

      return matchesSearch && matchesSeverity && matchesModule;
    }).toList();
  }

  Color _getSeverityColor(String sev) {
    switch (sev.toLowerCase()) {
      case 'danger':
      case 'critique':
        return AppConfig.dangerRed;
      case 'warning':
      case 'alerte':
        return Colors.orange.shade800;
      case 'success':
        return AppConfig.successGreen;
      default:
        return const Color(0xFF2563EB);
    }
  }

  void _showLogDetailsDialog(AuditLogItem log) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.security, color: _getSeverityColor(log.severity)),
            const SizedBox(width: 8),
            Text(log.action, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: AppLayout.dialogWidth(context, 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow('Identifiant Unique', log.id),
              _buildDetailRow('Module / Périmètre', log.module),
              _buildDetailRow('Niveau de Gravité', log.severity.toUpperCase()),
              _buildDetailRow('Utilisateur / Acteur', '${log.userEmail} (${log.userRole})'),
              _buildDetailRow('Adresse IP & Emplacement', log.ipAddress),
              _buildDetailRow('Horodatage Enregistré', log.timestamp.toLocal().toString().split('.')[0]),
              const Divider(height: 24),
              const Text('Détails & Données de l\'action :', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Text(log.details, style: const TextStyle(fontSize: 13, fontFamily: 'monospace')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredLogs;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FA),
      body: Column(
        children: [
          // Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Audit Système & Journal des Opérations Traçables',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppConfig.blackText),
                      ),
                      Text(
                        'Traçabilité inaltérable des connexions, modifications critiques, gestion des rôles et sécurité RDC',
                        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: AppConfig.brandPink),
                  tooltip: 'Actualiser le journal',
                  onPressed: _fetchAuditLogs,
                ),
              ],
            ),
          ),

          // Filters Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            color: Colors.white,
            child: Row(
              children: [
                // Search Input
                Expanded(
                  flex: 3,
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: 'Rechercher par action, email, adresse IP ou mot-clé...',
                      filled: true,
                      fillColor: const Color(0xFFF9FAFB),
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                ),
                const SizedBox(width: 14),

                // Severity Filter
                DropdownButton<String>(
                  value: _selectedSeverity,
                  underline: const SizedBox(),
                  items: _severityFilters.map((s) => DropdownMenuItem(value: s, child: Text('Gravité : $s', style: const TextStyle(fontSize: 13)))).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedSeverity = val);
                  },
                ),
                const SizedBox(width: 14),

                // Module Filter
                DropdownButton<String>(
                  value: _selectedModule,
                  underline: const SizedBox(),
                  items: _moduleFilters.map((m) => DropdownMenuItem(value: m, child: Text('Module : $m', style: const TextStyle(fontSize: 13)))).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedModule = val);
                  },
                ),
              ],
            ),
          ),

          // Log List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppConfig.brandPink))
                : filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history_toggle_off, size: 54, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(_loadError ?? 'Aucune entrée d\'audit ne correspond aux critères.', style: const TextStyle(fontSize: 14, color: Colors.grey), textAlign: TextAlign.center),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final log = filtered[index];
                          final color = _getSeverityColor(log.severity);

                          return InkWell(
                            onTap: () => _showLogDetailsDialog(log),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.grey.shade200),
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 4, offset: const Offset(0, 2)),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: color.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(Icons.shield_outlined, color: color, size: 20),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(log.action, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.grey.shade100,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(log.module, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(log.details, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')} - ${log.timestamp.day}/${log.timestamp.month}/${log.timestamp.year}',
                                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(log.userEmail, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppConfig.blackText)),
                                      Text(log.ipAddress, style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
                                    ],
                                  ),
                                  const SizedBox(width: 10),
                                  const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                                ],
                              ),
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
