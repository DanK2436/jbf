import 'dart:convert';

import 'package:flutter/material.dart';

import 'devis_styles.dart';

class DevisDocData {
  final String numero;
  final String etablissement;
  final String logo;
  final List<Map<String, String>> documents;
  final String client;
  final String projet;
  final String site;
  final String auteur;
  final String matricule;
  final String poste;
  final String explications;
  final List<Map<String, dynamic>> lignes;
  final double mainOeuvre;
  final double total;
  final String sceau;
  final String styleId;

  const DevisDocData({
    required this.numero,
    required this.etablissement,
    this.logo = '',
    this.documents = const [],
    required this.client,
    required this.projet,
    required this.site,
    required this.auteur,
    this.matricule = '',
    this.poste = '',
    this.explications = '',
    required this.lignes,
    required this.mainOeuvre,
    required this.total,
    this.sceau = '',
    this.styleId = 'classique',
  });

  double get totalMateriaux {
    return lignes.fold<double>(0, (sum, line) {
      final direct = line['total'];
      if (direct is num) return sum + direct.toDouble();
      final qty = (line['quantite'] as num?)?.toDouble() ?? 0;
      final price = (line['prix_unitaire'] as num?)?.toDouble() ?? 0;
      return sum + qty * price;
    });
  }
}

class DevisDocumentView extends StatelessWidget {
  final DevisDocData data;

