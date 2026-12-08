import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_constants.dart';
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
    final response = await http
        .get(Uri.parse('$baseUrl/my'), headers: headers)
        .timeout(_timeout);

    final decoded = _decodeBody(response, 'Failed to load WFH data');
    final Map<String, dynamic> root =
        decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};

    final rawReqs = root['requests'] ?? root['data'] ?? [];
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

  /// POST ${ApiConstants.wfh}
  static Future<void> submitWfhRequest({
    required String startDate,
    required String endDate,
    required String location,
    required String reason,
  }) async {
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
