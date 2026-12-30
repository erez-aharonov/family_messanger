import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'call_repository.dart';
import 'call_screen.dart';
import 'chat_repository.dart';
import 'contact_matching.dart';

const _useFirebaseEmulators = bool.fromEnvironment('USE_FIREBASE_EMULATORS');
const _firebaseEmulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);
const _emulatorFirebaseOptions = FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: '1:1234567890:android:demo',
  messagingSenderId: '1234567890',
  projectId: 'demo-family-messenger',
  storageBucket: 'demo-family-messenger.appspot.com',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseReady = false;
  try {
    if (_useFirebaseEmulators) {
      await Firebase.initializeApp(options: _emulatorFirebaseOptions);
      await FirebaseAuth.instance.useAuthEmulator(_firebaseEmulatorHost, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(
        _firebaseEmulatorHost,
        8080,
      );
      FirebaseFunctions.instanceFor(region: 'me-west1').useFunctionsEmulator(
        _firebaseEmulatorHost,
        5001,
      );
      FirebaseStorage.instance.useStorageEmulator(
        _firebaseEmulatorHost,
        9199,
      );
    } else {
      await Firebase.initializeApp();
    }
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }

  runApp(FamilyMessengerApp(firebaseReady: firebaseReady));
}

const _ink = Color(0xFF19352E);
const _green = Color(0xFF347A62);
const _muted = Color(0xFF89958F);
const _canvas = Color(0xFFF7F8F5);

class FamilyMessengerApp extends StatelessWidget {
  const FamilyMessengerApp({
    super.key,
    this.firebaseReady = false,
  });

  final bool firebaseReady;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Family Messenger',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _canvas,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _green,
          brightness: Brightness.light,
        ).copyWith(
          primary: _green,
          surface: Colors.white,
        ),
        fontFamily: 'Roboto',
      ),
      home: MessengerHome(firebaseReady: firebaseReady),
    );
  }
}

class ChatMessage {
  ChatMessage({
    required this.text,
    required this.time,
    required this.isMine,
    this.imagePath,
  });

  final String text;
  final String time;
  final bool isMine;
  final String? imagePath;
}

class _MatchedContact {
  const _MatchedContact({
    required this.userId,
    required this.name,
    required this.phoneNumber,
  });

  final String userId;
  final String name;
  final String phoneNumber;
}

class MessengerHome extends StatefulWidget {
  const MessengerHome({
    super.key,
    this.firebaseReady = false,
  });

  final bool firebaseReady;

  @override
  State<MessengerHome> createState() => _MessengerHomeState();
}

class _MessengerHomeState extends State<MessengerHome> {
  final _searchController = TextEditingController();
  final List<_MatchedContact> _matchedContacts = [];
  ChatRepository? _chatRepository;
  CallRepository? _callRepository;
  int _selectedTab = 0;
  String _search = '';
  bool _isMatchingContacts = false;
  bool _hasMatchedContacts = false;
  bool _contactsPermissionBlocked = false;
  String? _contactMatchingError;

  ChatRepository get _repository =>
      _chatRepository ??= ChatRepository();
  CallRepository get _calls => _callRepository ??= CallRepository();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _inviteFamily() async {
    final message = Uri.encodeComponent(
      'Join me on Family Messenger! Download the Android app here: '
      'https://github.com/erez-aharonov/family_messanger/releases/latest',
    );
    final smsUri = Uri.parse('sms:?body=$message');
    try {
      if (!await launchUrl(smsUri, mode: LaunchMode.externalApplication)) {
        _showNotice('No SMS app is available on this device.');
      }
    } on PlatformException {
      _showNotice('Could not open the SMS app.');
    }
  }

  void _openMatchedContact(_MatchedContact contact) {
    _openConversation(contact.userId, contact.name);
  }

