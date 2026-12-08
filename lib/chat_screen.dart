import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';

// =============================================================================
// WORKACK DESIGN TOKENS
// =============================================================================

class _ChatColors {
  static const Color primaryTeal = Color(0xFF135D58);
  static const Color emerald = Color(0xFF10B981);
  static const Color darkSlate = Color(0xFF0F172A);
  static const Color mutedSlate = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color softBackground = Color(0xFFF8FAFC);
  static const Color chatCanvas = Color(0xFFF1F5F9);

  static const Color emeraldBg = Color(0xFFECFDF5);
  static const Color emeraldText = Color(0xFF065F46);
  static const Color emeraldBorder = Color(0xFFA7F3D0);

  static const Color tealBg = Color(0xFFF0FDFA);
  static const Color roseBg = Color(0xFFFFF1F2);
  static const Color roseText = Color(0xFFBE123C);
}

const List<String> _emojiList = ['👍', '❤️', '🔥', '🚀', '👏', '💯', '🎉', '😊'];

// =============================================================================
// TYPED MODELS
// =============================================================================

class ChatParticipant {
  final String id;
  final String userId;
  final String name;
  final String role;
  final String email;
  final String avatar;
  final bool isOnline;

  const ChatParticipant({
    required this.id,
    this.userId = '',
    required this.name,
    this.role = 'Member',
    this.email = '',
    this.avatar = '',
    this.isOnline = false,
  });

  factory ChatParticipant.fromJson(Map<String, dynamic> json) {
    return ChatParticipant(
      id: (json['employee_id'] ?? json['empId'] ?? json['id'] ?? '').toString(),
      userId: (json['userId'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
      name: (json['name'] ?? json['full_name'] ?? json['fullName'] ?? 'Colleague').toString(),
      role: (json['role'] ?? json['role_name'] ?? json['job_title'] ?? 'Member').toString(),
      email: (json['email'] ?? json['work_email'] ?? '').toString(),
      avatar: (json['avatar'] ?? '').toString(),
      isOnline: json['isOnline'] == true || json['online'] == true || json['is_online'] == 1,
    );
  }
}

class ChatConversation {
  final String id;
  final String name;
  final String type; // 'DIRECT' | 'GROUP' | 'TEAM'
  final String description;
  final String lastMessage;
  final String lastSenderName;
  final DateTime? lastMessageAt;
  final int unreadCount;
  final int membersCount;
  final ChatParticipant? participant;

  const ChatConversation({
    required this.id,
    required this.name,
    required this.type,
    this.description = '',
    this.lastMessage = '',
    this.lastSenderName = '',
    this.lastMessageAt,
    this.unreadCount = 0,
    this.membersCount = 1,
    this.participant,
  });

  bool get isGroup => type == 'GROUP' || type == 'TEAM';

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    final rawTime =
        (json['lastMessageCreatedAt'] ?? json['lastMessageRaw'] ?? json['lastMessageTime'] ?? '')
            .toString();
    final participantJson = json['participant'];
    return ChatConversation(
      id: (json['id'] ?? json['channelId'] ?? '').toString(),
      name: (json['name'] ??
              (participantJson is Map ? participantJson['name'] : null) ??
              'Conversation')
          .toString(),
      type: (json['type'] ?? 'DIRECT').toString().toUpperCase(),
      description: (json['description'] ?? '').toString(),
      lastMessage: (json['lastMessage'] ?? '').toString(),
      lastSenderName: (json['lastSenderName'] ?? '').toString(),
      lastMessageAt: rawTime.isNotEmpty ? DateTime.tryParse(rawTime) : null,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      membersCount: (json['membersCount'] as num?)?.toInt() ?? 1,
      participant: participantJson is Map<String, dynamic>
          ? ChatParticipant.fromJson(participantJson)
          : null,
    );
  }
}

class ChatAttachment {
  final String name;
  final String size;
  final String type;
  final bool isImage;
  final String url;

  const ChatAttachment({
    required this.name,
    required this.size,
    required this.type,
    required this.isImage,
    required this.url,
  });

