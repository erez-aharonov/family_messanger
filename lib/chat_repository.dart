import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

class ChatRepository {
  ChatRepository({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  static String conversationIdFor(String firstUid, String secondUid) {
    if (firstUid.isEmpty || secondUid.isEmpty || firstUid == secondUid) {
      throw ArgumentError('A conversation requires two different user IDs.');
    }
    final members = [firstUid, secondUid]..sort();
    return '${members[0]}~${members[1]}';
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchConversations(String uid) {
    return _firestore
        .collection('conversations')
        .where('members', arrayContains: uid)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMessages(
    String conversationId,
  ) {
    return _firestore
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .orderBy('createdAt')
        .snapshots();
  }

  Future<String> ensureConversation({
    required String currentUid,
    required String otherUid,
  }) async {
    final members = [currentUid, otherUid]..sort();
    final conversationId = conversationIdFor(currentUid, otherUid);
    final conversation = _firestore
        .collection('conversations')
        .doc(conversationId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(conversation);
      if (snapshot.exists) {
        final storedMembers = snapshot.data()?['members'];
        if (storedMembers is! List ||
            storedMembers.length != 2 ||
            storedMembers[0] != members[0] ||
            storedMembers[1] != members[1]) {
          throw StateError('This conversation has invalid participants.');
        }
        return;
      }

      transaction.set(conversation, {
        'members': members,
        'createdBy': currentUid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': '',
        'lastMessageSender': currentUid,
      });
    });

    return conversationId;
  }

  Future<void> sendTextMessage({
    required String conversationId,
    required String senderUid,
    required String text,
  }) async {
    final message = text.trim();
    if (message.isEmpty || message.length > 4000) {
      throw ArgumentError('Messages must contain 1 to 4,000 characters.');
    }

    final conversation = _firestore
        .collection('conversations')
        .doc(conversationId);
    final batch = _firestore.batch();
    batch.set(conversation.collection('messages').doc(), {
      'senderId': senderUid,
      'type': 'text',
      'text': message,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(conversation, {
      'lastMessage': message,
      'lastMessageSender': senderUid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> sendImageMessage({
    required String conversationId,
    required String senderUid,
    required XFile image,
  }) async {
    final bytes = await image.readAsBytes();
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      throw ArgumentError('Images must be smaller than 10 MB.');
    }

    final contentType = _imageContentType(image);
    final conversation = _firestore
        .collection('conversations')
        .doc(conversationId);
    final message = conversation.collection('messages').doc();
    final imagePath = 'conversations/$conversationId/${message.id}';
    final imageRef = _storage.ref(imagePath);
    await imageRef.putData(
      bytes,
      SettableMetadata(contentType: contentType),
    );

    final batch = _firestore.batch();
    batch.set(message, {
      'senderId': senderUid,
      'type': 'image',
      'imagePath': imagePath,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(conversation, {
      'lastMessage': 'Photo',
      'lastMessageSender': senderUid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    try {
      await batch.commit();
    } catch (error) {
      try {
        await imageRef.delete();
      } catch (cleanupError) {
        throw StateError(
          'Could not save the photo message ($error), and its uploaded file '
          'could not be cleaned up ($cleanupError).',
        );
      }
      rethrow;
    }
  }

  String _imageContentType(XFile image) {
    final suppliedType = image.mimeType;
    if (suppliedType != null &&
        {'image/jpeg', 'image/png', 'image/webp'}.contains(suppliedType)) {
      return suppliedType;
    }

    final extension = image.name.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw ArgumentError('Choose a JPEG, PNG, or WebP image.'),
    };
  }
}
