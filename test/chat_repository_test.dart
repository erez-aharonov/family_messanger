import 'package:family_messenger/chat_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('conversation ID is stable regardless of participant order', () {
    expect(ChatRepository.conversationIdFor('alice', 'bob'), 'alice~bob');
    expect(ChatRepository.conversationIdFor('bob', 'alice'), 'alice~bob');
  });

  test('conversation ID requires two different non-empty users', () {
    expect(
      () => ChatRepository.conversationIdFor('', 'bob'),
      throwsArgumentError,
    );
    expect(
      () => ChatRepository.conversationIdFor('alice', 'alice'),
      throwsArgumentError,
    );
  });
}
