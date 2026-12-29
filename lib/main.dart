import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseReady = false;
  try {
    await Firebase.initializeApp();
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
  });

  final String text;
  final String time;
  final bool isMine;
}

class FamilyChat {
  FamilyChat({
    required this.name,
    required this.initials,
    required this.color,
    required this.lastMessage,
    required this.time,
    required this.unread,
    required this.online,
    required this.messages,
  });

  final String name;
  final String initials;
  final Color color;
  String lastMessage;
  String time;
  int unread;
  final bool online;
  final List<ChatMessage> messages;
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
  final List<FamilyChat> _chats = [];
  int _selectedTab = 0;
  String _search = '';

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

  void _openChat(FamilyChat chat) {
    setState(() => chat.unread = 0);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ChatScreen(
          chat: chat,
          onMessageSent: () {
            setState(() {
              chat.time = 'Now';
              _chats.remove(chat);
              _chats.insert(0, chat);
            });
          },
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
    final filteredChats = _chats
        .where((chat) => chat.name.toLowerCase().contains(_search.toLowerCase()))
        .toList();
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
          padding: const EdgeInsets.fromLTRB(22, 3, 22, 11),
          child: Row(
            children: [
              const Text(
                'YOUR CIRCLE',
                style: TextStyle(
                  color: _muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              Text(
                '${_chats.where((chat) => chat.online).length} online',
                style: const TextStyle(color: _green, fontSize: 12),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 82,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 17),
            children: [
              _CircleAvatar(
                initials: '+',
                color: const Color(0xFFE8F0EB),
                label: 'Invite',
                onTap: _inviteFamily,
                isInvite: true,
              ),
              ..._chats.where((chat) => chat.online).map(
                    (chat) => _CircleAvatar(
                      initials: chat.initials,
                      color: chat.color,
                      label: chat.name,
                      isOnline: true,
                      onTap: () => _openChat(chat),
                    ),
                  ),
            ],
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
              Text(
                '${filteredChats.length}',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            ],
          ),
        ),
        Expanded(
          child: filteredChats.isEmpty
              ? _EmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: _chats.isEmpty ? 'No conversations yet' : 'No chats found',
                  detail: _chats.isEmpty
                      ? 'Family accounts will appear here once connected.'
                      : 'Try searching for another name.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  itemCount: filteredChats.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 2),
                  itemBuilder: (context, index) {
                    final chat = filteredChats[index];
                    return _ChatTile(
                      chat: chat,
                      onTap: () => _openChat(chat),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCallsPage() {
    if (_chats.isEmpty) {
      return const _EmptyState(
        icon: Icons.call_outlined,
        title: 'No recent calls',
        detail: 'Call history will appear here once accounts are connected.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(7, 7, 7, 12),
          child: Text(
            'Recent calls',
            style: TextStyle(
              color: _ink,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ..._chats.take(4).map(
              (chat) => _PersonTile(
                chat: chat,
                subtitle: chat.online ? 'Incoming · Today' : 'Outgoing · Yesterday',
                trailing: IconButton(
                  tooltip: 'Call ${chat.name}',
                  onPressed: () => _showNotice(
                    'Calling will be available when accounts are connected.',
                  ),
                  icon: const Icon(Icons.call_rounded, color: _green),
                ),
                onTap: () => _openChat(chat),
              ),
            ),
      ],
    );
  }

  Widget _buildPeoplePage() {
    if (_chats.isEmpty) {
      return const _EmptyState(
        icon: Icons.people_outline_rounded,
        title: 'No family accounts yet',
        detail: 'Family members will appear here once accounts are connected.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(7, 7, 7, 12),
          child: Text(
            'Stay close to your people',
            style: TextStyle(
              color: _muted,
              fontSize: 14,
            ),
          ),
        ),
        ..._chats.map(
              (chat) => _PersonTile(
                chat: chat,
                subtitle: chat.online ? 'Online now' : 'Family member',
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: _muted,
                ),
                onTap: () => _openChat(chat),
              ),
            ),
      ],
    );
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

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat, required this.onTap});

  final FamilyChat chat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 11),
          child: Row(
            children: [
              _Avatar(
                initials: chat.initials,
                color: chat.color,
                size: 52,
                isOnline: chat.online,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            chat.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Text(
                          chat.time,
                          style: TextStyle(
                            color: chat.unread > 0 ? _green : _muted,
                            fontSize: 11,
                            fontWeight: chat.unread > 0
                                ? FontWeight.w700
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            chat.lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (chat.unread > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 21,
                            height: 21,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: _green,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${chat.unread}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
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

class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.chat,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final FamilyChat chat;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        onTap: onTap,
        leading: _Avatar(
          initials: chat.initials,
          color: chat.color,
          size: 45,
          isOnline: chat.online,
        ),
        title: Text(
          chat.name,
          style: const TextStyle(
            color: _ink,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        trailing: trailing,
      ),
    );
  }
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({
    required this.initials,
    required this.color,
    required this.label,
    required this.onTap,
    this.isOnline = false,
    this.isInvite = false,
  });

  final String initials;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final bool isOnline;
  final bool isInvite;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          children: [
            _Avatar(
              initials: initials,
              color: color,
              size: 48,
              isOnline: isOnline,
              isInvite: isInvite,
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.initials,
    required this.color,
    required this.size,
    this.isOnline = false,
    this.isInvite = false,
  });

  final String initials;
  final Color color;
  final double size;
  final bool isOnline;
  final bool isInvite;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: isOnline
                ? Border.all(color: Colors.white, width: 2)
                : null,
          ),
          child: isInvite
              ? const Icon(Icons.add_rounded, color: _green, size: 24)
              : Text(
                  initials,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * 0.36,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        if (isOnline)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFF50B887),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.chat,
    required this.onMessageSent,
    super.key,
  });

  final FamilyChat chat;
  final VoidCallback onMessageSent;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _currentTime() {
    final now = TimeOfDay.now();
    final hour = now.hourOfPeriod == 0 ? 12 : now.hourOfPeriod;
    final minute = now.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${now.period == DayPeriod.am ? 'AM' : 'PM'}';
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    final time = _currentTime();
    setState(() {
      widget.chat.messages.add(
        ChatMessage(text: text, time: time, isMine: true),
      );
      widget.chat.lastMessage = text;
      widget.chat.time = 'Now';
      _messageController.clear();
    });
    widget.onMessageSent();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _canvas,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded, color: _ink),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            _Avatar(
              initials: chat.initials,
              color: chat.color,
              size: 38,
              isOnline: chat.online,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chat.name,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  chat.online ? 'Online now' : 'Family',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Call',
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Calls will be available when accounts are connected.'),
                behavior: SnackBarBehavior.floating,
              ),
            ),
            icon: const Icon(Icons.call_outlined, color: _green),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              itemCount: chat.messages.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return const Padding(
                    padding: EdgeInsets.only(bottom: 22),
                    child: Center(child: _DateChip()),
                  );
                }
                final message = chat.messages[index - 1];
                return _MessageBubble(message: message);
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('message-input'),
                      controller: _messageController,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 5,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Write a message…',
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
                    onPressed: _sendMessage,
                    icon: const Icon(Icons.arrow_upward_rounded),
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

class _DateChip extends StatelessWidget {
  const _DateChip();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          'TODAY',
          style: TextStyle(
            color: _muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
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
              child: Text(
                message.text,
                style: TextStyle(
                  color: mine ? Colors.white : _ink,
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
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

