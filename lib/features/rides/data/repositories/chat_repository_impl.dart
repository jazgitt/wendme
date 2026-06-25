import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/api_client.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/repositories/chat_repository.dart';

/// See supabase/migrations/0001_init_schema.sql for the `chat_messages`
/// schema and RLS ("select/send chat for own matches"), and docs/specs.md
/// §7 for the in-app chat this backs.
class ChatRepositoryImpl implements ChatRepository {
  ChatRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;
  SupabaseClient get _db => _apiClient.supabase;

  @override
  Stream<List<ChatMessage>> watchMessages(String matchId) {
    // Same change-signal-then-refetch pattern as RideRepositoryImpl.watchRide
    // (lib/features/rides/data/repositories/ride_repository_impl.dart):
    // `.stream()` only supports plain column selects on the base table
    // (which is all chat_messages needs here, no joins/computed columns),
    // ordered client-side after each refetch.
    return _db
        .from('chat_messages')
        .stream(primaryKey: ['id'])
        .eq('match_id', matchId)
        .map((rows) {
          final messages = rows.map(_messageFromRow).toList()
            ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
          return messages;
        });
  }

  @override
  Future<void> sendMessage({
    required String matchId,
    required String senderId,
    required String text,
  }) async {
    await _db.from('chat_messages').insert({
      'match_id': matchId,
      'sender_id': senderId,
      'text': text,
    });
  }

  static ChatMessage _messageFromRow(Map<String, dynamic> row) {
    return ChatMessage(
      id: row['id'] as String,
      matchId: row['match_id'] as String,
      senderId: row['sender_id'] as String,
      text: row['text'] as String,
      sentAt: DateTime.parse(row['sent_at'] as String),
    );
  }
}
