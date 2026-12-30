import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import 'call_repository.dart';

class WebRtcCallScreen extends StatefulWidget {
  const WebRtcCallScreen({
    required this.repository,
    required this.currentUid,
    required this.otherUid,
    required this.otherName,
    required this.mediaType,
    required this.isCaller,
    this.callId,
    this.conversationId,
    super.key,
  });

  final CallRepository repository;
  final String currentUid;
  final String otherUid;
  final String otherName;
  final String mediaType;
  final bool isCaller;
  final String? callId;
  final String? conversationId;

  @override
  State<WebRtcCallScreen> createState() => _WebRtcCallScreenState();
}

class _WebRtcCallScreenState extends State<WebRtcCallScreen> {
  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  final _pendingLocalCandidates = <RTCIceCandidate>[];
  final _pendingRemoteCandidates = <RTCIceCandidate>[];
  final _receivedCandidateIds = <String>{};

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  StreamSubscription? _callSubscription;
  StreamSubscription? _candidateSubscription;
  Timer? _ringTimeout;
  String? _callId;
  String? _error;
  String _status = 'Preparing call';
  bool _renderersInitialized = false;
  bool _remoteDescriptionSet = false;
  bool _settingRemoteAnswer = false;
  bool _microphoneEnabled = true;
  bool _cameraEnabled = true;
  bool _closing = false;
  bool _resourcesReleased = false;

  @override
  void initState() {
    super.initState();
    _callId = widget.callId;
    unawaited(_startCall());
  }

  @override
  void dispose() {
    _closing = true;
    unawaited(_releaseResources());
    super.dispose();
  }

