import '../../../../core/services/api_client.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/repositories/chat_repository.dart';

class ChatRepositoryImpl implements ChatRepository {
  ChatRepositoryImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Stream<List<ChatMessage>> watchMessages(String matchId) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }

  @override
  Future<void> sendMessage({
    required String matchId,
    required String senderId,
    required String text,
  }) {
    throw UnimplementedError('Pending backend integration: $_apiClient');
  }
}
