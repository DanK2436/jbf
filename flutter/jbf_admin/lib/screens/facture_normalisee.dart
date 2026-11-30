import 'dart:convert';

import 'package:flutter/material.dart';

import '../config/app_config.dart';

class FactureNormalisee extends StatelessWidget {
  final String numero;
  final String etablissement;
  final String logo;
  final List<Map<String, String>> documents;
  final String client;
  final String email;
  final String objet;
  final double montantHt;
  final DateTime emission;
  final DateTime echeance;

  const FactureNormalisee({
    super.key,
    required this.numero,
    required this.etablissement,
    required this.logo,
    required this.documents,
    required this.client,
    required this.email,
    required this.objet,
    required this.montantHt,
    required this.emission,
    required this.echeance,
  });

  double get tva => montantHt * 0.16;
  double get ttc => montantHt + tva;

  String _date(DateTime value) => '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _logoMark(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(etablissement, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppConfig.brandPink)),
                    const Text('Facture normalisée', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(numero, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('Émise le ${_date(emission)}', style: const TextStyle(fontSize: 12)),
                  Text('Échéance ${_date(echeance)}', style: const TextStyle(fontSize: 12)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: AppConfig.brandPink, thickness: 2),
          if (documents.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Documents de l\'entreprise', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ...documents.map((doc) => Text('• ${doc['nom']}', style: const TextStyle(fontSize: 12))),
          ],
          const SizedBox(height: 14),
          const Text('FACTURÉ À', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF6B7280))),
          Text(client, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          if (email.isNotEmpty) Text(email, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 14),
          Container(
            color: const Color(0xFF111827),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: const Row(
              children: [
                Expanded(flex: 5, child: Text('Désignation', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12))),
                Expanded(child: Text('Qté', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12))),
                Expanded(flex: 2, child: Text('Montant HT', textAlign: TextAlign.right, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: [
                Expanded(flex: 5, child: Text(objet.isEmpty ? 'Prestations et fournitures JBF' : objet)),
                const Expanded(child: Text('1')),
                Expanded(flex: 2, child: Text('${montantHt.toStringAsFixed(2)} USD', textAlign: TextAlign.right)),
              ],
            ),
          ),
          const Divider(),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 240,
              child: Column(
                children: [
                  _totalLine('Total HT', montantHt),
                  _totalLine('TVA 16 %', tva),
                  const SizedBox(height: 4),
                  _totalLine('Total TTC', ttc, strong: true),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Payable à 30 jours. Devise : USD. Document établi selon le modèle unique JBF.', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
        ],
      ),
    );
  }

  Widget _totalLine(String label, double value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w500))),
          Text('${value.toStringAsFixed(2)} USD', style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w500, color: strong ? AppConfig.brandPink : null)),
        ],
      ),
    );
  }

  Widget _logoMark() {
    if (logo.startsWith('data:')) {
      try {
        return Image.memory(base64Decode(logo.split(',').last), height: 46, width: 46, fit: BoxFit.contain);
      } catch (_) {}
    }
    if (logo.startsWith('http')) {
      return Image.network(logo, height: 46, width: 46, fit: BoxFit.contain, errorBuilder: (_, __, ___) => _fallback());
    }
    return _fallback();
  }

  Widget _fallback() {
    final letters = etablissement.trim().isEmpty ? 'JBF' : etablissement.trim().substring(0, etablissement.trim().length >= 3 ? 3 : 1).toUpperCase();
    return Container(
      height: 46,
      width: 46,
      alignment: Alignment.center,
      color: AppConfig.brandPink,
      child: Text(letters, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
    );
  }
}
