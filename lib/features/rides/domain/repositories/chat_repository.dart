import '../entities/chat_message.dart';

/// In-app chat scoped to a confirmed match. See docs/specs.md §7.
abstract class ChatRepository {
  Stream<List<ChatMessage>> watchMessages(String matchId);

  Future<void> sendMessage({
    required String matchId,
    required String senderId,
    required String text,
  });
}
