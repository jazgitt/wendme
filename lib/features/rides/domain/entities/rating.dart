class Rating {
  const Rating({
    required this.id,
    required this.matchId,
    required this.raterId,
    required this.rateeId,
    required this.stars,
    required this.createdAt,
    this.note,
  });

  final String id;
  final String matchId;
  final String raterId;
  final String rateeId;

  /// 1-5.
  final int stars;
  final String? note;
  final DateTime createdAt;
}
