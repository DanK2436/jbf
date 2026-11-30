import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class MateriauItem {
  final String id;
  final String designation;
  final String unite; // kg, mètre, sac, pièce, litre, tonne
  final double prixUnitaire;
  final String categorie;

  MateriauItem({
    required this.id,
    required this.designation,
    required this.unite,
    required this.prixUnitaire,
    this.categorie = 'Général',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'designation': designation,
        'unite': unite,
        'prix_unitaire': prixUnitaire,
        'categorie': categorie,
      };

  factory MateriauItem.fromJson(Map<String, dynamic> json) => MateriauItem(
        id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
        designation: json['designation'] ?? '',
        unite: json['unite'] ?? 'pièce',
        prixUnitaire: (json['prix_unitaire'] as num?)?.toDouble() ?? 0.0,
        categorie: json['categorie'] ?? 'Général',
      );
}

class MateriauxLocalService {
  final String ownerId;

  MateriauxLocalService(this.ownerId);

  String get _storageKey {
    final owner = ownerId.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9@._-]'), '_');
    return 'jbf_membre_materiaux_${owner.isEmpty ? 'compte' : owner}';
  }

  Future<List<MateriauItem>> getMateriaux() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_storageKey);
      if (jsonStr == null || jsonStr.isEmpty) {
        return [];
      }
      final List list = jsonDecode(jsonStr);
      return list.map((e) => MateriauItem.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMateriaux(List<MateriauItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, jsonStr);
  }

  Future<void> addMateriau(MateriauItem item) async {
    final list = await getMateriaux();
    list.add(item);
    await saveMateriaux(list);
  }

  Future<void> updateMateriau(MateriauItem item) async {
    final list = await getMateriaux();
    final idx = list.indexWhere((x) => x.id == item.id);
    if (idx != -1) {
      list[idx] = item;
      await saveMateriaux(list);
    }
  }

  Future<void> deleteMateriau(String id) async {
    final list = await getMateriaux();
    list.removeWhere((item) => item.id == id);
    await saveMateriaux(list);
  }
}
