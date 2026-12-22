const unspecifiedTime = 'Tiempo no especificado';

/// Devuelve el tiempo limpio, o null si está vacío o la IA respondió
/// con un relleno del tipo "No especificado" o "Cantidad no especificada".
String? cleanPrepTime(String? raw) {
  final text = raw?.trim() ?? '';
  final lower = text.toLowerCase();
  if (text.isEmpty || lower == 'null' || lower == 'n/a' || lower.contains('no especificad')) {
    return null;
  }
  return text;
}

const _accents = {
  'á': 'a', 'à': 'a', 'ä': 'a', 'â': 'a',
  'é': 'e', 'è': 'e', 'ë': 'e', 'ê': 'e',
  'í': 'i', 'ì': 'i', 'ï': 'i', 'î': 'i',
  'ó': 'o', 'ò': 'o', 'ö': 'o', 'ô': 'o',
  'ú': 'u', 'ù': 'u', 'ü': 'u', 'û': 'u',
  'ñ': 'n', 'ç': 'c',
};

/// Minúsculas y sin acentos, para buscar "salmon" y encontrar "Salmón".
String normalizeForSearch(String text) =>
    text.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// Todas las palabras buscadas deben aparecer en el título o en los ingredientes.
bool matchesRecipeSearch(String query, String title, Iterable<String> ingredients) {
  final haystack = normalizeForSearch([title, ...ingredients].join('\n'));
  return normalizeForSearch(query)
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .every(haystack.contains);
}