  void _openConversation(String otherUid, String name) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (!_useFirebaseEmulators || currentUid == null) {
      _showNotice('Sign in to the local emulator before opening a chat.');
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => FirestoreChatScreen(
          repository: _repository,
          currentUid: currentUid,
          otherUid: otherUid,
          otherName: name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildSelectedPage()),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
        backgroundColor: Colors.white,
        indicatorColor: _green.withValues(alpha: 0.12),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.call_outlined),
            selectedIcon: Icon(Icons.call_rounded),
            label: 'Calls',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'People',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final titles = ['Messages', 'Calls', 'Your people', 'Settings'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 15, 18, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FAMILY CIRCLE',
                  style: TextStyle(
                    color: _green,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.7,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  titles[_selectedTab],
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                  ),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Invite family',
            onPressed: _inviteFamily,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            style: IconButton.styleFrom(
              foregroundColor: _green,
              backgroundColor: const Color(0xFFE8F0EB),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedPage() {
    switch (_selectedTab) {
      case 0:
        return _buildChatsPage();
      case 1:
        return _buildCallsPage();
      case 2:
        return _buildPeoplePage();
      default:
        return _buildSettingsPage();
    }
  }

  Widget _buildChatsPage() {
    if (!_useFirebaseEmulators) {
      return const _EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Chats are in local test mode',
        detail:
            'Messaging uses the local Firebase emulator in this prototype. '
            'No production chat data is accessed.',
      );
    }
    if (!widget.firebaseReady) {
      return const _EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Firebase is not configured',
        detail: 'Start the local Firebase emulators and restart the app.',
      );
    }
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null) {
      return const _EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Connect a test account',
        detail: 'Sign in from Settings before starting a conversation.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _search = value),
            decoration: InputDecoration(
              hintText: 'Search your family',
              hintStyle: const TextStyle(color: _muted, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, color: _muted),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(17),
                borderSide: BorderSide.none,
              ),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _search = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
          child: Row(
            children: [
              const Text(
                'Recent chats',
                style: TextStyle(
                  color: _ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: _repository.watchConversations(currentUid),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load chats',
                  detail: '${snapshot.error}',
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final conversations = snapshot.data!.docs.toList()
                ..sort((first, second) {
                  final firstTime = first.data()['updatedAt'];
                  final secondTime = second.data()['updatedAt'];
                  final firstDate = firstTime is Timestamp
                      ? firstTime.toDate()
                      : DateTime.fromMillisecondsSinceEpoch(0);
                  final secondDate = secondTime is Timestamp
                      ? secondTime.toDate()
                      : DateTime.fromMillisecondsSinceEpoch(0);
                  return secondDate.compareTo(firstDate);
                });
              final filteredConversations = conversations.where((document) {
                final otherUid = _otherParticipant(document.data(), currentUid);
                final name = otherUid == null
                    ? ''
                    : _contactNameForUid(otherUid) ?? 'Family member';
                return name.toLowerCase().contains(_search.toLowerCase());
              }).toList();

              if (filteredConversations.isEmpty) {
                return _EmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: conversations.isEmpty
                      ? 'No conversations yet'
                      : 'No chats found',
                  detail: conversations.isEmpty
                      ? 'Open a matched contact to start a conversation.'
                      : 'Try searching for another name.',
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                itemCount: filteredConversations.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 2),
                itemBuilder: (context, index) {
                  final document = filteredConversations[index];
                  final data = document.data();
                  final otherUid = _otherParticipant(data, currentUid);
                  if (otherUid == null) {
                    return const ListTile(
                      title: Text('Invalid conversation record'),
                    );
                  }
                  final name = _contactNameForUid(otherUid) ?? 'Family member';
                  final lastMessage = data['lastMessage'];
                  final updatedAt = data['updatedAt'];
                  final timestamp = updatedAt is Timestamp
                      ? TimeOfDay.fromDateTime(updatedAt.toDate()).format(context)
                      : '';
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFE8F0EB),
                      child: Text(
                        name[0].toUpperCase(),
                        style: const TextStyle(color: _green),
                      ),
                    ),
                    title: Text(name),
                    subtitle: Text(
                      lastMessage is String ? lastMessage : 'No messages yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      timestamp,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                    onTap: () => _openConversation(otherUid, name),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  String? _otherParticipant(Map<String, dynamic> data, String currentUid) {
    final members = data['members'];
    if (members is! List) return null;
    for (final member in members) {
      if (member is String && member != currentUid) return member;
    }
    return null;
  }

  String? _contactNameForUid(String uid) {
    for (final contact in _matchedContacts) {
      if (contact.userId == uid) return contact.name;
    }
    return null;
  }

  Widget _buildCallsPage() {
    if (!_useFirebaseEmulators) {
      return const _EmptyState(
        icon: Icons.call_outlined,
        title: 'Calls are in local test mode',
        detail:
            'Voice and video calls use the local Firebase emulator in this '
            'prototype. No production call data is accessed.',
      );
    }
    if (!widget.firebaseReady) {
      return const _EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Firebase is not configured',
        detail: 'Start the local Firebase emulators and restart the app.',
      );
    }
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null) {
      return const _EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Connect a test account',
        detail: 'Sign in from Settings to receive calls.',
      );
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _calls.watchCallsFor(currentUid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Could not load calls',
            detail: '${snapshot.error}',
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final now = DateTime.now();
        final incomingCalls = snapshot.data!.docs
            .where((document) {
              final data = document.data();
              final createdAt = data['createdAt'];
              return data['status'] == 'ringing' &&
                  createdAt is Timestamp &&
                  now.difference(createdAt.toDate()).inSeconds < 45;
            })
            .toList();
        if (incomingCalls.isEmpty) {
          return const _EmptyState(
            icon: Icons.call_outlined,
            title: 'No incoming calls',
            detail: 'Incoming voice and video calls appear here while the app is open.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Calls connect peer-to-peer. Your network address may be visible '
                'to the other caller. Calls require both apps to be open and may '
                'not connect on restricted networks.',
                style: TextStyle(color: _muted, height: 1.4),
              ),
            ),
            ...incomingCalls.map((document) {
              final data = document.data();
              final callerUid = data['callerUid'];
              final mediaType = data['mediaType'];
              if (callerUid is! String ||
                  (mediaType != 'audio' && mediaType != 'video')) {
                return const ListTile(
                  title: Text('Invalid incoming call record'),
                );
              }
              final name = _contactNameForUid(callerUid) ?? 'Family member';
              return Card(
                color: Colors.white,
                child: ListTile(
                  leading: Icon(
                    mediaType == 'video' ? Icons.videocam : Icons.call,
                    color: _green,
                  ),
                  title: Text(name),
                  subtitle: Text('Incoming $mediaType call'),
                  trailing: Wrap(
                    children: [
                      IconButton(
                        tooltip: 'Decline call',
                        onPressed: () => _declineCall(document.id),
                        icon: const Icon(Icons.call_end, color: Colors.red),
                      ),
                      IconButton.filled(
                        tooltip: 'Accept call',
                        onPressed: () => _acceptCall(
                          callId: document.id,
                          currentUid: currentUid,
                          callerUid: callerUid,
                          callerName: name,
                          mediaType: mediaType,
                        ),
                        icon: const Icon(Icons.call, color: Colors.white),
                        style: IconButton.styleFrom(
                          backgroundColor: _green,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _declineCall(String callId) async {
    try {
      await _calls.finishCall(callId: callId, status: 'declined');
    } catch (error) {
      _showNotice('Could not decline call: $error');
    }
  }

  void _acceptCall({
    required String callId,
    required String currentUid,
    required String callerUid,
    required String callerName,
    required String mediaType,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => WebRtcCallScreen(
          repository: _calls,
          callId: callId,
          currentUid: currentUid,
          otherUid: callerUid,
          otherName: callerName,
          mediaType: mediaType,
          isCaller: false,
        ),
      ),
    );
  }

  Widget _buildPeoplePage() {
    if (!_useFirebaseEmulators) {
      return const _EmptyState(
        icon: Icons.people_outline_rounded,
        title: 'Contact matching is in local test mode',
        detail:
            'No contacts are read or sent outside the local Firebase emulator. '
            'Run the app with USE_FIREBASE_EMULATORS=true to test discovery.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Find family members',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'After you choose to continue, up to 500 phone numbers are '
                  'sent to Firebase only to check for registered accounts. '
                  'Numbers and contact names are not stored by matching; '
                  'names stay on this device.',
                  style: TextStyle(color: _muted, height: 1.4),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: !widget.firebaseReady || _isMatchingContacts
                      ? null
                      : _matchDeviceContacts,
                  icon: _isMatchingContacts
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.contacts_outlined),
                  label: Text(
                    _isMatchingContacts
                        ? 'Checking contacts...'
                        : 'Find family members',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!widget.firebaseReady)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Firebase is not configured for this build. No contacts were read.',
              style: TextStyle(color: _muted),
            ),
          ),
        if (_contactMatchingError != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _contactMatchingError!,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        if (_contactsPermissionBlocked)
          TextButton(
            onPressed: FlutterContacts.permissions.openSettings,
            child: const Text('Open contact permission settings'),
          ),
        if (_hasMatchedContacts && _matchedContacts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'No family accounts matched the contacts on this device.',
              style: TextStyle(color: _muted),
            ),
          ),
        ..._matchedContacts.map(
          (contact) => ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFE8F0EB),
              child: Text(
                contact.name.isEmpty ? '?' : contact.name[0].toUpperCase(),
                style: const TextStyle(color: _green),
              ),
            ),
            title: Text(contact.name),
            subtitle: Text(contact.phoneNumber),
            trailing: const Icon(Icons.verified_user_outlined, color: _green),
            onTap: () => _openMatchedContact(contact),
          ),
        ),
      ],
    );
  }

  Future<void> _matchDeviceContacts() async {
    if (!_useFirebaseEmulators) return;
    if (FirebaseAuth.instance.currentUser == null) {
      setState(() {
        _contactMatchingError =
            'Connect a test account from Settings before matching contacts.';
      });
      return;
    }

    setState(() {
      _isMatchingContacts = true;
      _contactMatchingError = null;
      _contactsPermissionBlocked = false;
    });

    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        if (mounted) {
          setState(() {
            _contactsPermissionBlocked =
                permission == PermissionStatus.permanentlyDenied ||
                    permission == PermissionStatus.restricted;
            _contactMatchingError = _contactsPermissionBlocked
                ? 'Contacts permission is blocked. Allow it in Android settings '
                    'to continue.'
                : 'Contacts permission was not granted. No contacts were read.';
          });
        }
        return;
      }

      final contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.name, ContactProperty.phone},
        limit: 500,
      );
      final namesByPhone = <String, String>{};
      for (final contact in contacts) {
        for (final phone in contact.phones) {
          final normalized = normalizePhoneForMatching(phone.number);
          if (normalized != null &&
              (namesByPhone.containsKey(normalized) ||
                  namesByPhone.length < 500)) {
            namesByPhone.putIfAbsent(
              normalized,
              () => contact.displayName?.trim() ?? '',
            );
          }
        }
      }

      final phoneNumbers = namesByPhone.keys.toList();
      final matchesByUserId = <String, _MatchedContact>{};
      final callable = FirebaseFunctions.instanceFor(
        region: 'me-west1',
      ).httpsCallable('matchContacts');

      for (var start = 0; start < phoneNumbers.length; start += 100) {
        final end = (start + 100).clamp(0, phoneNumbers.length);
        final result = await callable.call(<String, Object?>{
          'phoneNumbers': phoneNumbers.sublist(start, end),
        });
        final response = result.data;
        if (response is! Map || response['matches'] is! List) {
          throw const FormatException('Contact matching returned invalid data.');
        }

        for (final match in response['matches'] as List) {
          if (match is! Map ||
              match['userId'] is! String ||
              match['phoneNumber'] is! String) {
            throw const FormatException(
              'Contact matching returned an invalid account record.',
            );
          }
          final userId = match['userId'] as String;
          final phoneNumber = match['phoneNumber'] as String;
          final contactName = namesByPhone[phoneNumber];
          matchesByUserId[userId] = _MatchedContact(
            userId: userId,
            name: contactName == null || contactName.isEmpty
                ? phoneNumber
                : contactName,
            phoneNumber: phoneNumber,
          );
        }
      }

      if (mounted) {
        setState(() {
          _matchedContacts
            ..clear()
            ..addAll(matchesByUserId.values);
          _hasMatchedContacts = true;
        });
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() {
          _contactMatchingError =
              error.message ?? 'Contact matching failed (${error.code}).';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _contactMatchingError =
              'Could not access contacts: ${error.message ?? error.code}.';
        });
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _contactMatchingError = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _contactMatchingError = 'Could not match contacts: $error');
      }
    } finally {
      if (mounted) setState(() => _isMatchingContacts = false);
    }
  }

  Widget _buildSettingsPage() {
    return _AccountSettings(firebaseReady: widget.firebaseReady);
  }
}

