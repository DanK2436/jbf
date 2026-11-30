import 'dart:math';

class PointageQr {
  static const prefix = 'JBFPOINT1';
  static const lifetime = Duration(seconds: 45);

  static String payload(String token) => '$prefix:$token';

  static String mint() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}

class PresenceQr {
  final String payload;
  final int secondsLeft;

  const PresenceQr({required this.payload, required this.secondsLeft});
}
