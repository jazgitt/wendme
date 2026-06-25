/// Up to two initials from a display name, falling back to `'?'` for an
/// empty/null name. Shared by avatar widgets across features.
String initialsFor(String? name) {
  final trimmed = name?.trim() ?? '';
  if (trimmed.isEmpty) return '?';
  return trimmed
      .split(' ')
      .map((part) => part.isNotEmpty ? part[0] : '')
      .take(2)
      .join();
}
