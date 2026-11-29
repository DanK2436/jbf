import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/auth_service.dart';
import 'attachment_open_platform.dart';

class AttachmentOpener {
  static bool isPlaceholder(String raw) {
    final v = raw.trim().toLowerCase();
    if (v.isEmpty) return true;
    return v == 'cv-televerse-jbf.pdf' ||
        v == 'cv.pdf' ||
        v == 'none' ||
        v == 'null' ||
        v == 'undefined';
  }

  static List<Map<String, String>> collectFromCandidature(Map<String, dynamic> c) {
    final items = <Map<String, String>>[];
    final cv = (c['cv_url'] ?? '').toString().trim();
    if (!isPlaceholder(cv)) {
      items.add({'label': 'CV', 'value': cv});
    }
    final lettre = (c['lettre_motivation_url'] ?? '').toString().trim();
    if (!isPlaceholder(lettre)) {
      items.add({'label': 'Lettre de motivation', 'value': lettre});
    }
    final extra = c['diplomes_attestations_urls'];
    if (extra is List) {
      for (final e in extra) {
        if (e is Map) {
          final val = (e['url'] ?? e['path'] ?? e['data'] ?? e['valeur'] ?? '').toString().trim();
          final nom = (e['nom'] ?? e['name'] ?? e['label'] ?? 'Justificatif').toString();
          if (!isPlaceholder(val)) items.add({'label': nom, 'value': val});
        } else {
          final val = e.toString().trim();
          if (!isPlaceholder(val)) items.add({'label': 'Justificatif', 'value': val});
        }
      }
    } else if (extra is String && extra.trim().isNotEmpty && extra.trim() != '[]') {
      try {
        final decoded = jsonDecode(extra);
        if (decoded is List) {
          final clone = Map<String, dynamic>.from(c);
          clone['diplomes_attestations_urls'] = decoded;
          items.addAll(collectFromCandidature(clone).where((it) => it['label'] != 'CV' && it['label'] != 'Lettre de motivation'));
        }
      } catch (_) {
        if (!isPlaceholder(extra)) items.add({'label': 'Justificatif', 'value': extra.trim()});
      }
    }
    return items;
  }

  static Future<void> open(BuildContext context, String raw, {String label = 'Document'}) async {
    final value = raw.trim();
    if (isPlaceholder(value)) {
      _toast(context, 'Aucune pièce jointe n\'est disponible pour ce dossier.', error: true);
      return;
    }

    if (value.startsWith('data:')) {
      final opened = await _openDataUrl(context, value, label);
      if (!opened && context.mounted) {
        _toast(context, 'Le document encodé n\'a pas pu être ouvert.', error: true);
      }
      return;
    }

    final signed = await resolveReachableUrl(value);
    if (signed == null || signed.isEmpty) {
      if (context.mounted) {
        _toast(context, 'Impossible d\'obtenir une adresse ouvrable pour « $label ».', error: true);
      }
      return;
    }

    try {
      final ok = await launchUrl(Uri.parse(signed), mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        _toast(context, 'Le document « $label » n\'a pas pu être ouvert.', error: true);
      }
    } catch (_) {
      if (context.mounted) {
        _toast(context, 'Le document « $label » n\'a pas pu être ouvert.', error: true);
      }
    }
  }

  static Future<String?> resolveReachableUrl(String raw) async {
    final value = raw.trim();
    if (value.startsWith('data:')) return null;
    final ref = _parseStorageRef(value);
    if (ref != null) {
      final signed = await _sign(ref[0], ref[1]);
      if (signed != null && signed.isNotEmpty) return signed;
      return '${AppConfig.supabaseUrl}/storage/v1/object/public/${ref[0]}/${ref[1]}';
    }
    if (value.startsWith('http://') || value.startsWith('https://')) return value;
    return null;
  }

  static List<String>? _parseStorageRef(String raw) {
    var v = raw.trim();
    v = v.replaceFirst(RegExp(r'^storage://'), '');
    final publicRe = RegExp(r'/storage/v1/object/(?:public|sign|authenticated)/([^/]+)/([^?]+)');
    final m = publicRe.firstMatch(v);
    if (m != null) return [m.group(1)!, Uri.decodeComponent(m.group(2)!)];
    if (v.startsWith('candidatures/')) {
      return ['candidatures', v.substring('candidatures/'.length)];
    }
    if (v.startsWith('documents/')) {
      return ['documents', v.substring('documents/'.length)];
    }
    if (!v.contains('://') && v.contains('/')) {
      return ['candidatures', v];
    }
    return null;
  }

  static Future<String?> _sign(String bucket, String path) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.supabaseUrl}/storage/v1/object/sign/$bucket/$path'),
            headers: AuthService.restHeaders(),
            body: jsonEncode({'expiresIn': 3600}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final map = jsonDecode(res.body);
      if (map is! Map) return null;
      final signed = (map['signedURL'] ?? map['signedUrl'] ?? '').toString();
      if (signed.isEmpty) return null;
      if (signed.startsWith('http://') || signed.startsWith('https://')) return signed;
      final suffix = signed.startsWith('/') ? signed : '/$signed';
      if (suffix.contains('/storage/v1')) {
        return '${AppConfig.supabaseUrl}$suffix'.replaceFirst(
          RegExp(r'https://[^/]+/https://'),
          'https://',
        );
      }
      return '${AppConfig.supabaseUrl}/storage/v1$suffix';
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _openDataUrl(BuildContext context, String dataUrl, String label) async {
    final comma = dataUrl.indexOf(',');
    if (comma < 5) return false;
    final header = dataUrl.substring(5, comma); // after "data:"
    final payload = dataUrl.substring(comma + 1);
    final mime = header.split(';').first;
    late Uint8List bytes;
    try {
      bytes = base64Decode(payload);
    } catch (_) {
      return false;
    }
    if (mime.startsWith('image/') && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800, maxHeight: 800),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                Flexible(child: InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain))),
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')),
              ],
            ),
          ),
        ),
      );
      return true;
    }
    final filename = _filenameFor(label, mime);
    final opened = await openAttachmentBytes(bytes: bytes, filename: filename, mime: mime);
    if (opened) return true;
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(label),
          content: const Text(
            'Ce document est stocké en pièce encodée et n\'a pas pu s\'ouvrir automatiquement dans un lecteur externe.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')),
          ],
        ),
      );
    }
    return false;
  }

  static String _filenameFor(String label, String mime) {
    final base = label.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (mime.contains('pdf')) return '$base.pdf';
    if (mime.contains('png')) return '$base.png';
    if (mime.contains('jpeg') || mime.contains('jpg')) return '$base.jpg';
    if (mime.contains('word')) return '$base.docx';
    return '$base.bin';
  }

  static void _toast(BuildContext context, String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? const Color(0xFFB91C1C) : null,
      ),
    );
  }
}
