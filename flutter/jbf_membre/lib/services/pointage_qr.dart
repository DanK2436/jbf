import 'dart:math';

class PointageQr {
  static const prefix = 'JBFPOINT1';
  static const lifetime = Duration(seconds: 45);

  static String payload(String token) => '$prefix:$token';

  static String? tokenFrom(String raw) {
    final text = raw.trim();
    final marker = '$prefix:';
    if (!text.startsWith(marker)) return null;
    final token = text.substring(marker.length).trim();
    if (token.length < 12) return null;
    return token;
  }

  static String mint() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}

class PointageScanResult {
  final bool ok;
  final String message;

  const PointageScanResult(this.ok, this.message);
}
