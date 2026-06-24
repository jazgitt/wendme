class Organization {
  const Organization({
    required this.id,
    required this.name,
    required this.domain,
    required this.memberCount,
    required this.createdAt,
  });

  final String id;
  final String name;

  /// Verified email domain, e.g. "northwind.co".
  final String domain;
  final int memberCount;
  final DateTime createdAt;
}
