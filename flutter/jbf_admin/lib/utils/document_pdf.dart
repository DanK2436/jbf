import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'company_identity.dart';
import 'french_amount.dart';
import 'lubumbashi_time.dart';

class InvoiceLine {
  final String designation;
  final num? quantite;
  final num? prixUnitaire;
  final num? montantHt;
  const InvoiceLine({
    required this.designation,
    required this.quantite,
    required this.prixUnitaire,
    required this.montantHt,
  });
}

class InvoiceDocument {
  final String numero;
  final String clientNom;
  final String clientEntreprise;
  final String clientAdresse;
  final String clientNif;
  final DateTime? dateEmission;
  final DateTime? dateEcheance;
  final String devise;
  final num? montantHt;
  final num? montantTva;
  final num? montantTtc;
  final String designation;
  final String statut;
  final List<InvoiceLine> lignes;
  final CompanyIdentity company;

  const InvoiceDocument({
    required this.numero,
    required this.clientNom,
    required this.clientEntreprise,
    required this.clientAdresse,
    required this.clientNif,
    required this.dateEmission,
    required this.dateEcheance,
    required this.devise,
    required this.montantHt,
    required this.montantTva,
    required this.montantTtc,
    required this.designation,
    required this.statut,
    required this.lignes,
    required this.company,
  });

  factory InvoiceDocument.fromFacture(Map<String, dynamic> f, CompanyIdentity company, {List<InvoiceLine> lignes = const []}) {
    num? maybe(dynamic v) {
      if (v == null || v.toString().trim().isEmpty) return null;
      return num.tryParse(v.toString());
    }
    final ht = maybe(f['montant_ht']);
    final tva = maybe(f['montant_tva']);
    final ttc = maybe(f['montant_ttc'] ?? f['montant_total'] ?? f['montant_usd']);
    final designation = (f['designation'] ?? f['libelle'] ?? f['description'] ?? f['objet'] ?? '').toString().trim();
    final resolvedLignes = lignes.isNotEmpty
        ? lignes
        : [
            InvoiceLine(
              designation: designation.isNotEmpty ? designation : 'Non renseigné',
              quantite: 1,
              prixUnitaire: ht,
              montantHt: ht,
            ),
          ];
    return InvoiceDocument(
      numero: (f['numero_facture'] ?? f['reference'] ?? '').toString(),
      clientNom: (f['client_nom'] ?? '').toString(),
      clientEntreprise: (f['client_entreprise'] ?? f['societe'] ?? f['client_nom'] ?? '').toString(),
      clientAdresse: (f['client_adresse'] ?? '').toString(),
      clientNif: (f['client_nif'] ?? '').toString(),
      dateEmission: LubumbashiTime.tryParse(f['date_emission'] ?? f['created_at']),
      dateEcheance: LubumbashiTime.tryParse(f['date_echeance']),
      devise: (f['devise'] ?? 'USD').toString(),
      montantHt: ht,
      montantTva: tva,
      montantTtc: ttc,
      designation: designation,
      statut: (f['statut'] ?? '').toString(),
      lignes: resolvedLignes,
      company: company,
    );
  }
}

class PayslipDocument {
  final String agentNom;
  final String matricule;
  final String poste;
  final int annee;
  final int mois;
  final num salaireBrut;
  final num? retenueInss;
  final num? retenueIprf;
  final num? autresRetenues;
  final num netAPayer;
  final String devise;
  final DateTime? emittedAt;
  final CompanyIdentity company;

  const PayslipDocument({
    required this.agentNom,
    required this.matricule,
    required this.poste,
    required this.annee,
    required this.mois,
    required this.salaireBrut,
    required this.retenueInss,
    required this.retenueIprf,
    required this.autresRetenues,
    required this.netAPayer,
    required this.devise,
    required this.emittedAt,
    required this.company,
  });

