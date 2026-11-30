import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class VisitesScreen extends StatefulWidget {
  const VisitesScreen({super.key});

  @override
  State<VisitesScreen> createState() => _VisitesScreenState();
}

class _VisitesScreenState extends State<VisitesScreen> {
  bool _loading = true;
  String? _error;
  List<DateTime> _visits = [];
  List<String> _visitors = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final since = DateTime.now().subtract(const Duration(days: 370)).toUtc().toIso8601String();
      final res = await http.get(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/audit_logs?action=eq.visite_site&created_at=gte.$since&select=admin_nom,created_at&order=created_at.desc&limit=5000'),
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
        },
      );
      if (res.statusCode != 200) {
        _error = 'Les visites ne sont pas encore lisibles.';
        _visits = [];
        _visitors = [];
      } else {
        final rows = jsonDecode(res.body);
        final times = <DateTime>[];
        final people = <String>[];
        if (rows is List) {
          for (final row in rows) {
            final map = Map<String, dynamic>.from(row as Map);
            final when = DateTime.tryParse((map['created_at'] ?? '').toString())?.toLocal();
            if (when == null) continue;
            times.add(when);
            people.add((map['admin_nom'] ?? '').toString());
          }
        }
        _visits = times;
        _visitors = people;
      }
    } catch (_) {
      _error = 'Impossible de charger les visites.';
    }
    if (mounted) setState(() => _loading = false);
  }

  int _count(bool Function(DateTime) test) {
    return _visits.where(test).length;
  }

  int _unique(bool Function(DateTime) test) {
    final ids = <String>{};
    for (var i = 0; i < _visits.length; i++) {
      if (test(_visits[i])) ids.add(_visitors[i]);
    }
    return ids.length;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final startDay = DateTime(now.year, now.month, now.day);
    final startWeek = startDay.subtract(Duration(days: now.weekday - 1));
    final startMonth = DateTime(now.year, now.month, 1);
    final startYear = DateTime(now.year, 1, 1);
    bool from(DateTime start, DateTime visit) => !visit.isBefore(start);

    if (_loading) return const Center(child: CircularProgressIndicator(color: AppConfig.brandPink));

    final byDay = <String, int>{};
    for (final visit in _visits.where((visit) => from(startMonth, visit))) {
      final key = '${visit.day.toString().padLeft(2, '0')}/${visit.month.toString().padLeft(2, '0')}';
      byDay[key] = (byDay[key] ?? 0) + 1;
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Visiteurs du site web', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            _error ?? 'Une visite est comptée une fois par navigateur et par jour.',
            style: TextStyle(color: Colors.grey.shade700),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _card('Aujourd\'hui', _count((v) => from(startDay, v)), _unique((v) => from(startDay, v))),
              _card('Cette semaine', _count((v) => from(startWeek, v)), _unique((v) => from(startWeek, v))),
              _card('Ce mois', _count((v) => from(startMonth, v)), _unique((v) => from(startMonth, v))),
              _card('Cette année', _count((v) => from(startYear, v)), _unique((v) => from(startYear, v))),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Détail du mois', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          if (byDay.isEmpty) const Text('Aucune visite enregistrée sur cette période.'),
          ...byDay.entries.map((entry) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.key),
                trailing: Text('${entry.value} visite(s)', style: const TextStyle(fontWeight: FontWeight.w700)),
              )),
        ],
      ),
    );
  }

  Widget _card(String label, int visits, int people) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade700)),
          const SizedBox(height: 6),
          Text('$people', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppConfig.brandPink)),
          Text('$visits passage(s)', style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
