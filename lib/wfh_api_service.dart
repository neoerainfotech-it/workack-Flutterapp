import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_constants.dart';
import 'auth_session.dart';
import 'wfh_model.dart';

class WfhApiService {
  WfhApiService._();

  static const String baseUrl = ApiConstants.wfh;

  static const Duration _timeout = Duration(seconds: 15);

  static Future<Map<String, String>> _buildHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = (prefs.getString(ApiConstants.tokenKey) ??
            prefs.getString('token') ??
            prefs.getString('auth_token') ??
            prefs.getString('access_token') ??
            '')
        .trim();
    final empId = (prefs.getString('emp_id') ?? '').trim();
    final companyId = (prefs.getString('company_id') ?? '').trim();

    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (empId.isNotEmpty) 'X-Employee-Id': empId,
      if (companyId.isNotEmpty) 'X-Company-Id': companyId,
    };
  }

  static dynamic _decodeBody(http.Response response, String fallbackMessage) {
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
      String? msg;
      if (decoded is Map) {
        final rawMsg = decoded['message'];
        if (rawMsg != null && rawMsg.toString().trim().isNotEmpty) {
          msg = rawMsg.toString().trim();
        } else if (decoded['error'] is Map &&
            decoded['error']['message'] != null) {
          msg = decoded['error']['message'].toString().trim();
        } else if (decoded['error'] != null &&
            decoded['error'].toString().trim().isNotEmpty) {
          msg = decoded['error'].toString().trim();
        } else if (decoded['errors'] is List &&
            (decoded['errors'] as List).isNotEmpty) {
          msg = (decoded['errors'] as List)
              .map((e) =>
                  e is Map ? (e['message'] ?? e['msg'] ?? e).toString() : e.toString())
              .join(', ')
              .trim();
        }
      }
      if (response.statusCode == 401) {
        throw UnauthorizedException(
          (msg != null && msg.isNotEmpty)
              ? msg
              : 'Session expired. Please log in again.',
        );
      }
      throw Exception(
        (msg != null && msg.isNotEmpty)
            ? msg
            : '$fallbackMessage (${response.statusCode})',
      );
    }

    if (decoded is Map &&
        (decoded['success'] == false ||
            decoded['status']?.toString().toLowerCase() == 'error')) {
      final msg =
          (decoded['message'] ?? decoded['error'])?.toString().trim() ??
              fallbackMessage;
      throw Exception(msg.isNotEmpty ? msg : fallbackMessage);
    }

    return decoded;
  }

  /// GET /my
  static Future<WfhDashboardData> getMyWfh() async {
    final headers = await _buildHeaders();
    if (!headers.containsKey('Authorization')) {
      throw const UnauthorizedException();
    }
    final response = await http
        .get(Uri.parse('$baseUrl/my'), headers: headers)
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'Failed to load WFH data');
    Map<String, dynamic> root =
        decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    if (root['data'] is Map<String, dynamic>) {
      root = root['data'] as Map<String, dynamic>;
    }

    final rawReqs = root['requests'] ?? root['wfhRequests'] ?? root['data'] ?? [];
    final requests = rawReqs is List
        ? rawReqs
            .whereType<Map<String, dynamic>>()
            .map(WfhRequest.fromJson)
            .toList()
        : <WfhRequest>[];

    final statsMap = root['stats'] is Map<String, dynamic>
        ? root['stats'] as Map<String, dynamic>
        : <String, dynamic>{};

    final rawCal = root['calendarDays'] ?? root['calendar_days'] ?? [];
    final calendarDays = rawCal is List
        ? rawCal
            .whereType<Map<String, dynamic>>()
            .map(WfhCalendarDay.fromJson)
            .toList()
        : <WfhCalendarDay>[];

    return WfhDashboardData(
      requests: requests,
      stats: WfhStats.fromJson(statsMap),
      calendarDays: calendarDays,
      joiningDate: root['joiningDate']?.toString() ??
          root['date_of_joining']?.toString(),
    );
  }

  /// Fetches date ranges of APPROVED leaves (Rejected / Cancelled leaves do NOT block WFH).
  static Future<List<({DateTime start, DateTime end})>> getApprovedLeaveRanges() async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .get(Uri.parse('${ApiConstants.leaves}/my'), headers: headers)
          .timeout(_timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }
      final clean = response.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
      if (clean.isEmpty) return const [];
      dynamic current = jsonDecode(clean);
      for (int i = 0; i < 4; i++) {
        if (current is List) break;
        if (current is Map<String, dynamic>) {
          final next = current['leaves'] ??
              current['requests'] ??
              current['history'] ??
              current['records'] ??
              current['data'];
          if (next == null) break;
          current = next;
        } else {
          break;
        }
      }
      if (current is! List) return const [];

      final ranges = <({DateTime start, DateTime end})>[];
      for (final item in current.whereType<Map<String, dynamic>>()) {
        final status = (item['status'] ?? '').toString().trim().toLowerCase();
        if (status != 'approved') continue;

        final rawStart = (item['startDateRaw'] ??
                item['startDate'] ??
                item['start_date'] ??
                item['fromDate'] ??
                item['from_date'] ??
                '')
            .toString();
        final rawEnd = (item['endDateRaw'] ??
                item['endDate'] ??
                item['end_date'] ??
                item['toDate'] ??
                item['to_date'] ??
                rawStart)
            .toString();

        final s = DateTime.tryParse(rawStart);
        final e = DateTime.tryParse(rawEnd) ?? s;
        if (s != null && e != null) {
          ranges.add((
            start: DateTime(s.year, s.month, s.day),
            end: DateTime(e.year, e.month, e.day),
          ));
        }
      }
      return ranges;
    } catch (_) {
      return const [];
    }
  }

  static bool hasApprovedLeaveConflict(
    DateTime start,
    DateTime end,
    List<({DateTime start, DateTime end})> approvedLeaves,
  ) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    for (final leave in approvedLeaves) {
      if (!e.isBefore(leave.start) && !s.isAfter(leave.end)) {
        return true;
      }
    }
    return false;
  }

  /// POST ${ApiConstants.wfh}
  static Future<void> submitWfhRequest({
    required String startDate,
    required String endDate,
    required String location,
    required String reason,
  }) async {
    final s = DateTime.tryParse(startDate);
    final e = DateTime.tryParse(endDate) ?? s;
    if (s != null && e != null) {
      final approvedLeaves = await getApprovedLeaveRanges();
      if (hasApprovedLeaveConflict(s, e, approvedLeaves)) {
        throw Exception(
          'Work From Home is not allowed on dates with an Approved leave.',
        );
      }
    }

    final headers = await _buildHeaders();
    final resolvedLocation =
        location.trim().isEmpty ? 'Home Office' : location.trim();
    final response = await http
        .post(
          Uri.parse(ApiConstants.wfh),
          headers: headers,
          body: jsonEncode({
            'startDate': startDate,
            'endDate': endDate,
            'location': resolvedLocation,
            'reason': reason.trim(),
          }),
        )
        .timeout(_timeout);

    _decodeBody(response, 'Failed to submit WFH request');
  }

  /// PATCH /:id/cancel
  static Future<void> cancelWfhRequest(String requestId) async {
    final headers = await _buildHeaders();
    final response = await http
        .patch(
          Uri.parse('$baseUrl/$requestId/cancel'),
          headers: headers,
        )
        .timeout(_timeout);

    _decodeBody(response, 'Failed to cancel WFH request');
  }
}
