import 'package:flutter/material.dart';

enum DevisLayout { bandeau, lettre, rapport, encadre, ligne, colonne, signature }

class DevisDocStyle {
  final String id;
  final String nom;
  final String description;
  final DevisLayout layout;
  final Color page;
  final Color ink;
  final Color accent;
  final Color muted;
  final Color tableHead;
  final Color tableInk;
  final Color band;
  final Color rule;
  final bool serif;
  final bool uppercaseTitle;
  final bool zebra;

  const DevisDocStyle({
    required this.id,
    required this.nom,
    required this.description,
    required this.layout,
    required this.page,
    required this.ink,
    required this.accent,
    required this.muted,
    required this.tableHead,
    required this.tableInk,
    required this.band,
    required this.rule,
    required this.serif,
    required this.uppercaseTitle,
    required this.zebra,
  });
}

const devisDocStyles = <DevisDocStyle>[
  DevisDocStyle(id: 'classique', nom: 'Classique', description: 'Titre centré, filet simple, tableau clair', layout: DevisLayout.lettre, page: Color(0xFFFFFFFF), ink: Color(0xFF1F2937), accent: Color(0xFF1E3A8A), muted: Color(0xFF6B7280), tableHead: Color(0xFF1E3A8A), tableInk: Colors.white, band: Color(0xFFF8FAFC), rule: Color(0xFF1E3A8A), serif: true, uppercaseTitle: true, zebra: false),
  DevisDocStyle(id: 'professionnel', nom: 'Professionnel', description: 'Bandeau plein et totaux à droite', layout: DevisLayout.bandeau, page: Color(0xFFFFFFFF), ink: Color(0xFF111827), accent: Color(0xFF0F172A), muted: Color(0xFF64748B), tableHead: Color(0xFF0F172A), tableInk: Colors.white, band: Color(0xFFF1F5F9), rule: Color(0xFF0F172A), serif: false, uppercaseTitle: true, zebra: true),
  DevisDocStyle(id: 'executif', nom: 'Exécutif', description: 'En-tête sombre, corps aéré', layout: DevisLayout.colonne, page: Color(0xFFF8F5F0), ink: Color(0xFF1C1917), accent: Color(0xFF7C2D12), muted: Color(0xFF78716C), tableHead: Color(0xFF7C2D12), tableInk: Colors.white, band: Color(0xFFFFF7ED), rule: Color(0xFF7C2D12), serif: true, uppercaseTitle: false, zebra: false),
  DevisDocStyle(id: 'moderne', nom: 'Moderne', description: 'Accent rose JBF, grille nette', layout: DevisLayout.bandeau, page: Color(0xFFFFFFFF), ink: Color(0xFF0C0C0E), accent: Color(0xFFE6007E), muted: Color(0xFF6B7280), tableHead: Color(0xFFE6007E), tableInk: Colors.white, band: Color(0xFFFFF0F7), rule: Color(0xFFE6007E), serif: false, uppercaseTitle: false, zebra: true),
  DevisDocStyle(id: 'minimal', nom: 'Minimal', description: 'Beaucoup de blanc, filet fin', layout: DevisLayout.ligne, page: Color(0xFFFFFFFF), ink: Color(0xFF111827), accent: Color(0xFF111827), muted: Color(0xFF9CA3AF), tableHead: Color(0xFFFFFFFF), tableInk: Color(0xFF111827), band: Color(0xFFFFFFFF), rule: Color(0xFF111827), serif: false, uppercaseTitle: false, zebra: false),
  DevisDocStyle(id: 'corporate', nom: 'Corporate', description: 'Deux colonnes et bande latérale', layout: DevisLayout.colonne, page: Color(0xFFF4F7FB), ink: Color(0xFF0F2744), accent: Color(0xFF0F2744), muted: Color(0xFF5B6B7C), tableHead: Color(0xFF0F2744), tableInk: Colors.white, band: Color(0xFFE8EEF5), rule: Color(0xFF0F2744), serif: false, uppercaseTitle: true, zebra: true),
  DevisDocStyle(id: 'elegant', nom: 'Élégant', description: 'Serif, ivoire, filet double', layout: DevisLayout.lettre, page: Color(0xFFFFFBF5), ink: Color(0xFF3F2E22), accent: Color(0xFF8A6A3B), muted: Color(0xFF8C7B6B), tableHead: Color(0xFF8A6A3B), tableInk: Colors.white, band: Color(0xFFF8F1E7), rule: Color(0xFF8A6A3B), serif: true, uppercaseTitle: true, zebra: false),
  DevisDocStyle(id: 'formel', nom: 'Formel', description: 'Cadre complet, comme une lettre officielle', layout: DevisLayout.encadre, page: Color(0xFFFFFFFF), ink: Color(0xFF1A1A1A), accent: Color(0xFF1A1A1A), muted: Color(0xFF4B5563), tableHead: Color(0xFF1A1A1A), tableInk: Colors.white, band: Color(0xFFF3F4F6), rule: Color(0xFF1A1A1A), serif: true, uppercaseTitle: true, zebra: false),
  DevisDocStyle(id: 'lettre', nom: 'Lettre commerciale', description: 'Adresse à gauche, références à droite', layout: DevisLayout.lettre, page: Color(0xFFFFFFFF), ink: Color(0xFF1F2937), accent: Color(0xFF1D4ED8), muted: Color(0xFF6B7280), tableHead: Color(0xFFEFF6FF), tableInk: Color(0xFF1E3A8A), band: Color(0xFFF8FAFC), rule: Color(0xFF1D4ED8), serif: false, uppercaseTitle: false, zebra: false),
  DevisDocStyle(id: 'rapport', nom: 'Rapport', description: 'Titre de section et tableau zébré', layout: DevisLayout.rapport, page: Color(0xFFFFFFFF), ink: Color(0xFF0F172A), accent: Color(0xFF0369A1), muted: Color(0xFF64748B), tableHead: Color(0xFF0369A1), tableInk: Colors.white, band: Color(0xFFF0F9FF), rule: Color(0xFF0369A1), serif: false, uppercaseTitle: true, zebra: true),
  DevisDocStyle(id: 'ingenierie', nom: 'Ingénierie', description: 'Grille technique, repères en capitales', layout: DevisLayout.rapport, page: Color(0xFFF7F7F5), ink: Color(0xFF1C1917), accent: Color(0xFF44403C), muted: Color(0xFF78716C), tableHead: Color(0xFF292524), tableInk: Colors.white, band: Color(0xFFE7E5E4), rule: Color(0xFF44403C), serif: false, uppercaseTitle: true, zebra: true),
  DevisDocStyle(id: 'chantier', nom: 'Chantier', description: 'Bandeau large, contrastes francs', layout: DevisLayout.bandeau, page: Color(0xFFFFFDF8), ink: Color(0xFF1C1917), accent: Color(0xFFB45309), muted: Color(0xFF78716C), tableHead: Color(0xFFB45309), tableInk: Colors.white, band: Color(0xFFFFFBEB), rule: Color(0xFFB45309), serif: false, uppercaseTitle: true, zebra: false),
  DevisDocStyle(id: 'finance', nom: 'Finance', description: 'Colonnes de montants mises en avant', layout: DevisLayout.colonne, page: Color(0xFFFFFFFF), ink: Color(0xFF052E16), accent: Color(0xFF047857), muted: Color(0xFF4B5563), tableHead: Color(0xFF047857), tableInk: Colors.white, band: Color(0xFFECFDF5), rule: Color(0xFF047857), serif: false, uppercaseTitle: false, zebra: true),
  DevisDocStyle(id: 'contraste', nom: 'Contraste', description: 'Page sombre, texte clair', layout: DevisLayout.bandeau, page: Color(0xFF111827), ink: Color(0xFFF9FAFB), accent: Color(0xFFF59E0B), muted: Color(0xFFD1D5DB), tableHead: Color(0xFFF59E0B), tableInk: Color(0xFF111827), band: Color(0xFF1F2937), rule: Color(0xFFF59E0B), serif: false, uppercaseTitle: true, zebra: true),
  DevisDocStyle(id: 'encadre', nom: 'Encadré', description: 'Double cadre autour du document', layout: DevisLayout.encadre, page: Color(0xFFFFFBF7), ink: Color(0xFF3F2A1D), accent: Color(0xFF9A3412), muted: Color(0xFF78716C), tableHead: Color(0xFF9A3412), tableInk: Colors.white, band: Color(0xFFFFF7ED), rule: Color(0xFF9A3412), serif: true, uppercaseTitle: true, zebra: false),
  DevisDocStyle(id: 'bandeau', nom: 'Bandeau', description: 'Grand titre sur fond accentué', layout: DevisLayout.bandeau, page: Color(0xFFFFFFFF), ink: Color(0xFF172033), accent: Color(0xFF312E81), muted: Color(0xFF6B7280), tableHead: Color(0xFF312E81), tableInk: Colors.white, band: Color(0xFFEEF2FF), rule: Color(0xFF312E81), serif: false, uppercaseTitle: true, zebra: false),
  DevisDocStyle(id: 'ligne_fine', nom: 'Ligne fine', description: 'Séparateurs horizontaux seulement', layout: DevisLayout.ligne, page: Color(0xFFFFFFFF), ink: Color(0xFF1F2937), accent: Color(0xFFBE123C), muted: Color(0xFF6B7280), tableHead: Color(0xFFFFFFFF), tableInk: Color(0xFFBE123C), band: Color(0xFFFFF1F2), rule: Color(0xFFBE123C), serif: false, uppercaseTitle: false, zebra: false),
  DevisDocStyle(id: 'anthracite', nom: 'Anthracite', description: 'Gris profond, peu de couleur', layout: DevisLayout.rapport, page: Color(0xFFF3F4F6), ink: Color(0xFF111827), accent: Color(0xFF374151), muted: Color(0xFF6B7280), tableHead: Color(0xFF374151), tableInk: Colors.white, band: Color(0xFFE5E7EB), rule: Color(0xFF374151), serif: false, uppercaseTitle: true, zebra: true),
  DevisDocStyle(id: 'marine', nom: 'Marine', description: 'Bleu nuit et filets blancs', layout: DevisLayout.colonne, page: Color(0xFFF5F9FC), ink: Color(0xFF082F49), accent: Color(0xFF0C4A6E), muted: Color(0xFF64748B), tableHead: Color(0xFF0C4A6E), tableInk: Colors.white, band: Color(0xFFE0F2FE), rule: Color(0xFF0C4A6E), serif: true, uppercaseTitle: false, zebra: true),
  DevisDocStyle(id: 'ivoire', nom: 'Ivoire', description: 'Papier chaud, titres serif', layout: DevisLayout.lettre, page: Color(0xFFFFF8EE), ink: Color(0xFF3B2F2F), accent: Color(0xFF92400E), muted: Color(0xFF8A7560), tableHead: Color(0xFF92400E), tableInk: Color(0xFFFFF8EE), band: Color(0xFFFFF1DE), rule: Color(0xFF92400E), serif: true, uppercaseTitle: false, zebra: false),
  DevisDocStyle(id: 'signature', nom: 'Signature', description: 'Bloc de signature en bas de page', layout: DevisLayout.signature, page: Color(0xFFFFFFFF), ink: Color(0xFF1F2937), accent: Color(0xFFE6007E), muted: Color(0xFF6B7280), tableHead: Color(0xFF111827), tableInk: Colors.white, band: Color(0xFFF9FAFB), rule: Color(0xFFE6007E), serif: false, uppercaseTitle: false, zebra: false),
];

DevisDocStyle devisStyleById(String? id) {
  return devisDocStyles.firstWhere((style) => style.id == id, orElse: () => devisDocStyles.first);
}
