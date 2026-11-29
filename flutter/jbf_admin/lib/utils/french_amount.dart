/// Mention d'arrêté en lettres (français), à partir d'un montant réellement stocké.
class FrenchAmount {
  static const _unites = [
    '', 'un', 'deux', 'trois', 'quatre', 'cinq', 'six', 'sept', 'huit', 'neuf',
    'dix', 'onze', 'douze', 'treize', 'quatorze', 'quinze', 'seize'
  ];
  static const _dizaines = [
    '', '', 'vingt', 'trente', 'quarante', 'cinquante', 'soixante', 'soixante', 'quatre-vingt', 'quatre-vingt'
  ];

  static String letters(num value, String devise) {
    final dev = devise.trim().isEmpty ? 'USD' : devise.trim().toUpperCase();
    final signe = value < 0 ? 'moins ' : '';
    final abs = value.abs();
    final entier = abs.floor();
    final cents = ((abs - entier) * 100).round();
    final unite = _deviseUnite(dev, entier);
    final sub = _deviseSub(dev);
    final left = '$signe${_troisGroupes(entier)} $unite';
    if (cents == 0) return left.trim();
    return '${left.trim()} et ${_troisGroupes(cents)} $sub';
  }

  static String _deviseUnite(String d, int n) {
    switch (d) {
      case 'CDF':
      case 'FC':
        return n <= 1 ? 'franc congolais' : 'francs congolais';
      case 'EUR':
        return n <= 1 ? 'euro' : 'euros';
      default:
        return n <= 1 ? 'dollar américain' : 'dollars américains';
    }
  }

  static String _deviseSub(String d) {
    if (d == 'CDF' || d == 'FC' || d == 'EUR') return 'centimes';
    return 'cents';
  }

  static String _troisGroupes(int n) {
    if (n == 0) return 'zéro';
    if (n < 0) return _troisGroupes(-n);
    final milliards = n ~/ 1000000000;
    final millions = (n % 1000000000) ~/ 1000000;
    final milliers = (n % 1000000) ~/ 1000;
    final reste = n % 1000;
    final parts = <String>[];
    if (milliards > 0) {
      parts.add(milliards == 1 ? 'un milliard' : '${_centaines(milliards)} milliards');
    }
    if (millions > 0) {
      parts.add(millions == 1 ? 'un million' : '${_centaines(millions)} millions');
    }
    if (milliers > 0) {
      parts.add(milliers == 1 ? 'mille' : '${_centaines(milliers)} mille');
    }
    if (reste > 0) parts.add(_centaines(reste));
    return parts.join(' ');
  }

  static String _centaines(int n) {
    if (n < 17) return _unites[n];
    if (n < 20) return 'dix-${_unites[n - 10]}';
    if (n < 100) return _dizaine(n);
    final c = n ~/ 100;
    final r = n % 100;
    final head = c == 1 ? 'cent' : '${_unites[c]} cent${r == 0 ? 's' : ''}';
    if (r == 0) return head;
    return '$head ${_dizaine(r)}';
  }

  static String _dizaine(int n) {
    if (n < 17) return _unites[n];
    if (n < 20) return 'dix-${_unites[n - 10]}';
    final d = n ~/ 10;
    final u = n % 10;
    if (d == 7 || d == 9) {
      final base = d == 7 ? 'soixante' : 'quatre-vingt';
      return u == 0 ? (d == 7 ? 'soixante-dix' : 'quatre-vingt-dix') : '$base-${_dizaine(10 + u)}';
    }
    if (u == 0) return d == 8 ? 'quatre-vingts' : _dizaines[d];
    final liaison = (u == 1 && d != 8) ? ' et ' : '-';
    return '${_dizaines[d]}$liaison${_unites[u]}';
  }
}