  factory PayslipDocument.fromRow(Map<String, dynamic> r, CompanyIdentity company) {
    num n(dynamic v) => num.tryParse((v ?? '').toString()) ?? 0;
    num? maybe(dynamic v) {
      if (v == null || v.toString().trim().isEmpty) return null;
      return num.tryParse(v.toString());
    }
    return PayslipDocument(
      agentNom: (r['agent_nom'] ?? '').toString(),
      matricule: (r['matricule'] ?? '').toString(),
      poste: (r['poste'] ?? '').toString(),
      annee: int.tryParse((r['periode_annee'] ?? '').toString()) ?? 0,
      mois: int.tryParse((r['periode_mois'] ?? '').toString()) ?? 0,
      salaireBrut: n(r['salaire_brut']),
      retenueInss: maybe(r['retenue_inss']),
      retenueIprf: maybe(r['retenue_iprf']),
      autresRetenues: maybe(r['autres_retenues']),
      netAPayer: n(r['net_a_payer']),
      devise: (r['devise'] ?? 'USD').toString(),
      emittedAt: LubumbashiTime.tryParse(r['emitted_at'] ?? r['created_at']),
      company: company,
    );
  }
}

class DocumentPdf {
  static const _pink = PdfColor.fromInt(0xFFE6007E);
  static const _black = PdfColor.fromInt(0xFF0C0C0E);
  static const _gray = PdfColor.fromInt(0xFFF4F4F5);
  static const _muted = PdfColor.fromInt(0xFF64748B);

