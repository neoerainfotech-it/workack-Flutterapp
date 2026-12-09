import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';
import 'auth_session.dart';
import 'task_model.dart';

class TaskApiService {
  TaskApiService._();

  static const String baseUrl = ApiConstants.tasks;

  static const Duration _timeout = Duration(seconds: 15);

  static Future<({String token, String empId, String companyId, String fullName})>
      _readAuthContext() async {
    final prefs = await SharedPreferences.getInstance();
    final token = (prefs.getString(ApiConstants.tokenKey) ??
            prefs.getString('token') ??
            prefs.getString('auth_token') ??
            prefs.getString('access_token') ??
            '')
        .trim();

    return (
      token: token,
      empId: (prefs.getString('emp_id') ?? '').trim(),
      companyId: (prefs.getString('company_id') ?? '0').trim(),
      fullName: (prefs.getString('full_name') ?? '').trim(),
    );
  }

  static Map<String, String> _buildHeaders(
    String token, {
    bool includeJsonContentType = false,
  }) {
    return {
      'Accept': 'application/json',
      if (includeJsonContentType) 'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static dynamic _decodeBody(http.Response response, String actionLabel) {
    final cleanBody = response.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    dynamic decoded;
    if (cleanBody.isNotEmpty) {
      try {
        decoded = jsonDecode(cleanBody);
      } catch (_) {
        decoded = null;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String? serverMessage;
      if (decoded is Map<String, dynamic>) {
        serverMessage =
            (decoded['message'] ?? decoded['error'])?.toString().trim();
      }
      if (response.statusCode == 401) {
        throw UnauthorizedException(
          serverMessage != null && serverMessage.isNotEmpty
              ? serverMessage
              : 'Session expired. Please log in again.',
        );
      }
      throw Exception(
        serverMessage != null && serverMessage.isNotEmpty
            ? serverMessage
            : 'Failed to $actionLabel (HTTP ${response.statusCode})',
      );
    }

    if (decoded is Map<String, dynamic> &&
        decoded['status']?.toString().toLowerCase() == 'error') {
      final msg =
          (decoded['message'] ?? decoded['error'])?.toString().trim() ??
              'Failed to $actionLabel';
      throw Exception(msg);
    }

    return decoded;
  }

  static List<dynamic> _extractListPayload(dynamic decoded) {
    dynamic current = decoded;
    for (int i = 0; i < 4; i++) {
      if (current is List) return current;
      if (current is Map<String, dynamic>) {
        final next = current['tasks'] ??
            current['assignedTasks'] ??
            current['items'] ??
            current['data'];
        if (next == null) break;
        current = next;
      } else {
        break;
      }
    }
    return current is List ? current : const [];
  }

  static Map<String, dynamic>? _extractMapPayload(
    dynamic decoded, {
    String? preferredKey,
  }) {
    if (decoded is Map<String, dynamic>) {
      if (preferredKey != null &&
          decoded[preferredKey] is Map<String, dynamic>) {
        return decoded[preferredKey] as Map<String, dynamic>;
      }
      if (decoded['data'] is Map<String, dynamic>) {
        return decoded['data'] as Map<String, dynamic>;
      }
      return decoded;
    }
    return null;
  }

  static Future<List<TaskItem>> getMyTasks() async {
    final auth = await _readAuthContext();
    if (auth.token.isEmpty) {
      throw const UnauthorizedException();
    }
    final uri = Uri.parse('$baseUrl/my-tasks');

    final response = await http
        .get(uri, headers: _buildHeaders(auth.token))
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'load tasks');
    final records = _extractListPayload(decoded);
    return records
        .whereType<Map<String, dynamic>>()
        .map(TaskItem.fromJson)
        .toList();
  }

  static Future<TaskItem> updateTaskStatus({
    required String taskId,
    required String status,
    int? progress,
    String? blockedReason,
    bool clearBlockedReason = false,
  }) async {
    final auth = await _readAuthContext();
    final uri = Uri.parse('$baseUrl/$taskId/status');
    final payload = <String, dynamic>{
      'status': status,
      if (progress != null) 'progress': progress.clamp(0, 100),
      if (blockedReason != null && blockedReason.isNotEmpty)
        'blockedReason': blockedReason,
      if (clearBlockedReason) 'blockedReason': null,
    };

    final response = await http
        .patch(
          uri,
          headers: _buildHeaders(auth.token, includeJsonContentType: true),
          body: jsonEncode(payload),
        )
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'update task status');
    final data = _extractMapPayload(decoded, preferredKey: 'task');
    if (data != null &&
        (data.containsKey('id') ||
            data.containsKey('task_id') ||
            data.containsKey('title') ||
            data.containsKey('task_title'))) {
      return TaskItem.fromJson(data);
    }

    throw Exception('Unexpected server response when updating task status');
  }

