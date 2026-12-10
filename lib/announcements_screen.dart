import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';
import 'auth_session.dart';
import 'constants.dart';
import 'skeleton_loader.dart';

// =============================================================================
// UNIFIED NOTIFICATION MODEL
// =============================================================================

enum NotificationCategory {
  all('All'),
  leave('Leaves'),
  wfh('WFH'),
  task('Tasks'),
  chat('Chats'),
  news('News');

  const NotificationCategory(this.label);
  final String label;
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final NotificationCategory category;
  final String badgeText;
  final DateTime timestamp;
  final bool isSeen;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.badgeText,
    required this.timestamp,
    this.isSeen = false,
  });

  AppNotification copyWith({bool? isSeen}) => AppNotification(
        id: id,
        title: title,
        body: body,
        category: category,
        badgeText: badgeText,
        timestamp: timestamp,
        isSeen: isSeen ?? this.isSeen,
      );
}

// =============================================================================
// NOTIFICATION CENTER SERVICE (AGGREGATES ALL MODULES + SEEN/CLEARED STORAGE)
// =============================================================================

class NotificationCenterService {
  NotificationCenterService._();

  static const Duration _timeout = Duration(seconds: 12);
  static DateTime? _lastUnreadFetchAt;
  static int _cachedUnreadCount = 0;

  static String _seenKey(String empId) => 'seen_notification_ids_$empId';
  static String _clearedKey(String empId) => 'cleared_notification_ids_$empId';

  static Future<Set<String>> _getIdSet(SharedPreferences prefs, String key) async {
    return (prefs.getStringList(key) ?? const <String>[]).toSet();
  }

  static Future<void> _saveIdSet(
      SharedPreferences prefs, String key, Set<String> ids) async {
    await prefs.setStringList(key, ids.toList());
  }

  static List<dynamic> _extractList(dynamic decoded, List<String> keys) {
    dynamic current = decoded;
    for (int i = 0; i < 4; i++) {
      if (current is List) return current;
      if (current is Map<String, dynamic>) {
        dynamic next;
        for (final k in keys) {
          if (current[k] != null) {
            next = current[k];
            break;
          }
        }
        next ??= current['data'];
        if (next == null) break;
        current = next;
      } else {
        break;
      }
    }
    return current is List ? current : const [];
  }

  static Future<List<AppNotification>> fetchAllNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await AuthSession.getToken(prefs);
    if (token == null || token.isEmpty) return const [];

    final empId = (prefs.getString('emp_id') ?? 'user').trim();
    final seenIds = await _getIdSet(prefs, _seenKey(empId));
    final clearedIds = await _getIdSet(prefs, _clearedKey(empId));

    final headers = {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };

    final results = await Future.wait([
      http.get(Uri.parse(ApiConstants.announcements), headers: headers)
          .timeout(_timeout)
          .catchError((_) => http.Response('', 500)),
      http.get(Uri.parse('${ApiConstants.leaves}/my'), headers: headers)
          .timeout(_timeout)
          .catchError((_) => http.Response('', 500)),
      http.get(Uri.parse('${ApiConstants.wfh}/my'), headers: headers)
          .timeout(_timeout)
          .catchError((_) => http.Response('', 500)),
      http.get(Uri.parse('${ApiConstants.tasks}/my-tasks'), headers: headers)
          .timeout(_timeout)
          .catchError((_) => http.Response('', 500)),
      http.get(Uri.parse('${ApiConstants.chat}/channels'), headers: headers)
          .timeout(_timeout)
          .catchError((_) => http.Response('', 500)),
    ]);

    final items = <AppNotification>[];

