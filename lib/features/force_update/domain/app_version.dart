/// Compara versões no formato 1.0.0. Ignora o número depois do +.
int compareAppVersions(String installed, String minimum) {
  final left = _parts(installed);
  final right = _parts(minimum);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final a = i < left.length ? left[i] : 0;
    final b = i < right.length ? right[i] : 0;
    if (a != b) return a.compareTo(b);
  }
  return 0;
}

bool isBelowMinimumVersion(String installed, String minimum) {
  return compareAppVersions(installed, minimum) < 0;
}

List<int> _parts(String raw) {
  final core = raw.trim().split('+').first;
  if (core.isEmpty) return const [0];
  return [
    for (final piece in core.split('.'))
      int.tryParse(piece.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
  ];
}
