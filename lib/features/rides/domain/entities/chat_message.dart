class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.matchId,
    required this.senderId,
    required this.text,
    required this.sentAt,
  });

  final String id;
  final String matchId;
  final String senderId;
  final String text;
  final DateTime sentAt;
}