  factory ChatAttachment.fromJson(Map<String, dynamic> json) {
    final mime = (json['type'] ?? '').toString();
    return ChatAttachment(
      name: (json['name'] ?? 'Attachment').toString(),
      size: (json['size'] ?? '').toString(),
      type: mime,
      isImage: json['isImage'] == true || mime.startsWith('image/'),
      url: (json['url'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        'type': type,
        'isImage': isImage,
        'url': url,
      };
}

class ChatReplyRef {
  final String? id;
  final String senderName;
  final String message;

  const ChatReplyRef({
    this.id,
    required this.senderName,
    required this.message,
  });

  factory ChatReplyRef.fromJson(Map<String, dynamic> json) {
    return ChatReplyRef(
      id: json['id']?.toString(),
      senderName: (json['senderName'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'senderName': senderName,
        'message': message,
      };
}

class ChatMessageModel {
  final String id;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String message;
  final DateTime createdAt;
  final String status; // 'sending' | 'sent' | 'failed'
  final ChatReplyRef? replyTo;
  final ChatAttachment? attachment;

  const ChatMessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderRole = '',
    required this.message,
    required this.createdAt,
    this.status = 'sent',
    this.replyTo,
    this.attachment,
  });

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final rawTime =
        (json['created_at'] ?? json['timestamp'] ?? json['time'] ?? '').toString();
    return ChatMessageModel(
      id: (json['id'] ?? '').toString(),
      senderId: (json['senderId'] ?? json['sender_id'] ?? '').toString(),
      senderName: (json['senderName'] ?? json['sender_name'] ?? 'User').toString(),
      senderRole: (json['senderRole'] ?? json['sender_role'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      createdAt: (rawTime.isNotEmpty ? DateTime.tryParse(rawTime) : null) ?? DateTime.now(),
      status: (json['status'] ?? 'sent').toString(),
      replyTo: json['replyTo'] is Map<String, dynamic>
          ? ChatReplyRef.fromJson(json['replyTo'] as Map<String, dynamic>)
          : null,
      attachment: json['attachment'] is Map<String, dynamic>
          ? ChatAttachment.fromJson(json['attachment'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ChatChannelsBundle {
  final List<ChatConversation> recent;
  final List<ChatConversation> directs;
  final List<ChatConversation> groups;
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;

  const ChatChannelsBundle({
    required this.recent,
    required this.directs,
    required this.groups,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
  });
}

// =============================================================================
// REPOSITORY INTERFACE & LIVE BACKEND IMPLEMENTATION (ZERO MOCK DATA)
// =============================================================================

abstract class ChatRepository {
  Future<ChatChannelsBundle> fetchChannels();
  Future<List<ChatMessageModel>> fetchMessages(String channelId);
  Future<ChatMessageModel> sendMessage({
    required String channelId,
    required String text,
    ChatReplyRef? replyTo,
    ChatAttachment? attachment,
  });
  Future<ChatConversation> createGroup({
    required String name,
    required String description,
    required List<String> memberIds,
  });
}

class HttpChatRepository implements ChatRepository {
  final String baseUrl;
  final http.Client _client;

  HttpChatRepository({
    this.baseUrl = 'https://www.workack.com/',
    http.Client? client,
  }) : _client = client ?? http.Client();

  String get _normalizedBase => baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';

  Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? prefs.getString('auth_token');
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Future<ChatChannelsBundle> fetchChannels() async {
    final prefs = await SharedPreferences.getInstance();
    final empId = prefs.getString('emp_id') ?? '';
    final companyId = prefs.getString('company_id') ?? '0';
    final userName = prefs.getString('full_name') ?? 'User';

    if (empId.isEmpty) {
      throw Exception('Session expired. Please log in again.');
    }

    final headers = await _headers();
    final token = prefs.getString('token') ?? prefs.getString('auth_token');

    if (token != null && token.isNotEmpty) {
      final uri = Uri.parse('${_normalizedBase}api/chat/channels');
      final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to load chats (${res.statusCode}).');
      }
      final decoded = jsonDecode(res.body);
      return _bundleFromJson(decoded, empId, userName);
    }

    // Fallback to PHP / Workack session endpoints if no JWT token
    final uri = Uri.parse('${ApiConstants.baseUrl}get_chat_channels.php');
    final res = await _client
        .post(
          uri,
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'emp_id': empId, 'company_id': companyId},
        )
        .timeout(const Duration(seconds: 15));

    if (res.statusCode == 404) {
      return ChatChannelsBundle(
        recent: const [],
        directs: const [],
        groups: const [],
        currentUserId: empId,
        currentUserName: userName,
        currentUserRole: 'Member',
      );
    }
    if (res.statusCode != 200) {
      throw Exception('Failed to load chats (${res.statusCode}).');
    }

    final clean = res.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    final decoded = jsonDecode(clean);
    return _bundleFromJson(decoded, empId, userName);
  }

  ChatChannelsBundle _bundleFromJson(dynamic decoded, String empId, String userName) {
    if (decoded is! Map<String, dynamic>) {
      return ChatChannelsBundle(
        recent: const [],
        directs: const [],
        groups: const [],
        currentUserId: empId,
        currentUserName: userName,
        currentUserRole: 'Member',
      );
    }

    List<ChatConversation> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(ChatConversation.fromJson)
          .toList();
    }

    final data = decoded['data'] is Map<String, dynamic>
        ? decoded['data'] as Map<String, dynamic>
        : decoded;

    return ChatChannelsBundle(
      recent: parseList(data['recentChats'] ?? data['recent']),
      directs: parseList(data['directs'] ?? data['people']),
      groups: parseList(data['channels'] ?? data['groups']),
      currentUserId: empId,
      currentUserName: userName,
      currentUserRole: (data['role'] ?? 'Member').toString(),
    );
  }

  @override
  Future<List<ChatMessageModel>> fetchMessages(String channelId) async {
    final prefs = await SharedPreferences.getInstance();
    final empId = prefs.getString('emp_id') ?? '';
    final token = prefs.getString('token') ?? prefs.getString('auth_token');

    if (token != null && token.isNotEmpty) {
      final uri = Uri.parse('${_normalizedBase}api/chat/messages/$channelId');
      final res = await _client
          .get(uri, headers: await _headers())
          .timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to load messages (${res.statusCode}).');
      }
      final decoded = jsonDecode(res.body);
      final list = decoded is List
          ? decoded
          : (decoded is Map ? (decoded['messages'] ?? decoded['data'] ?? []) : []);
      return (list as List)
          .whereType<Map<String, dynamic>>()
          .map(ChatMessageModel.fromJson)
          .toList();
    }

    final uri = Uri.parse('${ApiConstants.baseUrl}get_chat_messages.php');
    final res = await _client
        .post(
          uri,
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'emp_id': empId, 'channel_id': channelId},
        )
        .timeout(const Duration(seconds: 15));

    if (res.statusCode == 404) return const [];
    if (res.statusCode != 200) {
      throw Exception('Failed to load messages (${res.statusCode}).');
    }

    final clean = res.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    final decoded = jsonDecode(clean);
    final list = decoded is Map ? (decoded['data'] ?? decoded['messages'] ?? []) : [];
    return (list as List)
        .whereType<Map<String, dynamic>>()
        .map(ChatMessageModel.fromJson)
        .toList();
  }

  @override
  Future<ChatMessageModel> sendMessage({
    required String channelId,
    required String text,
    ChatReplyRef? replyTo,
    ChatAttachment? attachment,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final empId = prefs.getString('emp_id') ?? '';
    final userName = prefs.getString('full_name') ?? 'User';
    final token = prefs.getString('token') ?? prefs.getString('auth_token');

    if (token != null && token.isNotEmpty) {
      final uri = Uri.parse('${_normalizedBase}api/chat/messages');
      final res = await _client
          .post(
            uri,
            headers: await _headers(),
            body: jsonEncode({
              'channelId': channelId,
              'message': text,
              if (replyTo != null) 'replyTo': replyTo.toJson(),
              if (attachment != null) 'attachment': attachment.toJson(),
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to send message (${res.statusCode}).');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final msgMap = decoded['message'] is Map<String, dynamic>
            ? decoded['message'] as Map<String, dynamic>
            : (decoded['data'] is Map<String, dynamic>
                ? decoded['data'] as Map<String, dynamic>
                : decoded);
        return ChatMessageModel.fromJson(msgMap);
      }
    } else {
      final uri = Uri.parse('${ApiConstants.baseUrl}send_chat_message.php');
      final res = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'emp_id': empId,
              'channel_id': channelId,
              'message': text,
              if (replyTo != null) 'reply_to': jsonEncode(replyTo.toJson()),
              if (attachment != null) 'attachment': jsonEncode(attachment.toJson()),
            },
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode != 200) {
        throw Exception('Failed to send message (${res.statusCode}).');
      }
    }

    return ChatMessageModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      senderId: empId,
      senderName: userName,
      message: text,
      createdAt: DateTime.now(),
      replyTo: replyTo,
      attachment: attachment,
    );
  }

  @override
  Future<ChatConversation> createGroup({
    required String name,
    required String description,
    required List<String> memberIds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final empId = prefs.getString('emp_id') ?? '';
    final companyId = prefs.getString('company_id') ?? '0';
    final token = prefs.getString('token') ?? prefs.getString('auth_token');

    if (token != null && token.isNotEmpty) {
      final uri = Uri.parse('${_normalizedBase}api/chat/channels');
      final res = await _client
          .post(
            uri,
            headers: await _headers(),
            body: jsonEncode({
              'name': name,
              'description': description,
              'members': memberIds,
              'type': 'GROUP',
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to create group (${res.statusCode}).');
      }
      final decoded = jsonDecode(res.body);
      final map = decoded is Map<String, dynamic>
          ? (decoded['channel'] is Map<String, dynamic>
              ? decoded['channel'] as Map<String, dynamic>
              : decoded)
          : <String, dynamic>{};
      return ChatConversation.fromJson(map);
    }

    final uri = Uri.parse('${ApiConstants.baseUrl}create_chat_group.php');
    final res = await _client
        .post(
          uri,
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {
            'emp_id': empId,
            'company_id': companyId,
            'name': name,
            'description': description,
            'members': jsonEncode(memberIds),
          },
        )
        .timeout(const Duration(seconds: 15));

    if (res.statusCode != 200) {
      throw Exception('Failed to create group (${res.statusCode}).');
    }
    return ChatConversation(
      id: 'grp-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      type: 'GROUP',
      description: description,
      membersCount: memberIds.length + 1,
    );
  }
}

// =============================================================================
// 1. CHAT LIST SCREEN (WHATSAPP-STYLE CONVERSATION DIRECTORY)
// =============================================================================

enum _ChatTab { recent, people, groups, calls }

class ChatScreen extends StatefulWidget {
  final ChatRepository? repository;

  const ChatScreen({super.key, this.repository});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatRepository _repo;

  _ChatTab _activeTab = _ChatTab.recent;
  bool _loading = true;
  String? _errorMessage;

  List<ChatConversation> _recent = const [];
  List<ChatConversation> _directs = const [];
  List<ChatConversation> _groups = const [];
  String _currentUserId = '';
  String _currentUserRole = 'Member';

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? HttpChatRepository();
    _loadChannels();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadChannels() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final bundle = await _repo.fetchChannels();
      if (!mounted) return;
      setState(() {
        _recent = bundle.recent;
        _directs = bundle.directs;
        _groups = bundle.groups;
        _currentUserId = bundle.currentUserId;
        _currentUserRole = bundle.currentUserRole;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _openThread(ChatConversation conv) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(
          conversation: conv,
          currentUserId: _currentUserId,
          repository: _repo,
        ),
      ),
    ).then((_) => _loadChannels());
  }

  Future<void> _openNewDirectModal() async {
    final selected = await showModalBottomSheet<ChatConversation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NewDirectChatSheet(directs: _directs),
    );
    if (selected != null && mounted) {
      _openThread(selected);
    }
  }

  Future<void> _openCreateGroupModal() async {
    final created = await showModalBottomSheet<ChatConversation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateGroupSheet(
        directs: _directs,
        repository: _repo,
      ),
    );
    if (created != null && mounted) {
      await _loadChannels();
      if (mounted) _openThread(created);
    }
  }

  String _formatListTime(DateTime? dt) {
    if (dt == null) return '';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return DateFormat('hh:mm a').format(dt);
    }
    return DateFormat('dd MMM').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final onlineDirects =
        _directs.where((d) => d.participant?.isOnline == true).toList();

    final q = _searchQuery.toLowerCase();
    final filteredRecent = _recent
        .where((c) =>
            q.isEmpty ||
            c.name.toLowerCase().contains(q) ||
            c.lastMessage.toLowerCase().contains(q))
        .toList();
    final filteredDirects = ([..._directs]..sort((a, b) {
          final ao = a.participant?.isOnline == true ? 0 : 1;
          final bo = b.participant?.isOnline == true ? 0 : 1;
          if (ao != bo) return ao.compareTo(bo);
          return a.name.compareTo(b.name);
        }))
        .where((d) =>
            q.isEmpty ||
            d.name.toLowerCase().contains(q) ||
            (d.participant?.role.toLowerCase().contains(q) ?? false) ||
            (d.participant?.email.toLowerCase().contains(q) ?? false))
        .toList();
    final filteredGroups = _groups
        .where((g) =>
            q.isEmpty ||
            g.name.toLowerCase().contains(q) ||
            g.description.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      backgroundColor: _ChatColors.softBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ChatColors.darkSlate),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Workack Chat',
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: _ChatColors.darkSlate,
              ),
            ),
            Row(
              children: [
                Text(
                  _currentUserRole.toUpperCase(),
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _ChatColors.mutedSlate,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: _ChatColors.emerald,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'online',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _ChatColors.emeraldText,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _openNewDirectModal,
            tooltip: 'Start 1-to-1 Chat',
            icon: const Icon(Icons.person_add_alt_1_rounded,
                color: _ChatColors.darkSlate),
          ),
          IconButton(
            onPressed: _openCreateGroupModal,
            tooltip: 'Create Group Chat',
            icon: const Icon(Icons.group_add_rounded,
                color: _ChatColors.primaryTeal),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _TabButton(
                        label: 'Recent',
                        icon: Icons.access_time_rounded,
                        active: _activeTab == _ChatTab.recent,
                        onTap: () => setState(() => _activeTab = _ChatTab.recent),
                      ),
                      _TabButton(
                        label: 'People',
                        icon: Icons.person_outline_rounded,
                        active: _activeTab == _ChatTab.people,
                        showDot: onlineDirects.isNotEmpty,
                        onTap: () => setState(() => _activeTab = _ChatTab.people),
                      ),
                      _TabButton(
                        label: 'Groups',
                        icon: Icons.groups_outlined,
                        active: _activeTab == _ChatTab.groups,
                        onTap: () => setState(() => _activeTab = _ChatTab.groups),
                      ),
                      _TabButton(
                        label: 'Calls',
                        icon: Icons.call_outlined,
                        active: _activeTab == _ChatTab.calls,
                        onTap: () => setState(() => _activeTab = _ChatTab.calls),
                      ),
                    ],
                  ),
                ),
                if (_activeTab != _ChatTab.calls && onlineDirects.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _ChatColors.emeraldBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _ChatColors.emeraldBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LOGGED-IN COLLEAGUES (${onlineDirects.length})',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: _ChatColors.emeraldText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 54,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: onlineDirects.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 12),
                            itemBuilder: (_, i) {
                              final d = onlineDirects[i];
                              return InkWell(
                                onTap: () => _openThread(d),
                                child: Column(
                                  children: [
                                    _AvatarBubble(
                                      name: d.name,
                                      avatarUrl: d.participant?.avatar ?? '',
                                      size: 34,
                                      showOnline: true,
                                      isOnline: true,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      d.name.split(' ').first,
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: _ChatColors.darkSlate,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_activeTab != _ChatTab.calls) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    style: GoogleFonts.inter(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search people, groups, or chats...',
                      hintStyle: GoogleFonts.inter(
                          fontSize: 12, color: _ChatColors.mutedSlate),
                      prefixIcon: const Icon(Icons.search_rounded,
                          size: 18, color: _ChatColors.mutedSlate),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: _ChatColors.softBackground,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _ChatColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _ChatColors.border),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: _ChatColors.primaryTeal),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline_rounded,
                                  size: 40, color: _ChatColors.roseText),
                              const SizedBox(height: 10),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _ChatColors.darkSlate,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: _loadChannels,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _ChatColors.primaryTeal,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        color: _ChatColors.primaryTeal,
                        onRefresh: _loadChannels,
                        child: _buildTabList(
                          filteredRecent: filteredRecent,
                          filteredDirects: filteredDirects,
                          filteredGroups: filteredGroups,
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabList({
    required List<ChatConversation> filteredRecent,
    required List<ChatConversation> filteredDirects,
    required List<ChatConversation> filteredGroups,
  }) {
    if (_activeTab == _ChatTab.calls) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.call_rounded, size: 44, color: Color(0xFFCBD5E1)),
          const SizedBox(height: 10),
          Text(
            'No call logs yet',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _ChatColors.darkSlate,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Recent audio and video calls with your team will appear here.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 12, color: _ChatColors.mutedSlate),
          ),
        ],
      );
    }

    final items = switch (_activeTab) {
      _ChatTab.recent => filteredRecent,
      _ChatTab.people => filteredDirects,
      _ChatTab.groups => filteredGroups,
      _ChatTab.calls => const <ChatConversation>[],
    };

    if (items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.chat_bubble_outline_rounded,
              size: 46, color: Color(0xFFCBD5E1)),
          const SizedBox(height: 12),
          Text(
            _activeTab == _ChatTab.recent
                ? 'No Recent Chats'
                : _activeTab == _ChatTab.people
                    ? 'No people found'
                    : 'No groups found',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ChatColors.darkSlate,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _activeTab == _ChatTab.recent
                ? 'Start a conversation with a colleague or create a group.'
                : 'Pull down to refresh from server.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(fontSize: 12, color: _ChatColors.mutedSlate),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final conv = items[index];
        final isOnline = !conv.isGroup && (conv.participant?.isOnline ?? false);
        return InkWell(
          onTap: () => _openThread(conv),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _ChatColors.border),
            ),
            child: Row(
              children: [
                conv.isGroup
                    ? Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _ChatColors.tealBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.tag_rounded,
                            color: _ChatColors.primaryTeal),
                      )
                    : _AvatarBubble(
                        name: conv.name,
                        avatarUrl: conv.participant?.avatar ?? '',
                        size: 44,
                        showOnline: true,
                        isOnline: isOnline,
                      ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              conv.name,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _ChatColors.darkSlate,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isOnline
                                  ? _ChatColors.emeraldBg
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              conv.isGroup
                                  ? (conv.type == 'GROUP' ? 'GROUP' : 'TEAM')
                                  : (isOnline ? 'ONLINE' : 'DIRECT'),
                              style: GoogleFonts.inter(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: isOnline
                                    ? _ChatColors.emeraldText
                                    : _ChatColors.mutedSlate,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        conv.lastMessage.isNotEmpty
                            ? (conv.lastSenderName.isNotEmpty &&
                                    conv.lastSenderName != conv.name
                                ? '${conv.lastSenderName}: ${conv.lastMessage}'
                                : conv.lastMessage)
                            : (conv.isGroup
                                ? (conv.description.isNotEmpty
                                    ? conv.description
                                    : '${conv.membersCount} members')
                                : (conv.participant?.role ?? 'Tap to chat')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: _ChatColors.mutedSlate,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _formatListTime(conv.lastMessageAt),
                      style: GoogleFonts.robotoMono(
                        fontSize: 10,
                        color: _ChatColors.mutedSlate,
                      ),
                    ),
                    if (conv.unreadCount > 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: _ChatColors.primaryTeal,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${conv.unreadCount}',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// =============================================================================
// 2. WHATSAPP-STYLE CHAT THREAD SCREEN
// =============================================================================

class ChatThreadScreen extends StatefulWidget {
  final ChatConversation conversation;
  final String currentUserId;
  final ChatRepository repository;

  const ChatThreadScreen({
    super.key,
    required this.conversation,
    required this.currentUserId,
    required this.repository,
  });

  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  List<ChatMessageModel> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  ChatReplyRef? _replyingTo;
  ChatAttachment? _selectedAttachment;
  bool _showEmojiPicker = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) _loadMessages(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await widget.repository.fetchMessages(widget.conversation.id);
      if (!mounted) return;
      setState(() {
        _messages = list;
        _loading = false;
      });
      if (!silent) _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final kb = (bytes.length / 1024).toStringAsFixed(1);
    final dataUri = 'data:image/jpeg;base64,${base64Encode(bytes)}';

    setState(() {
      _selectedAttachment = ChatAttachment(
        name: file.name,
        size: '$kb KB',
        type: 'image/jpeg',
        isImage: true,
        url: dataUri,
      );
    });
  }

  Future<void> _sendMessage() async {
    if (_sending) return;
    final text = _msgCtrl.text.trim();
    if (text.isEmpty && _selectedAttachment == null) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final sent = await widget.repository.sendMessage(
        channelId: widget.conversation.id,
        text: text,
        replyTo: _replyingTo,
        attachment: _selectedAttachment,
      );
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, sent];
        _msgCtrl.clear();
        _replyingTo = null;
        _selectedAttachment = null;
        _showEmojiPicker = false;
        _sending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _showDetailsSheet() {
    final conv = widget.conversation;
    final isOnline = !conv.isGroup && (conv.participant?.isOnline ?? false);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _ChatColors.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 16),
            _AvatarBubble(
              name: conv.name,
              avatarUrl: conv.participant?.avatar ?? '',
              size: 60,
              showOnline: !conv.isGroup,
              isOnline: isOnline,
            ),
            const SizedBox(height: 10),
            Text(
              conv.name,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: _ChatColors.darkSlate,
              ),
            ),
            Text(
              conv.isGroup
                  ? '${conv.membersCount} Members • ${conv.description}'
                  : (conv.participant?.role ?? 'Member'),
              style: GoogleFonts.inter(fontSize: 12, color: _ChatColors.mutedSlate),
            ),
            const SizedBox(height: 16),
            if (!conv.isGroup && conv.participant != null) ...[
              _InfoRow(label: 'Employee ID', value: conv.participant!.id),
              _InfoRow(
                label: 'Email',
                value: conv.participant!.email.isNotEmpty
                    ? conv.participant!.email
                    : 'N/A',
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conv = widget.conversation;
    final isOnline = !conv.isGroup && (conv.participant?.isOnline ?? false);

    return Scaffold(
      backgroundColor: _ChatColors.chatCanvas,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ChatColors.darkSlate),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: InkWell(
          onTap: _showDetailsSheet,
          child: Row(
            children: [
              conv.isGroup
                  ? Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _ChatColors.primaryTeal,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.tag_rounded, color: Colors.white, size: 18),
                    )
                  : _AvatarBubble(
                      name: conv.name,
                      avatarUrl: conv.participant?.avatar ?? '',
                      size: 36,
                      showOnline: true,
                      isOnline: isOnline,
                    ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conv.name,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _ChatColors.darkSlate,
                      ),
                    ),
                    Text(
                      conv.isGroup
                          ? '${conv.membersCount} members'
                          : (isOnline ? 'Logged in now' : 'Offline'),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isOnline
                            ? _ChatColors.emeraldText
                            : _ChatColors.mutedSlate,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            onPressed: _showDetailsSheet,
            icon: const Icon(Icons.info_outline_rounded,
                color: _ChatColors.mutedSlate),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: _ChatColors.primaryTeal),
                  )
                : _messages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.chat_bubble_outline_rounded,
                                size: 42, color: Color(0xFFCBD5E1)),
                            const SizedBox(height: 10),
                            Text(
                              'No messages in this chat yet',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _ChatColors.darkSlate,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Say hello to get the conversation started!',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: _ChatColors.mutedSlate,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                        itemCount: _messages.length,
                        itemBuilder: (context, idx) {
                          final msg = _messages[idx];
                          final isOwn = msg.senderId == widget.currentUserId;
                          return _MessageBubble(
                            message: msg,
                            isOwn: isOwn,
                            onReply: () => setState(() {
                              _replyingTo = ChatReplyRef(
                                id: msg.id,
                                senderName: msg.senderName,
                                message: msg.message,
                              );
                            }),
                            onCopy: () {
                              Clipboard.setData(ClipboardData(text: msg.message));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Copied message'),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            },
                          );
                        },
                      ),
          ),
          if (_error != null)
            Container(
              color: _ChatColors.roseBg,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 16, color: _ChatColors.roseText),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _ChatColors.roseText,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => setState(() => _error = null),
                  ),
                ],
              ),
            ),
          if (_replyingTo != null)
            Container(
              color: _ChatColors.tealBg,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.reply_rounded,
                      size: 16, color: _ChatColors.primaryTeal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Replying to ${_replyingTo!.senderName}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _ChatColors.primaryTeal,
                          ),
                        ),
                        Text(
                          _replyingTo!.message,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: _ChatColors.mutedSlate,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => setState(() => _replyingTo = null),
                  ),
                ],
              ),
            ),
          if (_selectedAttachment != null)
            Container(
              color: const Color(0xFFF1F5F9),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.image_rounded,
                      size: 20, color: _ChatColors.primaryTeal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_selectedAttachment!.name} (${_selectedAttachment!.size})',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                          fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () => setState(() => _selectedAttachment = null),
                  ),
                ],
              ),
            ),
          if (_showEmojiPicker)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: _emojiList
                    .map(
                      (em) => InkWell(
                        onTap: () {
                          _msgCtrl.text = '${_msgCtrl.text}$em';
                          _msgCtrl.selection = TextSelection.fromPosition(
                            TextPosition(offset: _msgCtrl.text.length),
                          );
                        },
                        child: Text(em, style: const TextStyle(fontSize: 22)),
                      ),
                    )
                    .toList(),
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () =>
                        setState(() => _showEmojiPicker = !_showEmojiPicker),
                    icon: Icon(
                      Icons.emoji_emotions_outlined,
                      color: _showEmojiPicker
                          ? _ChatColors.primaryTeal
                          : _ChatColors.mutedSlate,
                    ),
                  ),
                  IconButton(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.attach_file_rounded,
                        color: _ChatColors.mutedSlate),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Message ${conv.name}...',
                        hintStyle: GoogleFonts.inter(
                            fontSize: 12, color: _ChatColors.mutedSlate),
                        filled: true,
                        fillColor: _ChatColors.softBackground,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide:
                              const BorderSide(color: _ChatColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide:
                              const BorderSide(color: _ChatColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 21,
                    backgroundColor: _ChatColors.primaryTeal,
                    child: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : IconButton(
                            onPressed: _sendMessage,
                            icon: const Icon(Icons.send_rounded,
                                color: Colors.white, size: 18),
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

// =============================================================================
// SUB-WIDGETS & MODALS
// =============================================================================

class _TabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final bool showDot;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.icon,
    required this.active,
    this.showDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? _ChatColors.primaryTeal : _ChatColors.mutedSlate,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active ? _ChatColors.primaryTeal : _ChatColors.mutedSlate,
                  ),
                ),
              ),
              if (showDot) ...[
                const SizedBox(width: 3),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: _ChatColors.emerald,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarBubble extends StatelessWidget {
  final String name;
  final String avatarUrl;
  final double size;
  final bool showOnline;
  final bool isOnline;

  const _AvatarBubble({
    required this.name,
    required this.avatarUrl,
    required this.size,
    this.showOnline = false,
    this.isOnline = false,
  });

  String _initials() {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase() : 'WA';
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        CircleAvatar(
          radius: size / 2,
          backgroundColor: _ChatColors.primaryTeal,
          backgroundImage: (avatarUrl.startsWith('http')) ? NetworkImage(avatarUrl) : null,
          child: avatarUrl.startsWith('http')
              ? null
              : Text(
                  _initials(),
                  style: GoogleFonts.inter(
                    fontSize: size * 0.34,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
        ),
        if (showOnline)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: isOnline ? _ChatColors.emerald : const Color(0xFFCBD5E1),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isOwn;
  final VoidCallback onReply;
  final VoidCallback onCopy;

  const _MessageBubble({
    required this.message,
    required this.isOwn,
    required this.onReply,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('hh:mm a').format(message.createdAt);

    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () {
          showModalBottomSheet<void>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Wrap(
                children: [
                  ListTile(
                    leading: const Icon(Icons.reply_rounded),
                    title: const Text('Reply'),
                    onTap: () {
                      Navigator.pop(ctx);
                      onReply();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.copy_rounded),
                    title: const Text('Copy'),
                    onTap: () {
                      Navigator.pop(ctx);
                      onCopy();
                    },
                  ),
                ],
              ),
            ),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: isOwn ? _ChatColors.primaryTeal : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isOwn ? 16 : 4),
              bottomRight: Radius.circular(isOwn ? 4 : 16),
            ),
            border: isOwn ? null : Border.all(color: _ChatColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isOwn) ...[
                Text(
                  message.senderRole.isNotEmpty
                      ? '${message.senderName} • ${message.senderRole}'
                      : message.senderName,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _ChatColors.primaryTeal,
                  ),
                ),
                const SizedBox(height: 3),
              ],
              if (message.replyTo != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isOwn
                        ? Colors.white.withValues(alpha: 0.14)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border(
                      left: BorderSide(
                        color: isOwn ? Colors.white : _ChatColors.primaryTeal,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.replyTo!.senderName,
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: isOwn ? Colors.white : _ChatColors.darkSlate,
                        ),
                      ),
                      Text(
                        message.replyTo!.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: isOwn ? Colors.white70 : _ChatColors.mutedSlate,
                        ),
                      ),
                    ],
                  ),
                ),
              if (message.attachment != null && message.attachment!.isImage)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: message.attachment!.url.startsWith('data:image')
                        ? Image.memory(
                            base64Decode(message.attachment!.url.split(',').last),
                            height: 160,
                            fit: BoxFit.cover,
                          )
                        : (!kIsWeb && io.File(message.attachment!.url).existsSync())
                            ? Image.file(
                                io.File(message.attachment!.url),
                                height: 160,
                                fit: BoxFit.cover,
                              )
                            : Image.network(
                                message.attachment!.url,
                                height: 160,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                              ),
                  ),
                ),
              if (message.message.isNotEmpty)
                Text(
                  message.message,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isOwn ? Colors.white : _ChatColors.darkSlate,
                    height: 1.35,
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeStr,
                    style: GoogleFonts.robotoMono(
                      fontSize: 9.5,
                      color: isOwn ? Colors.white70 : _ChatColors.mutedSlate,
                    ),
                  ),
                  if (isOwn) ...[
                    const SizedBox(width: 4),
                    Text(
                      message.status == 'sending'
                          ? '🕒'
                          : (message.status == 'failed' ? '⚠️' : '✓✓'),
                      style: const TextStyle(fontSize: 10, color: Colors.white70),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ChatColors.mutedSlate),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _ChatColors.darkSlate),
          ),
        ],
      ),
    );
  }
}