    // 1. Announcements
    if (results[0].statusCode >= 200 && results[0].statusCode < 300) {
      try {
        final decoded = jsonDecode(results[0].body.trim().replaceFirst(RegExp(r'^\ufeff'), ''));
        final list = _extractList(decoded, const ['announcements', 'items']);
        for (final raw in list.whereType<Map<String, dynamic>>()) {
          final id = 'ann_${raw['id'] ?? raw['title']}';
          if (clearedIds.contains(id)) continue;
          final rawDate = (raw['published_on'] ?? raw['publishedOn'] ?? raw['createdAt'] ?? raw['created_at'] ?? '').toString();
          items.add(AppNotification(
            id: id,
            title: (raw['title'] ?? 'Company Announcement').toString(),
            body: (raw['body'] ?? raw['content'] ?? raw['description'] ?? '').toString(),
            category: NotificationCategory.news,
            badgeText: 'Announcement',
            timestamp: DateTime.tryParse(rawDate) ?? DateTime.now(),
            isSeen: seenIds.contains(id),
          ));
        }
      } catch (_) {}
    }

    // 2. Leaves (Approved / Rejected / Pending)
    if (results[1].statusCode >= 200 && results[1].statusCode < 300) {
      try {
        final decoded = jsonDecode(results[1].body.trim().replaceFirst(RegExp(r'^\ufeff'), ''));
        final list = _extractList(decoded, const ['leaves', 'requests', 'history']);
        for (final raw in list.whereType<Map<String, dynamic>>()) {
          final status = (raw['status'] ?? 'Pending').toString().trim();
          final lower = status.toLowerCase();
          if (lower != 'approved' && lower != 'rejected') continue;
          final rawId = (raw['id'] ?? raw['request_id'] ?? raw['startDate'] ?? '').toString();
          final id = 'leave_${rawId}_$lower';
          if (clearedIds.contains(id)) continue;
          final type = (raw['leaveType'] ?? raw['leave_type'] ?? 'Leave').toString();
          final start = (raw['startDate'] ?? raw['start_date'] ?? '').toString();
          final end = (raw['endDate'] ?? raw['end_date'] ?? start).toString();
          final rawDate = (raw['updatedAt'] ?? raw['updated_at'] ?? raw['createdAt'] ?? raw['created_at'] ?? '').toString();
          items.add(AppNotification(
            id: id,
            title: '$type ${lower == 'approved' ? 'Approved' : 'Rejected'}',
            body: 'Your $type request ($start to $end) was $lower.',
            category: NotificationCategory.leave,
            badgeText: lower == 'approved' ? 'Leave Approved' : 'Leave Rejected',
            timestamp: DateTime.tryParse(rawDate) ?? DateTime.now(),
            isSeen: seenIds.contains(id),
          ));
        }
      } catch (_) {}
    }

    // 3. Work From Home (Approved / Rejected)
    if (results[2].statusCode >= 200 && results[2].statusCode < 300) {
      try {
        final decoded = jsonDecode(results[2].body.trim().replaceFirst(RegExp(r'^\ufeff'), ''));
        final list = _extractList(decoded, const ['requests', 'wfhRequests']);
        for (final raw in list.whereType<Map<String, dynamic>>()) {
          final status = (raw['status'] ?? 'Pending').toString().trim();
          final lower = status.toLowerCase();
          if (lower != 'approved' && lower != 'rejected') continue;
          final rawId = (raw['id'] ?? raw['startDate'] ?? '').toString();
          final id = 'wfh_${rawId}_$lower';
          if (clearedIds.contains(id)) continue;
          final start = (raw['startDate'] ?? raw['start_date'] ?? '').toString();
          final end = (raw['endDate'] ?? raw['end_date'] ?? start).toString();
          final rawDate = (raw['updatedAt'] ?? raw['updated_at'] ?? raw['createdAt'] ?? '').toString();
          items.add(AppNotification(
            id: id,
            title: 'WFH ${lower == 'approved' ? 'Approved' : 'Rejected'}',
            body: 'Work From Home ($start to $end) has been $lower.',
            category: NotificationCategory.wfh,
            badgeText: lower == 'approved' ? 'WFH Approved' : 'WFH Rejected',
            timestamp: DateTime.tryParse(rawDate) ?? DateTime.now(),
            isSeen: seenIds.contains(id),
          ));
        }
      } catch (_) {}
    }