  Future<void> _startCall() async {
    try {
      final microphone = await Permission.microphone.request();
      if (!microphone.isGranted) {
        throw StateError('Microphone permission is required for calls.');
      }
      if (widget.mediaType == 'video') {
        final camera = await Permission.camera.request();
        if (!camera.isGranted) {
          throw StateError('Camera permission is required for video calls.');
        }
      }
      if (!mounted || _closing) return;

      await _localRenderer.initialize();
      await _remoteRenderer.initialize();
      _renderersInitialized = true;
      if (!mounted || _closing) return;

      final peerConnection = await createPeerConnection({
        'sdpSemantics': 'unified-plan',
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
        ],
      });
      _peerConnection = peerConnection;
      peerConnection.onIceCandidate = (candidate) {
        if (candidate.candidate != null) unawaited(_sendCandidate(candidate));
      };
      peerConnection.onTrack = (event) {
        if (event.streams.isNotEmpty && mounted) {
          setState(() => _remoteRenderer.srcObject = event.streams.first);
        }
      };

      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': widget.mediaType == 'video'
            ? {'facingMode': 'user'}
            : false,
      });
      _localStream = stream;
      _localRenderer.srcObject = stream;
      for (final track in stream.getTracks()) {
        await peerConnection.addTrack(track, stream);
      }
      if (!mounted || _closing) return;

      if (widget.isCaller) {
        await _startOutgoingCall();
      } else {
        await _answerIncomingCall();
      }
    } catch (error) {
      if (mounted && !_closing) {
        setState(() {
          _error = '$error';
          _status = 'Call could not start';
        });
      }
    }
  }

  Future<void> _startOutgoingCall() async {
    final conversationId = widget.conversationId;
    final peerConnection = _peerConnection;
    if (conversationId == null || peerConnection == null) {
      throw StateError('The conversation is not ready for a call.');
    }

    final offer = await peerConnection.createOffer();
    await peerConnection.setLocalDescription(offer);
    final sdp = offer.sdp;
    final type = offer.type;
    if (sdp == null || type == null) {
      throw StateError('The device could not create a call offer.');
    }
    final callId = await widget.repository.createOutgoingCall(
      conversationId: conversationId,
      callerUid: widget.currentUid,
      calleeUid: widget.otherUid,
      mediaType: widget.mediaType,
      offerSdp: sdp,
      offerType: type,
    );
    if (!mounted || _closing) return;
    _callId = callId;
    _listenForCallUpdates(callId);
    _listenForRemoteCandidates(callId);
    _ringTimeout = Timer(
      const Duration(seconds: 45),
      () => unawaited(_hangUp()),
    );
    await _flushLocalCandidates();
    if (mounted) setState(() => _status = 'Calling ${widget.otherName}…');
  }

  Future<void> _answerIncomingCall() async {
    final callId = _callId;
    final peerConnection = _peerConnection;
    if (callId == null || peerConnection == null) {
      throw StateError('The incoming call is no longer available.');
    }
    _listenForCallUpdates(callId);
    _listenForRemoteCandidates(callId);
    final data = await widget.repository.getCall(callId);
    if (data['callerUid'] != widget.otherUid ||
        data['calleeUid'] != widget.currentUid ||
        data['mediaType'] != widget.mediaType ||
        data['offerSdp'] is! String ||
        data['offerType'] is! String) {
      throw StateError('The incoming call details are invalid.');
    }

    await peerConnection.setRemoteDescription(
      RTCSessionDescription(data['offerSdp'] as String, data['offerType'] as String),
    );
    _remoteDescriptionSet = true;
    await _flushRemoteCandidates();
    final answer = await peerConnection.createAnswer();
    await peerConnection.setLocalDescription(answer);
    if (answer.sdp == null || answer.type == null) {
      throw StateError('The device could not create a call answer.');
    }
    await widget.repository.answerCall(
      callId: callId,
      answerSdp: answer.sdp!,
      answerType: answer.type!,
    );
    await _flushLocalCandidates();
    if (mounted) setState(() => _status = 'Connecting media…');
  }

  void _listenForCallUpdates(String callId) {
    _callSubscription = widget.repository.watchCall(callId).listen(
      (snapshot) {
        if (!snapshot.exists) {
          _endFromRemote('The other caller ended the call.');
          return;
        }
        final data = snapshot.data();
        if (data == null) return;
        final status = data['status'];
        if (status == 'declined' || status == 'ended') {
          _endFromRemote(
            status == 'declined'
                ? 'The call was declined.'
                : 'The other caller ended the call.',
          );
        } else if (widget.isCaller &&
            data['answerSdp'] is String &&
            data['answerType'] is String &&
            !_remoteDescriptionSet &&
            !_settingRemoteAnswer) {
          unawaited(_applyRemoteAnswer(data));
        } else if (status == 'active' && mounted) {
          setState(() => _status = 'Establishing peer connection…');
        }
      },
      onError: (Object error) {
        if (mounted && !_closing) {
          setState(() => _error = 'Call signaling failed: $error');
        }
      },
    );
  }

  Future<void> _applyRemoteAnswer(Map<String, dynamic> data) async {
    final peerConnection = _peerConnection;
    if (peerConnection == null || _settingRemoteAnswer) return;
    _settingRemoteAnswer = true;
    try {
      await peerConnection.setRemoteDescription(
        RTCSessionDescription(
          data['answerSdp'] as String,
          data['answerType'] as String,
        ),
      );
      _remoteDescriptionSet = true;
      await _flushRemoteCandidates();
      if (mounted) setState(() => _status = 'Establishing peer connection…');
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not connect the call: $error');
    }
  }

  void _listenForRemoteCandidates(String callId) {
    _candidateSubscription = widget.repository.watchCandidates(callId).listen(
      (snapshot) {
        for (final document in snapshot.docs) {
          if (!_receivedCandidateIds.add(document.id)) continue;
          final data = document.data();
          if (data['senderUid'] == widget.currentUid ||
              data['candidate'] is! String) {
            continue;
          }
          final index = data['sdpMLineIndex'];
          final candidate = RTCIceCandidate(
            data['candidate'] as String,
            data['sdpMid'] is String ? data['sdpMid'] as String : null,
            index is int ? index : null,
          );
          if (_remoteDescriptionSet) {
            unawaited(_addRemoteCandidate(candidate));
          } else {
            _pendingRemoteCandidates.add(candidate);
          }
        }
      },
      onError: (Object error) {
        if (mounted && !_closing) {
          setState(() => _error = 'Could not receive call candidates: $error');
        }
      },
    );
  }

  Future<void> _sendCandidate(RTCIceCandidate candidate) async {
    final callId = _callId;
    if (callId == null) {
      _pendingLocalCandidates.add(candidate);
      return;
    }
    try {
      await widget.repository.addCandidate(
        callId: callId,
        senderUid: widget.currentUid,
        candidate: candidate,
      );
    } catch (error) {
      if (mounted && !_closing) {
        setState(() => _error = 'Could not send call candidate: $error');
      }
    }
  }

  Future<void> _flushLocalCandidates() async {
    final candidates = List<RTCIceCandidate>.from(_pendingLocalCandidates);
    _pendingLocalCandidates.clear();
    for (final candidate in candidates) {
      await _sendCandidate(candidate);
    }
  }

  Future<void> _addRemoteCandidate(RTCIceCandidate candidate) async {
    try {
      await _peerConnection?.addCandidate(candidate);
    } catch (error) {
      if (mounted && !_closing) {
        setState(() => _error = 'Could not add call candidate: $error');
      }
    }
  }

  Future<void> _flushRemoteCandidates() async {
    final candidates = List<RTCIceCandidate>.from(_pendingRemoteCandidates);
    _pendingRemoteCandidates.clear();
    for (final candidate in candidates) {
      await _addRemoteCandidate(candidate);
    }
  }

  Future<void> _endFromRemote(String message) async {
    if (_closing) return;
    _closing = true;
    if (mounted) setState(() => _status = message);
    await _releaseResources();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _hangUp() async {
    if (_closing) return;
    _closing = true;
    Object? signalingError;
    final callId = _callId;
    if (callId != null) {
      try {
        await widget.repository.finishCall(callId: callId, status: 'ended');
      } catch (error) {
        signalingError = error;
      }
    }
    await _releaseResources();
    if (mounted) {
      if (signalingError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update call status: $signalingError')),
        );
      }
      Navigator.of(context).pop();
    }
  }

  Future<void> _releaseResources() async {
    if (_resourcesReleased) return;
    _resourcesReleased = true;
    _ringTimeout?.cancel();
    await _callSubscription?.cancel();
    await _candidateSubscription?.cancel();

    final stream = _localStream;
    _localStream = null;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
    }
    final peerConnection = _peerConnection;
    _peerConnection = null;
    await peerConnection?.close();

    if (_renderersInitialized) {
      _localRenderer.srcObject = null;
      _remoteRenderer.srcObject = null;
      await _localRenderer.dispose();
      await _remoteRenderer.dispose();
      _renderersInitialized = false;
    }
  }

  Future<void> _toggleMicrophone() async {
    final tracks = _localStream?.getAudioTracks() ?? [];
    if (tracks.isEmpty) return;
    final enabled = !_microphoneEnabled;
    for (final track in tracks) {
      track.enabled = enabled;
    }
    if (mounted) setState(() => _microphoneEnabled = enabled);
  }

  Future<void> _toggleCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? [];
    if (tracks.isEmpty) return;
    final enabled = !_cameraEnabled;
    for (final track in tracks) {
      track.enabled = enabled;
    }
    if (mounted) setState(() => _cameraEnabled = enabled);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_hangUp());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.otherName),
              Text(
                _status,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: widget.mediaType == 'video' &&
                              _remoteRenderer.srcObject != null
                          ? RTCVideoView(_remoteRenderer)
                          : Center(
                              child: Icon(
                                widget.mediaType == 'video'
                                    ? Icons.videocam
                                    : Icons.person,
                                size: 96,
                                color: Colors.white54,
                              ),
                            ),
                    ),
                    if (widget.mediaType == 'video' &&
                        _localRenderer.srcObject != null)
                      Positioned(
                        right: 16,
                        top: 16,
                        width: 110,
                        height: 160,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: RTCVideoView(
                            _localRenderer,
                            mirror: true,
                          ),
                        ),
                      ),
                    if (_error != null)
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Colors.redAccent),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton.filledTonal(
                      tooltip: _microphoneEnabled
                          ? 'Mute microphone'
                          : 'Unmute microphone',
                      onPressed: _toggleMicrophone,
                      icon: Icon(
                        _microphoneEnabled ? Icons.mic : Icons.mic_off,
                      ),
                    ),
                    if (widget.mediaType == 'video')
                      IconButton.filledTonal(
                        tooltip: _cameraEnabled ? 'Turn camera off' : 'Turn camera on',
                        onPressed: _toggleCamera,
                        icon: Icon(
                          _cameraEnabled ? Icons.videocam : Icons.videocam_off,
                        ),
                      ),
                    IconButton.filled(
                      tooltip: 'End call',
                      onPressed: _hangUp,
                      icon: const Icon(Icons.call_end),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        fixedSize: const Size(58, 58),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