  const DevisDocumentView({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final style = devisStyleById(data.styleId);
    final titleStyle = TextStyle(
      fontSize: style.layout == DevisLayout.bandeau ? 22 : 20,
      fontWeight: FontWeight.w700,
      color: style.layout == DevisLayout.bandeau ? Colors.white : style.accent,
      fontFamily: style.serif ? 'serif' : null,
      letterSpacing: style.uppercaseTitle ? 1.1 : 0,
    );
    final body = TextStyle(fontSize: 12.5, color: style.ink, height: 1.35, fontFamily: style.serif ? 'serif' : null);
    final page = Container(
      color: style.page,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(style, titleStyle),
          const SizedBox(height: 16),
          _parties(style, body),
          const SizedBox(height: 14),
          Text(style.uppercaseTitle ? 'DÉTAIL DES PRESTATIONS' : 'Détail des prestations', style: body.copyWith(fontWeight: FontWeight.w700, color: style.accent)),
          const SizedBox(height: 8),
          _table(style),
          const SizedBox(height: 14),
          _totals(style),
          if (data.documents.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Documents de l\'entreprise', style: body.copyWith(fontWeight: FontWeight.w700)),
            ...data.documents.map((doc) => Text('• ${doc['nom'] ?? ''}', style: body)),
          ],
          if (data.sceau.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Référence de conformité', style: body.copyWith(fontWeight: FontWeight.w700, color: style.accent)),
            Text(data.sceau, style: body.copyWith(fontFamily: 'monospace', fontSize: 10)),
          ],
          if (style.layout == DevisLayout.signature) ...[
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: _signBlock('Pour ${_short(data.etablissement)}', data.auteur, style)),
                const SizedBox(width: 24),
                Expanded(child: _signBlock('Bon pour accord', data.client, style)),
              ],
            ),
          ],
        ],
      ),
    );

    final framed = Container(
      decoration: BoxDecoration(
        border: style.layout == DevisLayout.colonne ? Border(left: BorderSide(color: style.accent, width: 8)) : null,
      ),
      child: page,
    );

    if (style.layout == DevisLayout.encadre) {
      return Container(
        decoration: BoxDecoration(border: Border.all(color: style.rule, width: 2)),
        padding: const EdgeInsets.all(6),
        child: Container(decoration: BoxDecoration(border: Border.all(color: style.rule)), child: framed),
      );
    }
    return framed;
  }

  Widget _header(DevisDocStyle style, TextStyle titleStyle) {
    final title = style.uppercaseTitle ? 'DEVIS' : 'Devis';
    final name = Text(data.etablissement, style: titleStyle);
    final subtitle = Text(
      '$title  ·  ${data.numero}',
      style: TextStyle(color: style.layout == DevisLayout.bandeau ? Colors.white70 : style.muted, fontSize: 12),
    );
    final brand = Row(
      children: [
        _logo(style),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, subtitle])),
      ],
    );
    if (style.layout == DevisLayout.bandeau) {
      return Container(color: style.accent, padding: const EdgeInsets.all(16), child: brand);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        brand,
        const SizedBox(height: 8),
        Container(height: style.layout == DevisLayout.ligne ? 1 : 3, color: style.rule),
        if (style.layout == DevisLayout.lettre) ...[
          const SizedBox(height: 2),
          Container(height: 1, color: style.rule),
        ],
      ],
    );
  }

  Widget _parties(DevisDocStyle style, TextStyle body) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Destinataire', style: body.copyWith(color: style.muted, fontSize: 11)),
        Text(data.client, style: body.copyWith(fontWeight: FontWeight.w700)),
        Text('Projet : ${data.projet}', style: body),
        Text('Site : ${data.site.isEmpty ? '—' : data.site}', style: body),
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Émis par', style: body.copyWith(color: style.muted, fontSize: 11)),
        Text(data.auteur, style: body.copyWith(fontWeight: FontWeight.w700)),
        if (data.matricule.isNotEmpty) Text('Matricule : ${data.matricule}', style: body),
        if (data.poste.isNotEmpty) Text(data.poste, style: body),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: left), const SizedBox(width: 16), Expanded(child: right)]),
        if (data.explications.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            color: style.band,
            child: Text(data.explications.trim(), style: body),
          ),
        ],
      ],
    );
  }

  Widget _table(DevisDocStyle style) {
    final header = _row(['Désignation', 'Unité', 'Qté', 'P.U.', 'Total'], style, header: true);
    final rows = <Widget>[header];
    for (var i = 0; i < data.lignes.length; i++) {
      final line = data.lignes[i];
      final qty = (line['quantite'] as num?)?.toDouble() ?? 0;
      final price = (line['prix_unitaire'] as num?)?.toDouble() ?? 0;
      final total = (line['total'] as num?)?.toDouble() ?? qty * price;
      rows.add(_row([
        (line['designation'] ?? '').toString(),
        (line['unite'] ?? '').toString(),
        qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2),
        price.toStringAsFixed(2),
        total.toStringAsFixed(2),
      ], style, zebra: style.zebra && i.isOdd));
    }
    return Column(children: rows);
  }

  Widget _row(List<String> cells, DevisDocStyle style, {bool header = false, bool zebra = false}) {
    final flex = [4, 2, 1, 2, 2];
    return Container(
      color: header ? style.tableHead : (zebra ? style.band : Colors.transparent),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: flex[i],
              child: Text(
                cells[i],
                textAlign: i >= 3 ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: header ? FontWeight.w700 : FontWeight.w500,
                  color: header ? style.tableInk : style.ink,
                  fontFamily: style.serif ? 'serif' : null,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _totals(DevisDocStyle style) {
    final box = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: style.rule, width: 2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('Fournitures  ${data.totalMateriaux.toStringAsFixed(2)} USD', style: TextStyle(color: style.muted, fontSize: 12)),
          Text('Main d\'œuvre  ${data.mainOeuvre.toStringAsFixed(2)} USD', style: TextStyle(color: style.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text('${data.total.toStringAsFixed(2)} USD', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: style.accent)),
          Text('Total net HT', style: TextStyle(fontSize: 11, color: style.muted)),
        ],
      ),
    );
    return Align(alignment: Alignment.centerRight, child: SizedBox(width: 280, child: box));
  }

  Widget _signBlock(String label, String name, DevisDocStyle style) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: style.muted)),
        const SizedBox(height: 28),
        Container(height: 1, color: style.rule),
        const SizedBox(height: 4),
        Text(name, style: TextStyle(fontSize: 12, color: style.ink)),
      ],
    );
  }

  Widget _logo(DevisDocStyle style) {
    if (data.logo.startsWith('data:')) {
      try {
        return Image.memory(base64Decode(data.logo.split(',').last), height: 42, width: 42, fit: BoxFit.contain);
      } catch (_) {}
    }
    if (data.logo.startsWith('http')) {
      return Image.network(data.logo, height: 42, width: 42, fit: BoxFit.contain, errorBuilder: (_, __, ___) => _mark(style));
    }
    return _mark(style);
  }

  Widget _mark(DevisDocStyle style) {
    return Container(
      height: 42,
      width: 42,
      alignment: Alignment.center,
      color: style.layout == DevisLayout.bandeau ? Colors.white : style.accent,
      child: Text(_short(data.etablissement), style: TextStyle(color: style.layout == DevisLayout.bandeau ? style.accent : Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
    );
  }

  String _short(String value) {
    final clean = value.trim();
    if (clean.isEmpty) return 'JBF';
    return clean.substring(0, clean.length >= 3 ? 3 : clean.length).toUpperCase();
  }
}