  static Future<Uint8List?> _logoBytes() async {
    try {
      final data = await rootBundle.load('assets/logo.png');
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static String _money(num? v, String devise) {
    if (v == null) return 'Non renseigné';
    final d = devise.trim().isEmpty ? 'USD' : devise.trim();
    return '${v.toStringAsFixed(2)} $d';
  }

  static String _orBlank(String v) => v.trim().isEmpty ? 'Non renseigné' : v.trim();

  static Future<Uint8List> buildInvoice(InvoiceDocument inv) async {
    final logo = await _logoBytes();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          _header(logo, inv.company, titre: 'FACTURE', sousTitre: inv.numero.isEmpty ? 'Non renseigné' : 'N° ${inv.numero}'),
          pw.SizedBox(height: 18),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _box('Établissement / Prestataire', [
                inv.company.nom,
                'Adresse : ${inv.company.adresseLabel}',
                'NIF : ${inv.company.nifLabel}',
                'RCCM : ${inv.company.rccmLabel}',
                'IDNAT : ${inv.company.idnatLabel}',
                'Tél. : ${inv.company.telephoneLabel}',
                'E-mail : ${inv.company.emailLabel}',
              ])),
              pw.SizedBox(width: 16),
              pw.Expanded(child: _box('Client / Entreprise', [
                _orBlank(inv.clientEntreprise.isNotEmpty ? inv.clientEntreprise : inv.clientNom),
                if (inv.clientNom.isNotEmpty && inv.clientNom != inv.clientEntreprise) 'Contact : ${inv.clientNom}',
                'Adresse : ${_orBlank(inv.clientAdresse)}',
                'NIF : ${_orBlank(inv.clientNif)}',
              ])),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Date d\'émission : ${inv.dateEmission != null ? LubumbashiTime.date(inv.dateEmission!) : 'Non renseigné'}'
            '    •    Date d\'échéance : ${inv.dateEcheance != null ? LubumbashiTime.date(inv.dateEcheance!) : 'Non renseigné'}'
            '    •    Devise : ${inv.devise.isEmpty ? 'USD' : inv.devise}'
            '${inv.statut.trim().isEmpty ? '' : '    •    Statut : ${inv.statut}'}',
            style: const pw.TextStyle(fontSize: 9, color: _muted),
          ),
          pw.SizedBox(height: 12),
          _linesTable(inv),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              width: 240,
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _gray,
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                children: [
                  _totRow('Total HT', _money(inv.montantHt, inv.devise)),
                  _totRow('TVA${inv.company.tvaTaux.trim().isEmpty ? '' : ' (${inv.company.tvaTaux})'}', _money(inv.montantTva, inv.devise)),
                  pw.Divider(),
                  _totRow('Total TTC', _money(inv.montantTtc, inv.devise), bold: true),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            inv.montantTtc == null
                ? 'Arrêté de la présente facture : Non renseigné (montant TTC absent).'
                : 'Arrêté la présente facture à la somme de : ${FrenchAmount.letters(inv.montantTtc!, inv.devise)}.',
            style: const pw.TextStyle(fontSize: 10, color: _black),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'Document établi à Lubumbashi (heure UTC+2). Les identifiants fiscaux non renseignés restent à compléter dans l\'admin CMS.',
            style: const pw.TextStyle(fontSize: 8, color: _muted),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> buildPayslip(PayslipDocument slip) async {
    final logo = await _logoBytes();
    final doc = pw.Document();
    final retenues = <List<String>>[];
    void addRetenue(String label, num? v) {
      retenues.add([label, v == null ? 'Non renseigné' : _money(v, slip.devise)]);
    }
    addRetenue('INSS', slip.retenueInss);
    addRetenue('IPRF', slip.retenueIprf);
    addRetenue('Autres retenues', slip.autresRetenues);
    final hasRetenueChiffree = slip.retenueInss != null || slip.retenueIprf != null || slip.autresRetenues != null;
    final totalRetenues = hasRetenueChiffree ? (slip.retenueInss ?? 0) + (slip.retenueIprf ?? 0) + (slip.autresRetenues ?? 0) : null;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => [
          _header(logo, slip.company, titre: 'FICHE DE PAIE', sousTitre: LubumbashiTime.monthYear(slip.annee, slip.mois)),
          pw.SizedBox(height: 18),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: _box('Employeur', [
                slip.company.nom,
                'Adresse : ${slip.company.adresseLabel}',
                'NIF : ${slip.company.nifLabel}',
                'RCCM : ${slip.company.rccmLabel}',
                'IDNAT : ${slip.company.idnatLabel}',
              ])),
              pw.SizedBox(width: 16),
              pw.Expanded(child: _box('Agent / Collaborateur', [
                _orBlank(slip.agentNom),
                'Matricule : ${_orBlank(slip.matricule)}',
                'Poste : ${_orBlank(slip.poste)}',
                'Période : ${LubumbashiTime.monthYear(slip.annee, slip.mois)}',
              ])),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headerDecoration: const pw.BoxDecoration(color: _gray),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: _black),
            cellStyle: const pw.TextStyle(fontSize: 10, color: _black),
            cellAlignments: {1: pw.Alignment.centerRight},
            headers: ['Libellé', 'Montant'],
            data: [
              ['Salaire brut', _money(slip.salaireBrut, slip.devise)],
              ...retenues,
              ['Total des retenues chiffrées', _money(totalRetenues, slip.devise)],
              ['Net à payer', _money(slip.netAPayer, slip.devise)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Arrêté le net à payer à la somme de : ${FrenchAmount.letters(slip.netAPayer, slip.devise)}.',
            style: const pw.TextStyle(fontSize: 10),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Émise le : ${slip.emittedAt != null ? LubumbashiTime.dateTime(slip.emittedAt!) : 'Non renseigné'}. '
            'Les retenues non renseignées n\'ont pas été inventées.',
            style: const pw.TextStyle(fontSize: 8, color: _muted),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> share(Uint8List bytes, String filename) {
    return Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static pw.Widget _header(Uint8List? logo, CompanyIdentity company, {required String titre, required String sousTitre}) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (logo != null)
          pw.Image(pw.MemoryImage(logo), height: 48)
        else
          pw.Container(width: 48, height: 48, color: _pink),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(company.nom, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _black)),
              pw.Text('République Démocratique du Congo', style: const pw.TextStyle(fontSize: 9, color: _muted)),
            ],
          ),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(titre, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _pink)),
            pw.Text(sousTitre, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _black)),
          ],
        ),
      ],
    );
  }

  static pw.Widget _box(String title, List<String> lines) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: const PdfColor.fromInt(0xFFE2E8F0)),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _pink)),
          pw.SizedBox(height: 6),
          ...lines.map((l) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 2),
                child: pw.Text(l, style: const pw.TextStyle(fontSize: 9, color: _black)),
              )),
        ],
      ),
    );
  }

  static pw.Widget _linesTable(InvoiceDocument inv) {
    return pw.TableHelper.fromTextArray(
      headerDecoration: const pw.BoxDecoration(color: _gray),
      headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: _black),
      cellStyle: const pw.TextStyle(fontSize: 9, color: _black),
      cellAlignments: {
        1: pw.Alignment.centerRight,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
      },
      headers: const ['Désignation des prestations', 'Qté', 'Prix unitaire', 'Montant HT'],
      data: inv.lignes
          .map((l) => [
                l.designation,
                l.quantite == null ? 'Non renseigné' : l.quantite.toString(),
                _money(l.prixUnitaire, inv.devise),
                _money(l.montantHt, inv.devise),
              ])
          .toList(),
    );
  }

  static pw.Widget _totRow(String k, String v, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(k, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(v, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ],
      ),
    );
  }
}