    // 4. Tasks Assigned & Verified
    if (results[3].statusCode >= 200 && results[3].statusCode < 300) {
      try {
        final decoded = jsonDecode(results[3].body.trim().replaceFirst(RegExp(r'^\ufeff'), ''));
        final list = _extractList(decoded, const ['tasks', 'assignedTasks', 'items']);
        for (final raw in list.whereType<Map<String, dynamic>>()) {
          final rawId = (raw['id'] ?? raw['task_id'] ?? raw['title'] ?? '').toString();
          final title = (raw['title'] ?? raw['task_title'] ?? 'Task').toString();
          final assigner = (raw['assignedByName'] ?? raw['assigned_by_name'] ?? raw['assignedBy'] ?? '').toString();
          final isVerified = raw['isVerified'] == true || raw['is_verified'] == 1 || raw['verified'] == true;
          final rawDate = (raw['updatedAt'] ?? raw['createdAt'] ?? raw['created_at'] ?? '').toString();

          if (isVerified) {
            final vid = 'task_ver_$rawId';
            if (!clearedIds.contains(vid)) {
              items.add(AppNotification(
                id: vid,
                title: 'Task Verified: $title',
                body: 'Your completed task "$title" has been verified.',
                category: NotificationCategory.task,
                badgeText: 'Task Verified',
                timestamp: DateTime.tryParse(rawDate) ?? DateTime.now(),
                isSeen: seenIds.contains(vid),
              ));
            }
          } else {
            final aid = 'task_asg_$rawId';
            if (!clearedIds.contains(aid)) {
              items.add(AppNotification(
                id: aid,
                title: 'Task Assigned: $title',
                body: assigner.isNotEmpty
                    ? 'Assigned to you by $assigner.'
                    : 'A new task has been assigned to you.',
                category: NotificationCategory.task,
                badgeText: 'Task Assigned',
                timestamp: DateTime.tryParse(rawDate) ?? DateTime.now(),
                isSeen: seenIds.contains(aid),
              ));
            }
          }
        }
      } catch (_) {}
    }