  static Future<TaskItem> updateTaskProgress({
    required String taskId,
    required int progress,
    String? status,
  }) async {
    final auth = await _readAuthContext();
    final uri = Uri.parse('$baseUrl/$taskId/progress');
    final payload = <String, dynamic>{
      'progress': progress.clamp(0, 100),
    };

    final response = await http
        .patch(
          uri,
          headers: _buildHeaders(auth.token, includeJsonContentType: true),
          body: jsonEncode(payload),
        )
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'update task progress');
    final data = _extractMapPayload(decoded, preferredKey: 'task');
    if (data != null &&
        (data.containsKey('id') ||
            data.containsKey('task_id') ||
            data.containsKey('title') ||
            data.containsKey('task_title'))) {
      return TaskItem.fromJson(data);
    }

    throw Exception('Unexpected server response when updating task progress');
  }

  static Future<TaskComment> addComment({
    required String taskId,
    required String message,
  }) async {
    final auth = await _readAuthContext();
    final author = auth.fullName.isNotEmpty ? auth.fullName : 'Employee';
    final uri = Uri.parse('$baseUrl/$taskId/comments');

    final response = await http
        .post(
          uri,
          headers: _buildHeaders(auth.token, includeJsonContentType: true),
          body: jsonEncode({
            if (auth.empId.isNotEmpty) 'emp_id': auth.empId,
            if (auth.companyId.isNotEmpty) 'company_id': auth.companyId,
            'author': author,
            'message': message.trim(),
          }),
        )
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'add comment');
    final data = _extractMapPayload(decoded, preferredKey: 'comment');
    if (data != null &&
        (data.containsKey('message') || data.containsKey('comment'))) {
      return TaskComment.fromJson(data);
    }

    return TaskComment(
      id: 'cmt_${DateTime.now().millisecondsSinceEpoch}',
      author: author,
      role: 'Employee',
      message: message.trim(),
      timestamp: 'Just now',
    );
  }

  static Future<TaskItem> verifyTask({
    required String taskId,
    bool verified = true,
  }) async {
    final auth = await _readAuthContext();
    final hdrs = _buildHeaders(auth.token, includeJsonContentType: true);

    var response = await http
        .patch(
          Uri.parse('$baseUrl/$taskId/verify'),
          headers: hdrs,
          body: jsonEncode({'verified': verified, 'isVerified': verified}),
        )
        .timeout(_timeout);

    if (response.statusCode == 404 || response.statusCode == 405) {
      response = await http
          .patch(
            Uri.parse('$baseUrl/$taskId/status'),
            headers: hdrs,
            body: jsonEncode({
              'status': 'Completed',
              'verified': verified,
              'isVerified': verified,
            }),
          )
          .timeout(_timeout);
    }

    final decoded = _decodeBody(response, 'verify task');
    final data = _extractMapPayload(decoded, preferredKey: 'task');
    if (data != null &&
        (data.containsKey('id') ||
            data.containsKey('task_id') ||
            data.containsKey('title') ||
            data.containsKey('task_title'))) {
      return TaskItem.fromJson(data);
    }

    throw Exception('Unexpected server response when verifying task');
  }

  static Future<TaskItem> createTask({
    required String title,
    String description = '',
    String priority = 'Medium',
    String project = 'General',
    String sprint = '',
    String? dueDate,
  }) async {
    final auth = await _readAuthContext();
    final response = await http
        .post(
          Uri.parse(baseUrl),
          headers: _buildHeaders(auth.token, includeJsonContentType: true),
          body: jsonEncode({
            if (auth.empId.isNotEmpty) 'emp_id': auth.empId,
            if (auth.companyId.isNotEmpty) 'company_id': auth.companyId,
            'title': title.trim(),
            'description': description.trim(),
            'status': 'Todo',
            'priority': priority,
            'project': project.trim().isEmpty ? 'General' : project.trim(),
            'sprint': sprint.trim(),
            if (dueDate != null && dueDate.isNotEmpty) 'due_date': dueDate,
          }),
        )
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'create task');
    final data = _extractMapPayload(decoded, preferredKey: 'task');
    if (data != null &&
        (data.containsKey('id') ||
            data.containsKey('task_id') ||
            data.containsKey('title') ||
            data.containsKey('task_title'))) {
      return TaskItem.fromJson(data);
    }

    throw Exception('Unexpected server response when creating task');
  }
}
