import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class CallRepository {
  CallRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Stream<QuerySnapshot<Map<String, dynamic>>> watchCallsFor(String uid) {
    return _firestore
        .collection('calls')
        .where('calleeUid', isEqualTo: uid)
        .snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchCall(String callId) {
    return _firestore.collection('calls').doc(callId).snapshots();
  }

  Future<Map<String, dynamic>> getCall(String callId) async {
    final snapshot = await _firestore.collection('calls').doc(callId).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) {
      throw StateError('This call no longer exists.');
    }
    return data;
  }

  Future<String> createOutgoingCall({
    required String conversationId,
    required String callerUid,
    required String calleeUid,
    required String mediaType,
    required String offerSdp,
    required String offerType,
  }) async {
    if (callerUid == calleeUid || !{'audio', 'video'}.contains(mediaType)) {
      throw ArgumentError('The call participants or media type are invalid.');
    }
    final call = await _firestore.collection('calls').add({
      'conversationId': conversationId,
      'callerUid': callerUid,
      'calleeUid': calleeUid,
      'mediaType': mediaType,
      'status': 'ringing',
      'offerSdp': offerSdp,
      'offerType': offerType,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return call.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchCandidates(String callId) {
    return _firestore
        .collection('calls')
        .doc(callId)
        .collection('candidates')
        .snapshots();
  }

  Future<void> addCandidate({
    required String callId,
    required String senderUid,
    required RTCIceCandidate candidate,
  }) async {
    final value = candidate.candidate;
    if (value == null || value.isEmpty) return;
    await _firestore
        .collection('calls')
        .doc(callId)
        .collection('candidates')
        .add({
          'senderUid': senderUid,
          'candidate': value,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        });
  }

  Future<void> answerCall({
    required String callId,
    required String answerSdp,
    required String answerType,
  }) async {
    await _firestore.collection('calls').doc(callId).update({
      'answerSdp': answerSdp,
      'answerType': answerType,
      'status': 'active',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> finishCall({
    required String callId,
    required String status,
  }) async {
    if (status != 'ended' && status != 'declined') {
      throw ArgumentError('Call status must be ended or declined.');
    }
    final call = _firestore.collection('calls').doc(callId);
    await call.update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final candidates = await call.collection('candidates').get();
    for (var start = 0; start < candidates.docs.length; start += 450) {
      final batch = _firestore.batch();
      for (final document in candidates.docs.skip(start).take(450)) {
        batch.delete(document.reference);
      }
      await batch.commit();
    }
    await call.delete();
  }
}
