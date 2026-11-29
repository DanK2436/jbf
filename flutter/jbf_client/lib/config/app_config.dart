import 'package:flutter/material.dart';

class AppConfig {
  static const String appName = 'JBF Service Client';
  static const String appSubtitle = 'Espace Partenaire & Suivi des Chantiers (RDC)';
  static const String version = '2.0.0';

  // Base API & Supabase
  // Pas d'URL de backend production inventée : les actions passent par Supabase REST.
  // Laissé uniquement comme constante documentaire ; ne plus l'appeler depuis les écrans.
  // Inutilisé : pas d'API locale de production. Les appels data passent par Supabase REST.
  static const String apiBaseUrl = '';
  static const String fallbackApiUrl = '';
  static const String supabaseUrl = 'https://dvzwqxcaiagczyonrhsg.supabase.co';

  /// Backend OTP (Brevo puis Resend). Surcharge : --dart-define=OTP_API_BASE_URL=https://...
  static const String otpApiBaseUrl = String.fromEnvironment(
    'OTP_API_BASE_URL',
    defaultValue: 'https://jbf-service.com',
  );

  static String get otpApiOrigin {
    var raw = otpApiBaseUrl.trim();
    if (raw.isEmpty) raw = 'https://jbf-service.com';
    if (raw.endsWith('/')) raw = raw.substring(0, raw.length - 1);
    if (raw.endsWith('/api')) raw = raw.substring(0, raw.length - 4);
    return raw;
  }

  static Uri otpApiUri(String path) {
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$otpApiOrigin/api$p');
  }
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2endxeGNhaWFnY3p5b25yaHNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODEzNzIsImV4cCI6MjEwNTE1NzM3Mn0.uam5Z-d6SWS9-4Ly9f0ircJPryFJwOXbNp9_alHHl-o';

  // WhatsApp Support contacts
  static const String whatsappPrimary = '+243970349724';
  static const String whatsappSecondary = '+243822357053';
  static const String supportEmail = 'contact@jbf-service.com';
  static const String headquarters = 'Lubumbashi, Haut-Katanga, RDC (Agrément ARSP)';

  // Brand Palette
  static const Color brandPink = Color(0xFFE6007E);
  static const Color brandPinkDark = Color(0xFFC4006B);
  static const Color brandPinkLight = Color(0xFFFF2E99);
  static const Color brandPinkTint = Color(0xFFFFF0F7);
  static const Color grayBase = Color(0xFFAAAAAA);
  static const Color grayDark = Color(0xFF404048);
  static const Color whiteSurface = Color(0xFFFFFFFF);
  static const Color blackText = Color(0xFF0C0C0E);
  static const Color whatsappGreen = Color(0xFF25D366);
  static const Color whatsappHover = Color(0xFF1EBE5D);
  static const Color successGreen = Color(0xFF047857);
  static const Color warningOrange = Color(0xFFB45309);
  static const Color dangerRed = Color(0xFFDC2626);
}
