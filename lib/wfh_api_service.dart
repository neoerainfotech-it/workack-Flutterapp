import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'wfh_model.dart';

class WfhApiService {
  WfhApiService._();

  static const String baseUrl =
      'https://workack.com/HRMS-Workack/api_proxy.php/api/hrms/wfh';

  static const Duration _timeout = Duration(seconds: 15);

  static Future<Map<String, String>> _buildHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = (prefs.getString('jwt_token') ??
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
      String msg = '$fallbackMessage (${response.statusCode})';
      if (decoded is Map && decoded['message'] != null) {
        msg = decoded['message'].toString();
      } else if (decoded is Map && decoded['error'] != null) {
        msg = decoded['error'].toString();
      }
      throw Exception(msg);
    }

    if (decoded is Map &&
        decoded['status']?.toString().toLowerCase() == 'error') {
      final msg =
          (decoded['message'] ?? decoded['error'])?.toString().trim() ??
              fallbackMessage;
      throw Exception(msg);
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

  /// POST /apply
  static Future<void> submitWfhRequest({
    required String startDate,
    required String endDate,
    required String location,
    required String reason,
  }) async {
    final headers = await _buildHeaders();
    final response = await http
        .post(
          Uri.parse('$baseUrl/apply'),
          headers: headers,
          body: jsonEncode({
            'startDate': startDate,
            'endDate': endDate,
            'location': location.trim().isEmpty ? 'Home Office' : location.trim(),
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