class _NewDirectChatSheet extends StatefulWidget {
  final List<ChatConversation> directs;

  const _NewDirectChatSheet({required this.directs});

  @override
  State<_NewDirectChatSheet> createState() => _NewDirectChatSheetState();
}

class _NewDirectChatSheetState extends State<_NewDirectChatSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.directs
        .where((d) =>
            _query.isEmpty ||
            d.name.toLowerCase().contains(_query.toLowerCase()) ||
            (d.participant?.role.toLowerCase().contains(_query.toLowerCase()) ?? false))
        .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.68,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _ChatColors.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Start 1-to-1 Chat',
            style: GoogleFonts.inter(
                fontSize: 17, fontWeight: FontWeight.w900, color: _ChatColors.darkSlate),
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => _query = v.trim()),
            decoration: InputDecoration(
              hintText: 'Search colleague...',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No colleagues available.',
                      style: GoogleFonts.inter(
                          fontSize: 12, color: _ChatColors.mutedSlate),
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final d = filtered[i];
                      return ListTile(
                        leading: _AvatarBubble(
                          name: d.name,
                          avatarUrl: d.participant?.avatar ?? '',
                          size: 38,
                          showOnline: true,
                          isOnline: d.participant?.isOnline ?? false,
                        ),
                        title: Text(d.name,
                            style: GoogleFonts.inter(
                                fontSize: 13, fontWeight: FontWeight.w800)),
                        subtitle: Text(d.participant?.role ?? 'Member',
                            style: GoogleFonts.inter(fontSize: 11)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).pop(d),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CreateGroupSheet extends StatefulWidget {
  final List<ChatConversation> directs;
  final ChatRepository repository;

  const _CreateGroupSheet({required this.directs, required this.repository});

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final Set<String> _selectedIds = {};
  bool _creating = false;
  String? _err;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty || _selectedIds.isEmpty) {
      setState(() => _err = 'Enter group name and select at least 1 member.');
      return;
    }
    setState(() {
      _creating = true;
      _err = null;
    });
    try {
      final created = await widget.repository.createGroup(
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        memberIds: _selectedIds.toList(),
      );
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _err = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(18, 12, 18, 20 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _ChatColors.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Create New Group Chat',
            style: GoogleFonts.inter(
                fontSize: 17, fontWeight: FontWeight.w900, color: _ChatColors.darkSlate),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameCtrl,
            decoration: InputDecoration(
              labelText: 'Group Name *',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            decoration: InputDecoration(
              labelText: 'Group Description',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Select Members (${_selectedIds.length} selected)',
            style: GoogleFonts.inter(
                fontSize: 12, fontWeight: FontWeight.w800, color: _ChatColors.darkSlate),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.builder(
              itemCount: widget.directs.length,
              itemBuilder: (_, i) {
                final d = widget.directs[i];
                final id = d.participant?.id.isNotEmpty == true ? d.participant!.id : d.id;
                final checked = _selectedIds.contains(id);
                return CheckboxListTile(
                  value: checked,
                  activeColor: _ChatColors.primaryTeal,
                  title: Text(d.name,
                      style: GoogleFonts.inter(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  subtitle: Text(d.participant?.role ?? 'Member',
                      style: GoogleFonts.inter(fontSize: 11)),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _selectedIds.add(id);
                    } else {
                      _selectedIds.remove(id);
                    }
                  }),
                );
              },
            ),
          ),
          if (_err != null) ...[
            Text(_err!,
                style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _ChatColors.roseText)),
            const SizedBox(height: 8),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _creating ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: _ChatColors.primaryTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _creating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Create Group'),
            ),
          ),
        ],
      ),
    );
  }
}