class _AccountSettings extends StatefulWidget {
  const _AccountSettings({required this.firebaseReady});

  final bool firebaseReady;

  @override
  State<_AccountSettings> createState() => _AccountSettingsState();
}

class _AccountSettingsState extends State<_AccountSettings> {
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  String? _verificationId;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String _normalizePhone(String value) {
    final digits = value.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.startsWith('+')) return digits;
    return '+$digits';
  }

  Future<void> _saveInstallation(User user) async {
    final phoneNumber = user.phoneNumber ?? _normalizePhone(_phoneController.text);
    await FirebaseFirestore.instance.collection('installed_users').doc(user.uid).set({
      'phoneNumber': phoneNumber,
      'firebaseUid': user.uid,
      'installedAt': FieldValue.serverTimestamp(),
      'lastSeenAt': FieldValue.serverTimestamp(),
      'platform': 'android',
    }, SetOptions(merge: true));
  }

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    final phone = _normalizePhone(_phoneController.text.trim());
    if (phone.length < 8) {
      setState(() {
        _busy = false;
        _error = 'Enter a valid phone number with country code.';
      });
      return;
    }

    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone,
      verificationCompleted: (credential) async {
        try {
          final result =
              await FirebaseAuth.instance.signInWithCredential(credential);
          if (result.user != null) await _saveInstallation(result.user!);
          if (mounted) setState(() => _busy = false);
        } catch (error) {
          if (mounted) {
            setState(() {
              _busy = false;
              _error = 'Could not complete phone verification.';
            });
          }
        }
      },
      verificationFailed: (exception) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = exception.message ?? 'Phone verification failed.';
        });
      },
      codeSent: (verificationId, resendToken) {
        if (!mounted) return;
        setState(() {
          _verificationId = verificationId;
          _busy = false;
        });
      },
      codeAutoRetrievalTimeout: (verificationId) {
        _verificationId = verificationId;
      },
    );
  }

  Future<void> _confirmCode() async {
    final verificationId = _verificationId;
    if (verificationId == null || _codeController.text.trim().isEmpty) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: _codeController.text.trim(),
      );
      final result =
          await FirebaseAuth.instance.signInWithCredential(credential);
      if (result.user != null) await _saveInstallation(result.user!);
      if (mounted) setState(() => _busy = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'The verification code is not valid.';
        });
      }
    }
  }

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.firebaseReady) {
      return const _EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Cloud account is not configured',
        detail:
            'Add the Firebase Android configuration to enable phone sign-in and installation storage.',
      );
    }

    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_user_rounded, color: _green, size: 42),
                  const SizedBox(height: 12),
                  const Text(
                    'Phone number connected',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    user.phoneNumber ?? 'Verified phone number',
                    style: const TextStyle(color: _muted),
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton(
                    onPressed: _signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Connect your phone',
                style: TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Phone sign-in verifies your number and stores its installation record in Firebase.',
                style: TextStyle(color: _muted, height: 1.4),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: '+972501234567',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _sendCode,
                child: Text(_busy ? 'Please wait...' : 'Send verification code'),
              ),
              if (_verificationId != null) ...[
                const SizedBox(height: 18),
                TextField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'SMS code',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _confirmCode,
                  child: const Text('Confirm code'),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: _green, size: 36),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 13, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class FirestoreChatScreen extends StatefulWidget {
  const FirestoreChatScreen({
    required this.repository,
    required this.currentUid,
    required this.otherUid,
    required this.otherName,
    super.key,
  });

  final ChatRepository repository;
  final String currentUid;
  final String otherUid;
  final String otherName;

  @override
  State<FirestoreChatScreen> createState() => _FirestoreChatScreenState();
}

class _FirestoreChatScreenState extends State<FirestoreChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _imagePicker = ImagePicker();
  String? _conversationId;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _prepareConversation();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _prepareConversation() async {
    try {
      final conversationId = await widget.repository.ensureConversation(
        currentUid: widget.currentUid,
        otherUid: widget.otherUid,
      );
      if (mounted) setState(() => _conversationId = conversationId);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not open this conversation: $error');
      }
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final conversationId = _conversationId;
    if (text.isEmpty || conversationId == null || _sending) return;

    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.repository.sendTextMessage(
        conversationId: conversationId,
        senderUid: widget.currentUid,
        text: text,
      );
      _messageController.clear();
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not send message: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendImage() async {
    final conversationId = _conversationId;
    if (conversationId == null || _sending) return;

    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (image == null || !mounted) return;

      setState(() {
        _sending = true;
        _error = null;
      });
      await widget.repository.sendImageMessage(
        conversationId: conversationId,
        senderUid: widget.currentUid,
        image: image,
      );
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not send photo: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startCall(String mediaType) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Start ${mediaType == 'video' ? 'video' : 'voice'} call?'),
        content: const Text(
          'Calls connect directly between devices. Your network address may be '
          'visible to the other caller. Calls work only while both apps are open '
          'and may fail on some networks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final conversationId = _conversationId;
    if (conversationId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => WebRtcCallScreen(
          repository: CallRepository(),
          conversationId: conversationId,
          currentUid: widget.currentUid,
          otherUid: widget.otherUid,
          otherName: widget.otherName,
          mediaType: mediaType,
          isCaller: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conversationId = _conversationId;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _canvas,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.otherName,
          style: const TextStyle(
            color: _ink,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Voice call',
            onPressed: () => _startCall('audio'),
            icon: const Icon(Icons.call_outlined, color: _green),
          ),
          IconButton(
            tooltip: 'Video call',
            onPressed: () => _startCall('video'),
            icon: const Icon(Icons.videocam_outlined, color: _green),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _error != null && conversationId == null
                ? _EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: 'Conversation unavailable',
                    detail: _error!,
                  )
                : conversationId == null
                    ? const Center(child: CircularProgressIndicator())
                    : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream:
                            widget.repository.watchMessages(conversationId),
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return _EmptyState(
                              icon: Icons.error_outline_rounded,
                              title: 'Could not load messages',
                              detail: '${snapshot.error}',
                            );
                          }
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final messages = snapshot.data!.docs;
                          if (messages.isEmpty) {
                            return const _EmptyState(
                              icon: Icons.chat_bubble_outline_rounded,
                              title: 'Say hello',
                              detail: 'Messages in this conversation appear here.',
                            );
                          }
                          return ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                            itemCount: messages.length,
                            itemBuilder: (context, index) {
                              final data = messages[index].data();
                              final senderUid = data['senderId'];
                              final type = data['type'];
                              if (senderUid is! String || type is! String) {
                                return const ListTile(
                                  title: Text('Invalid message record'),
                                );
                              }
                              final text = data['text'];
                              final imagePath = data['imagePath'];
                              if ((type == 'text' && text is! String) ||
                                  (type == 'image' && imagePath is! String) ||
                                  (type != 'text' && type != 'image')) {
                                return const ListTile(
                                  title: Text('Unsupported message record'),
                                );
                              }
                              final createdAt = data['createdAt'];
                              final time = createdAt is Timestamp
                                  ? TimeOfDay.fromDateTime(
                                      createdAt.toDate(),
                                    ).format(context)
                                  : 'Sending';
                              return _MessageBubble(
                                message: ChatMessage(
                                  text: type == 'image' ? 'Photo' : text as String,
                                  time: time,
                                  isMine: senderUid == widget.currentUid,
                                  imagePath:
                                      type == 'image' ? imagePath as String : null,
                                ),
                              );
                            },
                          );
                        },
                      ),
          ),
          if (_error != null && conversationId != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Choose a photo',
                    onPressed: conversationId == null || _sending
                        ? null
                        : _pickAndSendImage,
                    icon: const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: _green,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('message-input'),
                      controller: _messageController,
                      enabled: conversationId != null && !_sending,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 5,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Write a message',
                        hintStyle: const TextStyle(color: _muted),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(25),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey('send-message'),
                    tooltip: 'Send message',
                    onPressed: conversationId == null || _sending
                        ? null
                        : _sendMessage,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.arrow_upward_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      fixedSize: const Size(48, 48),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: mine ? _green : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 5),
            bottomRight: Radius.circular(mine ? 5 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: message.imagePath == null
                  ? Text(
                      message.text,
                      style: TextStyle(
                        color: mine ? Colors.white : _ink,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    )
                  : _PrivateChatImage(imagePath: message.imagePath!),
            ),
            const SizedBox(height: 4),
            Text(
              message.time,
              style: TextStyle(
                color: mine ? Colors.white70 : _muted,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrivateChatImage extends StatefulWidget {
  const _PrivateChatImage({required this.imagePath});

  final String imagePath;

  @override
  State<_PrivateChatImage> createState() => _PrivateChatImageState();
}

class _PrivateChatImageState extends State<_PrivateChatImage> {
  late Future<Uint8List?> _imageData;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(covariant _PrivateChatImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imagePath != widget.imagePath) _loadImage();
  }

  void _loadImage() {
    _imageData = FirebaseStorage.instance
        .ref(widget.imagePath)
        .getData(10 * 1024 * 1024);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _imageData,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const SizedBox(
            width: 220,
            height: 150,
            child: Center(child: Icon(Icons.broken_image_outlined)),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return const SizedBox(
            width: 220,
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            bytes,
            width: 220,
            height: 180,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => const SizedBox(
              width: 220,
              height: 150,
              child: Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        );
      },
    );
  }
}

