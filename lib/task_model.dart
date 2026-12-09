import 'package:flutter/material.dart';

class TaskComment {
  final String id;
  final String author;
  final String role;
  final String message;
  final String timestamp;

  TaskComment({
    required this.id,
    required this.author,
    required this.role,
    required this.message,
    required this.timestamp,
  });

  factory TaskComment.fromJson(Map<String, dynamic> json) {
    return TaskComment(
      id: (json['id'] ?? 'cmt_${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      author:
          (json['author'] ?? json['author_name'] ?? 'Team Member').toString(),
      role: (json['role'] ?? json['designation'] ?? 'Employee').toString(),
      message: (json['message'] ?? json['comment'] ?? '').toString(),
      timestamp:
          (json['timestamp'] ?? json['created_at'] ?? 'Just now').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'author': author,
        'role': role,
        'message': message,
        'timestamp': timestamp,
      };
}

class DeadlineBadgeInfo {
  final String text;
  final Color textColor;
  final Color bgColor;
  final Color borderColor;
  final bool isUrgent;

  const DeadlineBadgeInfo({
    required this.text,
    required this.textColor,
    required this.bgColor,
    required this.borderColor,
    this.isUrgent = false,
  });
}

class TaskItem {
  final String id;
  final String title;
  final String description;
  final String status; // 'Todo' | 'In Progress' | 'Completed' | 'Blocked'
  final String priority; // 'Urgent' | 'High' | 'Medium' | 'Low'
  final String project;
  final String sprint;
  final int progress;
  final String? dueDate;
  final String? deadlineTimestamp;
  final String? blockedReason;
<<<<<<< HEAD
  final String assignedBy;
  final String assignedTo;
  final bool isVerified;
  final String verifiedBy;
  final String? verifiedAt;
=======
  final String assignedByName;
  final String assignedByRole;
  final String assigneeName;
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
  final List<TaskComment> comments;

  TaskItem({
    required this.id,
    required this.title,
    this.description = '',
    this.status = 'Todo',
    this.priority = 'Medium',
    this.project = 'General',
    this.sprint = '',
    this.progress = 0,
    this.dueDate,
    this.deadlineTimestamp,
    this.blockedReason,
<<<<<<< HEAD
    this.assignedBy = '',
    this.assignedTo = '',
    this.isVerified = false,
    this.verifiedBy = '',
    this.verifiedAt,
=======
    this.assignedByName = '',
    this.assignedByRole = '',
    this.assigneeName = '',
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
    this.comments = const [],
  });

  String get assignerInitials {
    final parts = assignedByName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static String _pickNonEmpty(List<dynamic> candidates) {
    for (final raw in candidates) {
      if (raw == null) continue;
      final str = raw.toString().trim();
      if (str.isNotEmpty && str != 'null') return str;
    }
    return '';
  }

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    final rawComments = json['comments'];
    final parsedComments = rawComments is List
        ? rawComments
            .whereType<Map<String, dynamic>>()
            .map(TaskComment.fromJson)
            .toList()
        : <TaskComment>[];

<<<<<<< HEAD
    final rawStatus = (json['status'] ?? 'Todo').toString();
    final rawVerified = json['isVerified'] ?? json['is_verified'] ?? json['verified'];
    final verStatus = (json['verificationStatus'] ?? json['verification_status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final isVerified = rawVerified == true ||
        rawVerified == 1 ||
        rawVerified?.toString() == '1' ||
        rawVerified?.toString().toLowerCase() == 'true' ||
        verStatus == 'verified' ||
        rawStatus.trim().toLowerCase() == 'verified';
=======
    final Map<String, dynamic>? assignedByMap =
        json['assignedBy'] is Map<String, dynamic>
            ? json['assignedBy'] as Map<String, dynamic>
            : (json['assigned_by'] is Map<String, dynamic>
                ? json['assigned_by'] as Map<String, dynamic>
                : (json['creator'] is Map<String, dynamic>
                    ? json['creator'] as Map<String, dynamic>
                    : null));

    final Map<String, dynamic>? assigneeMap =
        json['assignee'] is Map<String, dynamic>
            ? json['assignee'] as Map<String, dynamic>
            : (json['assignedTo'] is Map<String, dynamic>
                ? json['assignedTo'] as Map<String, dynamic>
                : (json['assigned_to'] is Map<String, dynamic>
                    ? json['assigned_to'] as Map<String, dynamic>
                    : null));

    final resolvedAssignerName = _pickNonEmpty([
      json['assigned_by_name'],
      json['assignedByName'],
      json['creator_name'],
      json['creatorName'],
      json['created_by_name'],
      json['createdByName'],
      assignedByMap?['full_name'],
      assignedByMap?['fullName'],
      assignedByMap?['name'],
      if (json['assignedBy'] is String) json['assignedBy'],
      if (json['assigned_by'] is String) json['assigned_by'],
    ]);

    final resolvedAssignerRole = _pickNonEmpty([
      json['assigned_by_role'],
      json['assignedByRole'],
      json['creator_role'],
      json['creatorRole'],
      json['created_by_role'],
      json['createdByRole'],
      assignedByMap?['role_name'],
      assignedByMap?['roleName'],
      assignedByMap?['role'],
      assignedByMap?['designation'],
      assignedByMap?['job_title'],
    ]);

    final resolvedAssigneeName = _pickNonEmpty([
      json['assigned_to_name'],
      json['assignedToName'],
      json['assignee_name'],
      json['assigneeName'],
      assigneeMap?['full_name'],
      assigneeMap?['fullName'],
      assigneeMap?['name'],
      if (json['assignee'] is String) json['assignee'],
      if (json['assignedTo'] is String) json['assignedTo'],
    ]);
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23

    return TaskItem(
      id: (json['id'] ?? json['task_id'] ?? '').toString(),
      title: (json['title'] ?? json['task_title'] ?? 'Untitled Task').toString(),
      description: (json['description'] ?? '').toString(),
      status: isVerified && rawStatus.trim().toLowerCase() == 'verified'
          ? 'Completed'
          : _normalizeStatus(rawStatus),
      priority: _normalizePriority((json['priority'] ?? 'Medium').toString()),
      project:
          (json['project'] ?? json['project_name'] ?? 'General').toString(),
      sprint: (json['sprint'] ?? '').toString(),
      progress: int.tryParse((json['progress'] ?? 0).toString()) ?? 0,
      dueDate: json['dueDate']?.toString() ?? json['due_date']?.toString(),
      deadlineTimestamp: json['deadlineTimestamp']?.toString() ??
          json['deadline_timestamp']?.toString(),
      blockedReason:
          json['blockedReason']?.toString() ?? json['blocked_reason']?.toString(),
<<<<<<< HEAD
      assignedBy: (json['assignedByName'] ??
              json['assigned_by_name'] ??
              json['assignedBy'] ??
              json['assigned_by'] ??
              json['createdByName'] ??
              '')
          .toString(),
      assignedTo: (json['assignedToName'] ??
              json['assigned_to_name'] ??
              json['assigneeName'] ??
              json['assignedTo'] ??
              json['assigned_to'] ??
              '')
          .toString(),
      isVerified: isVerified,
      verifiedBy: (json['verifiedByName'] ??
              json['verified_by_name'] ??
              json['verifiedBy'] ??
              json['verified_by'] ??
              '')
          .toString(),
      verifiedAt: json['verifiedAt']?.toString() ?? json['verified_at']?.toString(),
=======
      assignedByName: resolvedAssignerName,
      assignedByRole: resolvedAssignerRole,
      assigneeName: resolvedAssigneeName,
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
      comments: parsedComments,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'status': status,
        'priority': priority,
        'project': project,
        'sprint': sprint,
        'progress': progress,
        'dueDate': dueDate,
        'deadlineTimestamp': deadlineTimestamp,
        'blockedReason': blockedReason,
<<<<<<< HEAD
        'assignedBy': assignedBy,
        'assignedTo': assignedTo,
        'isVerified': isVerified,
        'verifiedBy': verifiedBy,
        'verifiedAt': verifiedAt,
=======
        'assignedByName': assignedByName,
        'assignedByRole': assignedByRole,
        'assigneeName': assigneeName,
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
        'comments': comments.map((c) => c.toJson()).toList(),
      };

  TaskItem copyWith({
    String? id,
    String? title,
    String? description,
    String? status,
    String? priority,
    String? project,
    String? sprint,
    int? progress,
    String? dueDate,
    String? deadlineTimestamp,
    String? blockedReason,
    bool clearBlockedReason = false,
<<<<<<< HEAD
    String? assignedBy,
    String? assignedTo,
    bool? isVerified,
    String? verifiedBy,
    String? verifiedAt,
=======
    String? assignedByName,
    String? assignedByRole,
    String? assigneeName,
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
    List<TaskComment>? comments,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      project: project ?? this.project,
      sprint: sprint ?? this.sprint,
      progress: progress ?? this.progress,
      dueDate: dueDate ?? this.dueDate,
      deadlineTimestamp: deadlineTimestamp ?? this.deadlineTimestamp,
      blockedReason:
          clearBlockedReason ? null : (blockedReason ?? this.blockedReason),
<<<<<<< HEAD
      assignedBy: assignedBy ?? this.assignedBy,
      assignedTo: assignedTo ?? this.assignedTo,
      isVerified: isVerified ?? this.isVerified,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      verifiedAt: verifiedAt ?? this.verifiedAt,
=======
      assignedByName: assignedByName ?? this.assignedByName,
      assignedByRole: assignedByRole ?? this.assignedByRole,
      assigneeName: assigneeName ?? this.assigneeName,
>>>>>>> 62301b2aa6568e5ac07882d2379af63e38a60f23
      comments: comments ?? this.comments,
    );
  }

  static String _normalizeStatus(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'in progress':
      case 'in_progress':
        return 'In Progress';
      case 'completed':
      case 'done':
        return 'Completed';
      case 'blocked':
        return 'Blocked';
      default:
        return 'Todo';
    }
  }

  static String _normalizePriority(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'urgent':
        return 'Urgent';
      case 'high':
        return 'High';
      case 'low':
        return 'Low';
      default:
        return 'Medium';
    }
  }

  /// Mirrors calculateDeadlineBadge() from Task.jsx
  DeadlineBadgeInfo calculateDeadlineBadge() {
    if (status == 'Completed') {
      return const DeadlineBadgeInfo(
        text: 'Finalized',
        textColor: Color(0xFF065F46),
        bgColor: Color(0xFFD1FAE5),
        borderColor: Color(0xFF6EE7B7),
      );
    }

    DateTime? targetTime;
    if (deadlineTimestamp != null && deadlineTimestamp!.isNotEmpty) {
      targetTime = DateTime.tryParse(deadlineTimestamp!);
    } else if (dueDate != null && dueDate!.isNotEmpty) {
      targetTime = DateTime.tryParse('${dueDate!}T17:00:00');
    }

    if (targetTime == null) {
      return const DeadlineBadgeInfo(
        text: 'No Deadline',
        textColor: Color(0xFF64748B),
        bgColor: Color(0xFFF8FAFC),
        borderColor: Color(0xFFE2E8F0),
      );
    }

    final diff = targetTime.difference(DateTime.now());
    if (diff.isNegative || diff.inSeconds == 0) {
      return const DeadlineBadgeInfo(
        text: 'OVERDUE',
        textColor: Color(0xFFBE123C),
        bgColor: Color(0xFFFFE4E6),
        borderColor: Color(0xFFFDA4AF),
        isUrgent: true,
      );
    }

    final diffHours = diff.inMinutes / 60.0;
    if (diffHours <= 24) {
      return const DeadlineBadgeInfo(
        text: 'Due Today',
        textColor: Color(0xFF92400E),
        bgColor: Color(0xFFFEF3C7),
        borderColor: Color(0xFFFCD34D),
        isUrgent: true,
      );
    }
    if (diffHours <= 48) {
      return const DeadlineBadgeInfo(
        text: 'Due Tomorrow',
        textColor: Color(0xFFB45309),
        bgColor: Color(0xFFFFFBEB),
        borderColor: Color(0xFFFDE68A),
      );
    }
    final diffDays = (diffHours / 24).ceil();
    if (diffDays <= 5) {
      return DeadlineBadgeInfo(
        text: 'Due in ${diffDays}d',
        textColor: const Color(0xFF115E59),
        bgColor: const Color(0xFFF0FDFA),
        borderColor: const Color(0xFF99F6E4),
      );
    }
    return DeadlineBadgeInfo(
      text: 'Due ${dueDate ?? 'Soon'}',
      textColor: const Color(0xFF475569),
      bgColor: const Color(0xFFF1F5F9),
      borderColor: const Color(0xFFE2E8F0),
    );
  }
}