    // 5. Chats (Unread or recent incoming messages)
    if (results[4].statusCode >= 200 && results[4].statusCode < 300) {
      try {
        final decoded = jsonDecode(results[4].body.trim().replaceFirst(RegExp(r'^\ufeff'), ''));
        final list = _extractList(decoded, const ['recentChats', 'recent', 'channels']);
        for (final raw in list.whereType<Map<String, dynamic>>()) {
          final unread = int.tryParse((raw['unreadCount'] ?? 0).toString()) ?? 0;
          final lastMsg = (raw['lastMessage'] ?? '').toString().trim();
          if (unread <= 0 && lastMsg.isEmpty) continue;
          final chId = (raw['id'] ?? raw['channelId'] ?? '').toString();
          final rawTime = (raw['lastMessageCreatedAt'] ?? raw['lastMessageRaw'] ?? '').toString();
          final id = 'chat_${chId}_$rawTime';
          if (clearedIds.contains(id)) continue;
          final name = (raw['name'] ?? 'Team Chat').toString();
          items.add(AppNotification(
            id: id,
            title: unread > 0 ? 'New message from $name ($unread)' : 'Chat: $name',
            body: lastMsg.isNotEmpty ? lastMsg : 'You have a new message.',
            category: NotificationCategory.chat,
            badgeText: 'Chat Message',
            timestamp: DateTime.tryParse(rawTime) ?? DateTime.now(),
            isSeen: seenIds.contains(id),
          ));
        }
      } catch (_) {}
    }

    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items;
  }

  static Future<int> getUnreadCount({bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _lastUnreadFetchAt != null &&
        now.difference(_lastUnreadFetchAt!) < const Duration(minutes: 3)) {
      return _cachedUnreadCount;
    }
    final all = await fetchAllNotifications();
    _cachedUnreadCount = all.where((n) => !n.isSeen).length;
    _lastUnreadFetchAt = now;
    return _cachedUnreadCount;
  }

  static Future<void> markAllSeen(List<AppNotification> items) async {
    _cachedUnreadCount = 0;
    _lastUnreadFetchAt = DateTime.now();
    if (items.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final empId = (prefs.getString('emp_id') ?? 'user').trim();
    final seenIds = await _getIdSet(prefs, _seenKey(empId));
    seenIds.addAll(items.map((e) => e.id));
    await _saveIdSet(prefs, _seenKey(empId), seenIds);
  }

  static Future<void> clearNotification(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final empId = (prefs.getString('emp_id') ?? 'user').trim();
    final clearedIds = await _getIdSet(prefs, _clearedKey(empId));
    clearedIds.add(id);
    await _saveIdSet(prefs, _clearedKey(empId), clearedIds);
  }

  static Future<void> clearAll(List<AppNotification> items) async {
    if (items.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final empId = (prefs.getString('emp_id') ?? 'user').trim();
    final clearedIds = await _getIdSet(prefs, _clearedKey(empId));
    clearedIds.addAll(items.map((e) => e.id));
    await _saveIdSet(prefs, _clearedKey(empId), clearedIds);
  }
}

// =============================================================================
// NOTIFICATIONS SCREEN (PRESERVING AnnouncementsScreen SYMBOL)
// =============================================================================

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<AppNotification> _all = [];
  NotificationCategory _selectedCategory = NotificationCategory.all;
  String _searchQuery = '';
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await NotificationCenterService.fetchAllNotifications();
      if (!mounted) return;
      // Once opened and seen, mark all seen so they never re-trigger the alert badge.
      await NotificationCenterService.markAllSeen(list);
      if (!mounted) return;
      setState(() {
        _all = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Failed to load notifications.';
        _isLoading = false;
      });
    }
  }

  List<AppNotification> get _filtered {
    final q = _searchQuery.trim().toLowerCase();
    return _all.where((n) {
      if (_selectedCategory != NotificationCategory.all &&
          n.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.body.toLowerCase().contains(q) ||
          n.badgeText.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _clearSingle(AppNotification item) async {
    setState(() => _all.removeWhere((n) => n.id == item.id));
    await NotificationCenterService.clearNotification(item.id);
  }

  Future<void> _clearAll() async {
    final current = List<AppNotification>.from(_all);
    if (current.isEmpty) return;
    setState(() => _all.clear());
    await NotificationCenterService.clearAll(current);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'All notifications cleared.',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        backgroundColor: kPrimaryGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  (IconData icon, Color color, Color bg) _styleFor(AppNotification n) {
    switch (n.category) {
      case NotificationCategory.leave:
        final approved = n.badgeText.toLowerCase().contains('approved');
        return (
          approved ? Icons.event_available_rounded : Icons.event_busy_rounded,
          approved ? const Color(0xFF065F46) : const Color(0xFFBE123C),
          approved ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
        );
      case NotificationCategory.wfh:
        final approved = n.badgeText.toLowerCase().contains('approved');
        return (
          Icons.home_work_rounded,
          approved ? const Color(0xFF135D58) : const Color(0xFFBE123C),
          approved ? const Color(0xFFF0FDFA) : const Color(0xFFFFF1F2),
        );
      case NotificationCategory.task:
        final verified = n.badgeText.toLowerCase().contains('verified');
        return (
          verified ? Icons.verified_rounded : Icons.assignment_turned_in_rounded,
          verified ? const Color(0xFF065F46) : const Color(0xFF1D4ED8),
          verified ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF),
        );
      case NotificationCategory.chat:
        return (
          Icons.chat_bubble_rounded,
          kPrimaryGreen,
          const Color(0xFFECFDF5),
        );
      case NotificationCategory.news:
      case NotificationCategory.all:
        return (
          Icons.campaign_rounded,
          const Color(0xFFB45309),
          const Color(0xFFFFFBEB),
        );
    }
  }

  void _openDetail(AppNotification item) {
    final (icon, color, bg) = _styleFor(item);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.badgeText.toUpperCase(),
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                        Text(
                          DateFormat('dd MMM yyyy • hh:mm a')
                              .format(item.timestamp),
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            color: kTextMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                item.title,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: kTextDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.body,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: const Color(0xFF475569),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _clearSingle(item);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFBE123C),
                        side: const BorderSide(color: Color(0xFFFECDD3)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kPrimaryGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      body: SafeArea(
        child: RefreshIndicator(
          color: kPrimaryGreen,
          onRefresh: _loadNotifications,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          InkWell(
                            onTap: () => Navigator.pop(context),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Colors.black.withValues(alpha: 0.05)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.arrow_back_rounded,
                                      size: 16, color: kTextDark),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Back',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: kTextDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_all.isNotEmpty)
                            TextButton.icon(
                              onPressed: _clearAll,
                              icon: const Icon(Icons.clear_all_rounded,
                                  size: 18, color: Color(0xFFBE123C)),
                              label: Text(
                                'Clear All',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFBE123C),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Notifications',
                        style: GoogleFonts.inter(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: kTextDark,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Leaves, WFH, tasks, team chats & announcements.',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: kTextMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: GoogleFonts.inter(fontSize: 14, color: kTextDark),
                    decoration: InputDecoration(
                      hintText: 'Search notifications...',
                      hintStyle: GoogleFonts.inter(color: kTextMuted, fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded,
                          color: kTextMuted, size: 19),
                      filled: true,
                      fillColor: Colors.white,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 44,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: NotificationCategory.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final cat = NotificationCategory.values[idx];
                      final selected = _selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(cat.label),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                        selectedColor: kPrimaryGreen,
                        backgroundColor: Colors.white,
                        labelStyle: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : kTextDark,
                        ),
                        showCheckmark: false,
                      );
                    },
                  ),
                ),
              ),
              if (_isLoading)
                const SliverToBoxAdapter(
                  child: ListCardsSkeleton(count: 4, cardHeight: 96),
                )
              else if (_errorMessage != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off_rounded,
                            size: 46, color: Colors.black26),
                        const SizedBox(height: 12),
                        Text(_errorMessage!,
                            style: GoogleFonts.inter(color: kTextMuted)),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadNotifications,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: kPrimaryGreen),
                          child: const Text('Retry',
                              style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                )
              else if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.notifications_off_outlined,
                            size: 54, color: Colors.black12),
                        const SizedBox(height: 12),
                        Text(
                          'You are all caught up!',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: kTextMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = filtered[index];
                        final (icon, color, bg) = _styleFor(item);
                        return Dismissible(
                          key: ValueKey(item.id),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => _clearSingle(item),
                          background: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.only(right: 20),
                            alignment: Alignment.centerRight,
                            decoration: BoxDecoration(
                              color: const Color(0xFFBE123C),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(Icons.delete_outline_rounded,
                                color: Colors.white),
                          ),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: !item.isSeen
                                    ? kPrimaryGreen.withValues(alpha: 0.35)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: InkWell(
                              onTap: () => _openDetail(item),
                              borderRadius: BorderRadius.circular(18),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: bg,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(icon, color: color, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: bg,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  item.badgeText,
                                                  style: GoogleFonts.inter(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: color,
                                                  ),
                                                ),
                                              ),
                                              const Spacer(),
                                              Text(
                                                DateFormat('dd MMM')
                                                    .format(item.timestamp),
                                                style: GoogleFonts.inter(
                                                  fontSize: 10.5,
                                                  color: kTextMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            item.title,
                                            style: GoogleFonts.inter(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: kTextDark,
                                            ),
                                          ),
                                          if (item.body.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              item.body,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.inter(
                                                fontSize: 12,
                                                color: const Color(0xFF64748B),
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () => _clearSingle(item),
                                      tooltip: 'Clear',
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: kTextMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                      childCount: filtered.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
