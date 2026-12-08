import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';

// =============================================================================
// WORKACK DESIGN TOKENS
// =============================================================================

class _WorkackColors {
  static const Color primaryTeal = Color(0xFF135D58);
  static const Color emerald = Color(0xFF10B981);
  static const Color darkSlate = Color(0xFF0F172A);
  static const Color mutedSlate = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color subtleBorder = Color(0xFFEEF2F5);
  static const Color softBackground = Color(0xFFF8FAFC);

  static const Color emeraldBg = Color(0xFFECFDF5);
  static const Color emeraldText = Color(0xFF065F46);
  static const Color emeraldBorder = Color(0xFFA7F3D0);

  static const Color purpleBg = Color(0xFFF5F3FF);
  static const Color purpleText = Color(0xFF6D28D9);
  static const Color purpleBorder = Color(0xFFDDD6FE);

  static const Color amberBg = Color(0xFFFFFBEB);
  static const Color amberText = Color(0xFF92400E);
  static const Color amberBorder = Color(0xFFFDE68A);
  static const Color amberBar = Color(0xFFF59E0B);

  static const Color roseBg = Color(0xFFFFF1F2);
  static const Color roseText = Color(0xFFBE123C);
  static const Color roseBorder = Color(0xFFFECDD3);

  static const Color blueText = Color(0xFF1D4ED8);
  static const Color blueBar = Color(0xFF3B82F6);

  static const Color orangeBg = Color(0xFFFFF7ED);
  static const Color orangeText = Color(0xFFC2410C);
}

// =============================================================================
// IST TIMEZONE HELPERS
// =============================================================================

class _IstTime {
  static const Duration _istOffset = Duration(hours: 5, minutes: 30);

  static const List<String> monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static DateTime now() => DateTime.now().toUtc().add(_istOffset);

  static String todayIso() {
    final d = now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static String formatIstTime(String? raw) {
    if (raw == null) return '—';
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '—' || trimmed == '-') return '—';

    final amPmMatch = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(trimmed);
    if (amPmMatch != null) {
      final h = int.parse(amPmMatch.group(1)!);
      final m = amPmMatch.group(2)!;
      final p = amPmMatch.group(3)!.toUpperCase();
      return '${h.toString().padLeft(2, '0')}:$m $p';
    }

    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return trimmed;
    final ist = parsed.isUtc ? parsed.add(_istOffset) : parsed.toUtc().add(_istOffset);
    return DateFormat('hh:mm a').format(ist);
  }

  static String formatDisplayDate(int year, int month, int day) {
    final shortMonth = monthNames[month - 1].substring(0, 3);
    return '${day.toString().padLeft(2, '0')} $shortMonth $year';
  }

  static DateTime? parseDisplayDate(String raw) {
    try {
      return DateFormat('dd MMM yyyy').parseStrict(raw.trim());
    } catch (_) {
      return DateTime.tryParse(raw.trim());
    }
  }

  static String formatHhMm(int totalSeconds) {
    final safe = math.max(0, totalSeconds);
    final hrs = safe ~/ 3600;
    final mins = (safe % 3600) ~/ 60;
    return '${hrs.toString().padLeft(2, '0')}h ${mins.toString().padLeft(2, '0')}m';
  }

  static int? parseWorkedMinutes(String worked) {
    final m = RegExp(r'^(\d+)h\s*(\d+)m$').firstMatch(worked.trim());
    if (m == null) return null;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }
}

// =============================================================================
// TYPED MODELS
// =============================================================================

enum AttendanceSessionState {
  notCheckedIn,
  working,
  onBreak,
  completed,
  notJoined;

  static AttendanceSessionState fromString(String? value) {
    switch ((value ?? '').toUpperCase().trim()) {
      case 'WORKING':
      case 'CHECKED_IN':
        return AttendanceSessionState.working;
      case 'ON_BREAK':
        return AttendanceSessionState.onBreak;
      case 'COMPLETED':
      case 'CHECKED_OUT':
        return AttendanceSessionState.completed;
      case 'NOT_JOINED':
        return AttendanceSessionState.notJoined;
      default:
        return AttendanceSessionState.notCheckedIn;
    }
  }
}

enum DatePeriodFilter {
  all('ALL'),
  today('Today'),
  thisWeek('This Week'),
  thisMonth('This Month'),
  custom('Custom Range');

  const DatePeriodFilter(this.label);
  final String label;
}

class AttendanceEmployee {
  final String? userId;
  final String empId;
  final String name;
  final String email;
  final String designation;
  final String department;
  final String role;
  final String? joiningDate;

  const AttendanceEmployee({
    this.userId,
    this.empId = '',
    this.name = '',
    this.email = '',
    this.designation = '',
    this.department = '',
    this.role = '',
    this.joiningDate,
  });

  factory AttendanceEmployee.fromJson(Map<String, dynamic> json) {
    final role = (json['role'] ?? json['roleName'] ?? json['designation'] ?? 'Employee').toString();
    return AttendanceEmployee(
      userId: json['userId']?.toString() ?? json['id']?.toString(),
      empId: (json['empId'] ?? json['employeeId'] ?? json['employee_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      designation: (json['designation'] ?? json['title'] ?? 'Employee').toString(),
      department: (json['department'] ?? 'General').toString(),
      role: role,
      joiningDate: json['joiningDate']?.toString() ?? json['date_of_joining']?.toString(),
    );
  }

  bool get isOfficeOnlyRole {
    return role == 'Accounts Employee' ||
        role == 'Sales Executive' ||
        role == 'Sales Manager' ||
        department == 'Finance & Accounts' ||
        department == 'Sales';
  }
}

class AttendanceRecord {
  final String? id;
  final String date;
  final String day;
  final String status;
  final String checkIn;
  final String checkOut;
  final String worked;
  final String breakDur;
  final String mode;
  final bool faceVerified;
  final String locationVerified;

  const AttendanceRecord({
    this.id,
    required this.date,
    required this.day,
    required this.status,
    required this.checkIn,
    required this.checkOut,
    required this.worked,
    required this.breakDur,
    required this.mode,
    this.faceVerified = false,
    this.locationVerified = '—',
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      id: json['id']?.toString(),
      date: (json['date'] ?? '').toString(),
      day: (json['day'] ?? '').toString(),
      status: (json['status'] ?? 'Absent').toString(),
      checkIn: (json['checkIn'] ?? json['check_in'] ?? '—').toString(),
      checkOut: (json['checkOut'] ?? json['check_out'] ?? '—').toString(),
      worked: (json['worked'] ?? '—').toString(),
      breakDur: (json['breakDur'] ?? json['break_dur'] ?? '30m').toString(),
      mode: (json['mode'] ?? 'Office').toString(),
      faceVerified: json['faceVerified'] == true || json['face_verified'] == true,
      locationVerified: (json['locationVerified'] ?? json['location_verified'] ?? '—').toString(),
    );
  }

  AttendanceRecord normalizeForOfficeOnly() {
    if (status == 'WFH' || mode == 'Remote') {
      return AttendanceRecord(
        id: id,
        date: date,
        day: day,
        status: 'Present',
        checkIn: checkIn,
        checkOut: checkOut,
        worked: worked,
        breakDur: breakDur,
        mode: 'Office',
        faceVerified: faceVerified,
        locationVerified: 'Approved Office Geofence',
      );
    }
    return this;
  }
}

class AttendanceSummary {
  final int presentDays;
  final int wfhDays;
  final int lateDays;
  final int absentDays;
  final int? notJoinedCount;
  final double onTimePercentage;
  final double attendanceRate;
  final int totalTracked;

  const AttendanceSummary({
    required this.presentDays,
    required this.wfhDays,
    required this.lateDays,
    required this.absentDays,
    this.notJoinedCount,
    required this.onTimePercentage,
    required this.attendanceRate,
    required this.totalTracked,
  });

  factory AttendanceSummary.fromJson(Map<String, dynamic> json) {
    return AttendanceSummary(
      presentDays: (json['presentDays'] as num?)?.toInt() ?? 0,
      wfhDays: (json['wfhDays'] as num?)?.toInt() ?? 0,
      lateDays: (json['lateDays'] as num?)?.toInt() ?? 0,
      absentDays: (json['absentDays'] as num?)?.toInt() ?? 0,
      notJoinedCount: (json['notJoinedCount'] as num?)?.toInt(),
      onTimePercentage: (json['onTimePercentage'] as num?)?.toDouble() ?? 100.0,
      attendanceRate: (json['attendanceRate'] as num?)?.toDouble() ?? 0.0,
      totalTracked: (json['totalTracked'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkSession {
  final AttendanceSessionState state;
  final int netWorkSeconds;
  final int totalBreakSeconds;
  final int currentBreakSeconds;
  final DateTime? checkInTimestamp;
  final DateTime? breakStartTimestamp;
  final String? workMode;

  const WorkSession({
    this.state = AttendanceSessionState.notCheckedIn,
    this.netWorkSeconds = 0,
    this.totalBreakSeconds = 0,
    this.currentBreakSeconds = 0,
    this.checkInTimestamp,
    this.breakStartTimestamp,
    this.workMode,
  });

  factory WorkSession.fromJson(Map<String, dynamic> json) {
    final rawCheckIn = json['checkInTime'] ?? json['check_in_time'];
    final rawBreakStart = json['breakStartTime'] ?? json['break_start_time'];
    return WorkSession(
      state: AttendanceSessionState.fromString(json['state']?.toString()),
      netWorkSeconds: (json['netWorkSeconds'] as num?)?.toInt() ?? 0,
      totalBreakSeconds: (json['totalBreakSeconds'] as num?)?.toInt() ?? 0,
      currentBreakSeconds: (json['currentBreakSeconds'] as num?)?.toInt() ?? 0,
      checkInTimestamp: rawCheckIn != null ? DateTime.tryParse(rawCheckIn.toString()) : null,
      breakStartTimestamp: rawBreakStart != null ? DateTime.tryParse(rawBreakStart.toString()) : null,
      workMode: json['mode']?.toString() ?? json['workMode']?.toString(),
    );
  }

  WorkSession tick({required bool isAdminView}) {
    if (state == AttendanceSessionState.notCheckedIn ||
        state == AttendanceSessionState.completed ||
        state == AttendanceSessionState.notJoined) {
      return this;
    }

    if (isAdminView || checkInTimestamp == null) {
      return WorkSession(
        state: state,
        netWorkSeconds: state == AttendanceSessionState.working ? netWorkSeconds + 1 : netWorkSeconds,
        totalBreakSeconds: totalBreakSeconds,
        currentBreakSeconds: state == AttendanceSessionState.onBreak ? currentBreakSeconds + 1 : currentBreakSeconds,
        checkInTimestamp: checkInTimestamp,
        breakStartTimestamp: breakStartTimestamp,
        workMode: workMode,
      );
    }

    final now = DateTime.now().toUtc();
    if (state == AttendanceSessionState.onBreak && breakStartTimestamp != null) {
      final liveBreak = math.max(0, now.difference(breakStartTimestamp!.toUtc()).inSeconds);
      final elapsedSinceCheckIn = math.max(0, now.difference(checkInTimestamp!.toUtc()).inSeconds);
      final net = math.max(0, elapsedSinceCheckIn - totalBreakSeconds - liveBreak);
      return WorkSession(
        state: state,
        netWorkSeconds: net,
        totalBreakSeconds: totalBreakSeconds,
        currentBreakSeconds: liveBreak,
        checkInTimestamp: checkInTimestamp,
        breakStartTimestamp: breakStartTimestamp,
        workMode: workMode,
      );
    }

    final elapsed = math.max(0, now.difference(checkInTimestamp!.toUtc()).inSeconds);
    return WorkSession(
      state: state,
      netWorkSeconds: math.max(0, elapsed - totalBreakSeconds),
      totalBreakSeconds: totalBreakSeconds,
      currentBreakSeconds: 0,
      checkInTimestamp: checkInTimestamp,
      breakStartTimestamp: breakStartTimestamp,
      workMode: workMode,
    );
  }

  int get liveBreakSeconds =>
      state == AttendanceSessionState.onBreak ? totalBreakSeconds + currentBreakSeconds : totalBreakSeconds;
}

class CalendarDayCell {
  final bool isPadding;
  final int? dayNum;
  final String dateStr;
  final String dayName;
  final String status;
  final String checkIn;
  final String checkOut;
  final String worked;
  final String breakDur;
  final String mode;
  final bool faceVerified;
  final String locationVerified;
  final bool isCurrentDay;

  const CalendarDayCell.padding()
      : isPadding = true,
        dayNum = null,
        dateStr = '',
        dayName = '',
        status = '',
        checkIn = '—',
        checkOut = '—',
        worked = '—',
        breakDur = '—',
        mode = '—',
        faceVerified = false,
        locationVerified = '—',
        isCurrentDay = false;

  const CalendarDayCell.day({
    required this.dayNum,
    required this.dateStr,
    required this.dayName,
    required this.status,
    required this.checkIn,
    required this.checkOut,
    required this.worked,
    required this.breakDur,
    required this.mode,
    required this.faceVerified,
    required this.locationVerified,
    required this.isCurrentDay,
  }) : isPadding = false;

  AttendanceRecord toRecord() {
    return AttendanceRecord(
      date: dateStr,
      day: dayName,
      status: status,
      checkIn: checkIn,
      checkOut: checkOut,
      worked: worked,
      breakDur: breakDur,
      mode: mode,
      faceVerified: faceVerified,
      locationVerified: locationVerified,
    );
  }
}

class AttendanceResponse {
  final List<AttendanceRecord> records;
  final AttendanceSummary? summary;
  final AttendanceEmployee? employee;
  final WorkSession? todaySession;
  final String? joiningDate;

  const AttendanceResponse({
    required this.records,
    this.summary,
    this.employee,
    this.todaySession,
    this.joiningDate,
  });

  factory AttendanceResponse.fromJson(dynamic decoded) {
    if (decoded is List) {
      return AttendanceResponse(
        records: decoded
            .whereType<Map<String, dynamic>>()
            .map(AttendanceRecord.fromJson)
            .toList(),
      );
    }

    if (decoded is Map<String, dynamic>) {
      final rawRecords = decoded['records'] ?? decoded['data'] ?? const [];
      final records = (rawRecords is List)
          ? rawRecords.whereType<Map<String, dynamic>>().map(AttendanceRecord.fromJson).toList()
          : <AttendanceRecord>[];

      return AttendanceResponse(
        records: records,
        summary: decoded['summary'] is Map<String, dynamic>
            ? AttendanceSummary.fromJson(decoded['summary'] as Map<String, dynamic>)
            : null,
        employee: decoded['employee'] is Map<String, dynamic>
            ? AttendanceEmployee.fromJson(decoded['employee'] as Map<String, dynamic>)
            : null,
        todaySession: decoded['todaySession'] is Map<String, dynamic>
            ? WorkSession.fromJson(decoded['todaySession'] as Map<String, dynamic>)
            : null,
        joiningDate: decoded['joiningDate']?.toString(),
      );
    }

    return const AttendanceResponse(records: []);
  }
}

// =============================================================================
// REPOSITORY INTERFACE & HTTP IMPLEMENTATION
// =============================================================================

class AttendanceApiException implements Exception {
  final int? statusCode;
  final String message;

  const AttendanceApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

abstract class AttendanceRepository {
  Future<AttendanceResponse> getMyAttendance({
    String? employeeId,
    int? month,
    int? year,
  });

  Future<WorkSession> fetchSessionStatus();
}

/// Default Node/Express + MySQL repository implementation.
/// Pass your own [AttendanceRepository] to [AttendanceScreen] if your app
/// already wraps Dio/http with custom interceptors.
class HttpAttendanceRepository implements AttendanceRepository {
  final String baseUrl;
  final Future<String?> Function()? tokenProvider;
  final http.Client _client;

  HttpAttendanceRepository({
    required this.baseUrl,
    this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  String get _normalizedBase => baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';

  Future<String?> _resolveToken() async {
    if (tokenProvider != null) {
      return tokenProvider!();
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token') ?? prefs.getString('auth_token');
  }

  Map<String, String> _bearerHeaders(String? token) {
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Never _throwForStatus(http.Response res) {
    String serverMessage = '';
    try {
      final body = jsonDecode(res.body);
      if (body is Map<String, dynamic>) {
        serverMessage = (body['message'] ?? body['error'] ?? '').toString();
      }
    } catch (_) {}

    if (res.statusCode == 401) {
      throw const AttendanceApiException(
        'Authentication Error: Please log in again.',
        statusCode: 401,
      );
    }
    if (res.statusCode == 404) {
      throw const AttendanceApiException(
        'Selected employee was not found in your organization.',
        statusCode: 404,
      );
    }
    if (res.statusCode == 403) {
      throw AttendanceApiException(
        serverMessage.isNotEmpty
            ? serverMessage
            : 'You are not authorized to view this employee attendance.',
        statusCode: 403,
      );
    }

    throw AttendanceApiException(
      serverMessage.isNotEmpty
          ? serverMessage
          : 'Failed to load attendance records from database (${res.statusCode}).',
      statusCode: res.statusCode,
    );
  }

  @override
  Future<AttendanceResponse> getMyAttendance({
    String? employeeId,
    int? month,
    int? year,
  }) async {
    final token = await _resolveToken();
    if (token != null && token.isNotEmpty) {
      final path = employeeId != null && employeeId.isNotEmpty
          ? 'api/attendance/employee/$employeeId'
          : 'api/attendance/my';

      final query = <String, String>{};
      if (month != null) query['month'] = month.toString();
      if (year != null) query['year'] = year.toString();

      final uri = Uri.parse('$_normalizedBase$path')
          .replace(queryParameters: query.isEmpty ? null : query);

      final res = await _client.get(uri, headers: _bearerHeaders(token));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _throwForStatus(res);
      }

      final decoded = jsonDecode(res.body);
      return AttendanceResponse.fromJson(decoded);
    }

    // Fallback to existing Workack app session (emp_id + company_id in SharedPreferences)
    final prefs = await SharedPreferences.getInstance();
    final targetEmpId = (employeeId != null && employeeId.isNotEmpty)
        ? employeeId
        : prefs.getString('emp_id');
    final companyId = prefs.getString('company_id') ?? '0';

    if (targetEmpId == null || targetEmpId.isEmpty) {
      throw const AttendanceApiException(
        'Authentication Error: Please log in again.',
        statusCode: 401,
      );
    }

    final historyRes = await _client
        .post(
          Uri.parse(ApiConstants.getHistory),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'emp_id': targetEmpId, 'company_id': companyId},
        )
        .timeout(const Duration(seconds: 30));

    if (historyRes.statusCode < 200 || historyRes.statusCode >= 300) {
      _throwForStatus(historyRes);
    }

    final cleanHistory = historyRes.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    final historyJson = jsonDecode(cleanHistory);
    final rawList = (historyJson is Map<String, dynamic> && historyJson['data'] is List)
        ? historyJson['data'] as List
        : <dynamic>[];

    final records = rawList
        .whereType<Map<String, dynamic>>()
        .map(_recordFromPhpRow)
        .toList();

    AttendanceEmployee? employee;
    WorkSession? todaySession;

    try {
      final dashRes = await _client
          .post(
            Uri.parse(ApiConstants.getDashboard),
            headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'emp_id': targetEmpId, 'company_id': companyId},
          )
          .timeout(const Duration(seconds: 20));
      if (dashRes.statusCode == 200) {
        final cleanDash = dashRes.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
        final dashJson = jsonDecode(cleanDash);
        if (dashJson is Map<String, dynamic> && dashJson['data'] is Map<String, dynamic>) {
          final data = dashJson['data'] as Map<String, dynamic>;
          if (data['employee'] is Map<String, dynamic>) {
            final emp = data['employee'] as Map<String, dynamic>;
            employee = AttendanceEmployee(
              empId: targetEmpId,
              name: (emp['full_name'] ?? prefs.getString('full_name') ?? 'Staff Member').toString(),
              designation: (emp['job_title'] ?? 'Employee').toString(),
              department: (emp['department'] ?? 'General').toString(),
              role: (emp['role'] ?? emp['job_title'] ?? 'Employee').toString(),
              joiningDate: emp['joining_date']?.toString(),
            );
          }
          if (data['today'] is Map<String, dynamic>) {
            todaySession = _sessionFromDashboardToday(
              data['today'] as Map<String, dynamic>,
              records,
            );
          }
        }
      }
    } catch (_) {}

    String? resolvedJoiningDate = _normalizeIsoDate(
      employee?.joiningDate,
    );

    if (resolvedJoiningDate == null || resolvedJoiningDate.isEmpty) {
      try {
        final profileRes = await _client
            .post(
              Uri.parse(ApiConstants.getProfile),
              headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
              body: {'emp_id': targetEmpId, 'company_id': companyId},
            )
            .timeout(const Duration(seconds: 20));
        if (profileRes.statusCode == 200) {
          final cleanProfile = profileRes.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
          final profileJson = jsonDecode(cleanProfile);
          if (profileJson is Map<String, dynamic> &&
              profileJson['data'] is Map<String, dynamic>) {
            final p = profileJson['data'] as Map<String, dynamic>;
            resolvedJoiningDate = _normalizeIsoDate(
              (p['joiningDate'] ??
                      p['joining_date'] ??
                      p['date_of_joining'] ??
                      p['created_at'] ??
                      p['createdAt'])
                  ?.toString(),
            );
            employee ??= AttendanceEmployee(
              empId: targetEmpId,
              name: (p['fullName'] ?? p['full_name'] ?? prefs.getString('full_name') ?? 'Staff Member').toString(),
              designation: (p['jobTitle'] ?? p['job_title'] ?? 'Employee').toString(),
              department: (p['department'] ?? 'General').toString(),
              role: (p['role'] ?? p['jobTitle'] ?? 'Employee').toString(),
              joiningDate: resolvedJoiningDate,
            );
          }
        }
      } catch (_) {}
    }

    // If backend has no joiningDate/created_at, infer from earliest attendance record or today
    // so newly created accounts do not show prior days as Absent.
    if (resolvedJoiningDate == null || resolvedJoiningDate.isEmpty) {
      String? earliestIso;
      for (final r in records) {
        final parsed = _IstTime.parseDisplayDate(r.date);
        if (parsed != null) {
          final iso = '${parsed.year.toString().padLeft(4, '0')}-'
              '${parsed.month.toString().padLeft(2, '0')}-'
              '${parsed.day.toString().padLeft(2, '0')}';
          if (earliestIso == null || iso.compareTo(earliestIso) < 0) {
            earliestIso = iso;
          }
        }
      }
      resolvedJoiningDate = earliestIso ?? _IstTime.todayIso();
    }

    employee ??= AttendanceEmployee(
      empId: targetEmpId,
      name: prefs.getString('full_name') ?? 'Staff Member',
      role: 'Employee',
      joiningDate: resolvedJoiningDate,
    );

    return AttendanceResponse(
      records: records,
      employee: employee,
      todaySession: todaySession,
      joiningDate: resolvedJoiningDate,
    );
  }

  String? _normalizeIsoDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed == 'N/A' ||
        trimmed == 'null' ||
        trimmed.startsWith('0000-00-00')) {
      return null;
    }
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return trimmed;

    DateTime? parsed = DateTime.tryParse(trimmed) ?? _IstTime.parseDisplayDate(trimmed);
    if (parsed == null) {
      for (final fmt in const [
        'MMM dd, yyyy',
        'MMMM dd, yyyy',
        'dd-MM-yyyy',
        'dd/MM/yyyy',
        'yyyy/MM/dd',
      ]) {
        try {
          parsed = DateFormat(fmt).parseStrict(trimmed);
          break;
        } catch (_) {}
      }
    }
    if (parsed == null) return null;
    return '${parsed.year.toString().padLeft(4, '0')}-'
        '${parsed.month.toString().padLeft(2, '0')}-'
        '${parsed.day.toString().padLeft(2, '0')}';
  }

  AttendanceRecord _recordFromPhpRow(Map<String, dynamic> row) {
    final rawIn = (row['check_in_time'] ?? row['punch_in'] ?? row['date'] ?? '').toString();
    final rawOut = (row['check_out_time'] ?? row['punch_out'] ?? '').toString();
    final breakMins = int.tryParse((row['break_minutes'] ?? row['total_break'] ?? 0).toString()) ?? 0;

    final parsedIn = DateTime.tryParse(rawIn);
    final parsedOut = rawOut.isNotEmpty ? DateTime.tryParse(rawOut) : null;

    final dateStr = parsedIn != null
        ? _IstTime.formatDisplayDate(parsedIn.year, parsedIn.month, parsedIn.day)
        : rawIn;
    final dayStr = parsedIn != null ? DateFormat('EEE').format(parsedIn) : '';

    String workedStr = '—';
    if (parsedIn != null && parsedOut != null) {
      final netMins = math.max(0, parsedOut.difference(parsedIn).inMinutes - breakMins);
      workedStr = '${(netMins ~/ 60).toString().padLeft(2, '0')}h ${(netMins % 60).toString().padLeft(2, '0')}m';
    } else if (parsedIn != null) {
      workedStr = 'In Session';
    }

    final checkInStr = parsedIn != null ? DateFormat('hh:mm a').format(parsedIn) : '—';
    final checkOutStr = parsedOut != null ? DateFormat('hh:mm a').format(parsedOut) : '—';

    final rawStatus = (row['status'] ?? 'Present').toString().trim();
    final mode = (row['work_mode'] ?? row['mode'] ?? 'Office').toString();
    final lowerStatus = rawStatus.toLowerCase();
    final String normalizedStatus;
    if (lowerStatus == 'checked in' ||
        lowerStatus == 'checked_in' ||
        lowerStatus == 'checked out' ||
        lowerStatus == 'checked_out' ||
        lowerStatus == 'on break' ||
        lowerStatus == 'on_break') {
      normalizedStatus = mode == 'Remote' ? 'WFH' : 'Present';
    } else {
      normalizedStatus = rawStatus;
    }

    return AttendanceRecord(
      id: row['id']?.toString(),
      date: dateStr,
      day: dayStr,
      status: normalizedStatus,
      checkIn: checkInStr,
      checkOut: checkOutStr,
      worked: workedStr,
      breakDur: '${breakMins}m',
      mode: mode,
      faceVerified: row['face_verified'] == 1 || row['face_verified'] == true,
      locationVerified: (row['location_verified'] ?? 'Office Geofence').toString(),
    );
  }

  WorkSession _sessionFromDashboardToday(
    Map<String, dynamic> today,
    List<AttendanceRecord> records,
  ) {
    final statusStr = (today['status'] ?? '').toString();
    final state = switch (statusStr) {
      'Checked In' => AttendanceSessionState.working,
      'On Break' => AttendanceSessionState.onBreak,
      'Checked Out' => AttendanceSessionState.completed,
      _ => AttendanceSessionState.notCheckedIn,
    };

    final breakMins = int.tryParse((today['break_minutes'] ?? 0).toString()) ?? 0;
    final rawCheckIn = today['check_in_time']?.toString();
    final checkInDt = rawCheckIn != null ? DateTime.tryParse(rawCheckIn) : null;

    final rawBreakStart = (today['break_start_time'] ?? today['breakStartTime'])?.toString();
    final breakStartDt = rawBreakStart != null ? DateTime.tryParse(rawBreakStart) : null;

    int currentBreakSec = 0;
    if (state == AttendanceSessionState.onBreak && breakStartDt != null) {
      currentBreakSec = math.max(0, DateTime.now().difference(breakStartDt).inSeconds);
    }

    int netWorkSec = 0;
    if (checkInDt != null &&
        (state == AttendanceSessionState.working || state == AttendanceSessionState.onBreak)) {
      netWorkSec = math.max(
        0,
        DateTime.now().difference(checkInDt).inSeconds - (breakMins * 60) - currentBreakSec,
      );
    }

    return WorkSession(
      state: state,
      netWorkSeconds: netWorkSec,
      totalBreakSeconds: breakMins * 60,
      currentBreakSeconds: currentBreakSec,
      checkInTimestamp: checkInDt,
      breakStartTimestamp: breakStartDt,
      workMode: (today['work_mode'] ?? 'Office').toString(),
    );
  }

  @override
  Future<WorkSession> fetchSessionStatus() async {
    final token = await _resolveToken();
    if (token != null && token.isNotEmpty) {
      final uri = Uri.parse('${_normalizedBase}api/attendance/session-status');
      final res = await _client.get(uri, headers: _bearerHeaders(token));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _throwForStatus(res);
      }

      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final sessionMap = decoded['session'] is Map<String, dynamic>
            ? decoded['session'] as Map<String, dynamic>
            : decoded;
        return WorkSession.fromJson(sessionMap);
      }
      return const WorkSession();
    }

    final prefs = await SharedPreferences.getInstance();
    final empId = prefs.getString('emp_id');
    final companyId = prefs.getString('company_id') ?? '0';
    if (empId == null || empId.isEmpty) return const WorkSession();

    final dashRes = await _client
        .post(
          Uri.parse(ApiConstants.getDashboard),
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: {'emp_id': empId, 'company_id': companyId},
        )
        .timeout(const Duration(seconds: 20));
    if (dashRes.statusCode != 200) return const WorkSession();

    final cleanDash = dashRes.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    final dashJson = jsonDecode(cleanDash);
    if (dashJson is Map<String, dynamic> && dashJson['data'] is Map<String, dynamic>) {
      final today = (dashJson['data'] as Map<String, dynamic>)['today'];
      if (today is Map<String, dynamic>) {
        return _sessionFromDashboardToday(today, const []);
      }
    }
    return const WorkSession();
  }
}

// =============================================================================
// ATTENDANCE SCREEN
// =============================================================================

class AttendanceScreen extends StatefulWidget {
  final String? employeeId;
  final AttendanceEmployee? currentUser;
  final AttendanceRepository? repository;
  final String apiBaseUrl;
  final VoidCallback? onUnauthorized;
  final Widget? workSessionCard;

  const AttendanceScreen({
    super.key,
    this.employeeId,
    this.currentUser,
    this.repository,
    this.apiBaseUrl = 'https://www.workack.com/',
    this.onUnauthorized,
    this.workSessionCard,
  });

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late final AttendanceRepository _repo;

  bool get _isAdminView => widget.employeeId != null && widget.employeeId!.isNotEmpty;

  late AttendanceEmployee _targetEmployee;
  List<AttendanceRecord> _history = const [];
  AttendanceSummary? _summary;
  String? _joiningDate;

  bool _loading = true;
  String? _errorMessage;
  int? _errorStatusCode;

  // Calendar state (IST default)
  late int _calendarYear;
  late int _calendarMonth; // 1..12
  String? _selectedDateStr;

  // Filters
  DatePeriodFilter _datePeriod = DatePeriodFilter.all;
  DateTimeRange? _customRange;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'All';
  String _modeFilter = 'All';

  // Live Session & 1-second timer
  WorkSession _session = const WorkSession();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? HttpAttendanceRepository(baseUrl: widget.apiBaseUrl);

    final istNow = _IstTime.now();
    _calendarYear = istNow.year;
    _calendarMonth = istNow.month;

    _targetEmployee = _isAdminView
        ? const AttendanceEmployee()
        : (widget.currentUser ?? const AttendanceEmployee(name: 'Staff Member', role: 'Employee'));

    _loadInitial();
  }

  @override
  void didUpdateWidget(covariant AttendanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employeeId != widget.employeeId) {
      _loadInitial();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    await Future.wait([
      _fetchAttendance(),
      if (!_isAdminView) _fetchSessionStatus(),
    ]);
  }

  Future<void> _fetchSessionStatus() async {
    try {
      final session = await _repo.fetchSessionStatus();
      if (!mounted) return;
      setState(() => _session = session);
      _syncTimer();
    } catch (_) {
      // Non-fatal: session card or attendance response may still render.
    }
  }

  Future<void> _fetchAttendance() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
      _errorStatusCode = null;
      _selectedDateStr = null;
      if (_isAdminView) {
        _targetEmployee = const AttendanceEmployee();
        _history = const [];
        _summary = null;
        _joiningDate = null;
        _session = const WorkSession();
      } else {
        _targetEmployee = widget.currentUser ??
            const AttendanceEmployee(name: 'Staff Member', role: 'Employee');
      }
    });

    try {
      final data = await _repo.getMyAttendance(
        employeeId: widget.employeeId,
        month: _isAdminView ? _calendarMonth : null,
        year: _isAdminView ? _calendarYear : null,
      );

      if (!mounted) return;

      final resolvedEmployee = data.employee ?? _targetEmployee;
      final resolvedJoiningDate = data.joiningDate ??
          resolvedEmployee.joiningDate ??
          (_isAdminView ? null : widget.currentUser?.joiningDate);

      final officeOnly = resolvedEmployee.isOfficeOnlyRole;
      final normalizedRecords = officeOnly
          ? data.records.map((r) => r.normalizeForOfficeOnly()).toList()
          : data.records;

      setState(() {
        _targetEmployee = resolvedEmployee;
        _joiningDate = resolvedJoiningDate;
        _history = normalizedRecords;
        _summary = data.summary;
        if (data.todaySession != null) {
          _session = data.todaySession!;
        }
        _loading = false;
      });
      _syncTimer();
    } on AttendanceApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.message;
        _errorStatusCode = e.statusCode;
        _history = const [];
        _summary = null;
      });
      if (e.statusCode == 401) {
        widget.onUnauthorized?.call();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = 'Failed to load attendance records from database.';
        _history = const [];
        _summary = null;
      });
    }
  }

  void _syncTimer() {
    _ticker?.cancel();
    if (_session.state == AttendanceSessionState.notCheckedIn ||
        _session.state == AttendanceSessionState.completed ||
        _session.state == AttendanceSessionState.notJoined) {
      return;
    }

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _session = _session.tick(isAdminView: _isAdminView);
      });
    });
  }

  // ===========================================================================
  // COMPUTED DATA (CALENDAR, STATS, WEEKLY PATTERN, FILTERED HISTORY)
  // ===========================================================================

  bool get _isOfficeOnly => _targetEmployee.isOfficeOnlyRole;

  List<CalendarDayCell> _buildCalendarCells() {
    final firstDay = DateTime(_calendarYear, _calendarMonth, 1);
    final daysInMonth = DateTime(_calendarYear, _calendarMonth + 1, 0).day;
    final mondayOffset = (firstDay.weekday - 1) % 7;

    final istNow = _IstTime.now();
    final recordMap = {for (final r in _history) r.date: r};

    final cells = <CalendarDayCell>[];
    for (int i = 0; i < mondayOffset; i++) {
      cells.add(const CalendarDayCell.padding());
    }

    for (int d = 1; d <= daysInMonth; d++) {
      final dateObj = DateTime(_calendarYear, _calendarMonth, d);
      final isWeekend = dateObj.weekday == DateTime.saturday || dateObj.weekday == DateTime.sunday;
      final dateStr = _IstTime.formatDisplayDate(_calendarYear, _calendarMonth, d);
      final dayIso = '${_calendarYear.toString().padLeft(4, '0')}-'
          '${_calendarMonth.toString().padLeft(2, '0')}-'
          '${d.toString().padLeft(2, '0')}';

      final isPreJoining = _joiningDate != null &&
          _joiningDate!.isNotEmpty &&
          dayIso.compareTo(_joiningDate!) < 0;

      final isFuture = _calendarYear > istNow.year ||
          (_calendarYear == istNow.year && _calendarMonth > istNow.month) ||
          (_calendarYear == istNow.year && _calendarMonth == istNow.month && d > istNow.day);

      final isToday = d == istNow.day && _calendarMonth == istNow.month && _calendarYear == istNow.year;
      final match = recordMap[dateStr];

      String status;
      String checkIn = '—';
      String checkOut = '—';
      String worked = '—';
      String breakDur = '—';
      String mode = '—';
      bool faceVerified = false;
      String locationVerified = '—';

      if (match != null && !isPreJoining) {
        status = (match.mode == 'Remote' && match.status == 'Present') ? 'WFH' : match.status;
        if (_isOfficeOnly && status == 'WFH') status = 'Present';
        checkIn = _IstTime.formatIstTime(match.checkIn);
        checkOut = _IstTime.formatIstTime(match.checkOut);
        worked = match.worked;
        breakDur = match.breakDur.isNotEmpty ? match.breakDur : '30m';
        mode = match.mode;
        faceVerified = match.faceVerified;
        locationVerified = match.locationVerified;
      } else if (isPreJoining) {
        status = 'Not Joined';
      } else if (isWeekend) {
        status = 'Weekend';
      } else if (isFuture) {
        status = 'Scheduled';
      } else {
        status = 'Absent';
      }

      cells.add(
        CalendarDayCell.day(
          dayNum: d,
          dateStr: dateStr,
          dayName: DateFormat('EEE').format(dateObj),
          status: status,
          checkIn: checkIn,
          checkOut: checkOut,
          worked: worked,
          breakDur: breakDur,
          mode: mode,
          faceVerified: faceVerified,
          locationVerified: locationVerified,
          isCurrentDay: isToday,
        ),
      );
    }

    return cells;
  }

  _ComputedStats _computeStats(List<CalendarDayCell> cells) {
    final notJoinedInMonth =
        cells.where((c) => !c.isPadding && c.status == 'Not Joined').length;

    if (_summary != null) {
      final s = _summary!;
      return _ComputedStats(
        presentDays: s.presentDays,
        wfhDays: s.wfhDays,
        notJoinedDays: s.notJoinedCount ?? notJoinedInMonth,
        onTimeRate: s.onTimePercentage,
        totalTracked: s.totalTracked,
        onTimeCount: math.max(0, s.totalTracked - s.lateDays),
      );
    }

    final activeDays = cells.where((c) =>
        !c.isPadding &&
        !c.isCurrentDay &&
        c.status != 'Scheduled' &&
        c.status != 'Weekend' &&
        c.status != 'Not Joined' &&
        c.status != 'Pre-Joining').toList();

    final presentCount = activeDays.where((c) => c.status == 'Present').length;
    final wfhCount = activeDays.where((c) => c.status == 'WFH').length;
    final lateCount = activeDays.where((c) => c.status == 'Late').length;
    final totalTracked = activeDays.length;
    final onTimeCount = totalTracked - lateCount;
    final onTimeRate =
        totalTracked > 0 ? ((onTimeCount / totalTracked) * 1000).round() / 10.0 : 100.0;

    return _ComputedStats(
      presentDays: presentCount + lateCount,
      wfhDays: wfhCount,
      notJoinedDays: notJoinedInMonth,
      onTimeRate: onTimeRate,
      totalTracked: totalTracked,
      onTimeCount: onTimeCount,
    );
  }

  String _computeAvgWorkday() {
    int totalMins = 0;
    int validCount = 0;
    for (final r in _history) {
      if (r.worked == '—' || r.worked == 'In Session') continue;
      final mins = _IstTime.parseWorkedMinutes(r.worked);
      if (mins != null) {
        totalMins += mins;
        validCount++;
      }
    }
    if (validCount == 0) return '—';
    final avg = (totalMins / validCount).round();
    final h = avg ~/ 60;
    final m = avg % 60;
    return '${h.toString().padLeft(2, '0')}h ${m.toString().padLeft(2, '0')}m';
  }

  List<_WeekdayPattern> _computeWeeklyPattern() {
    const dayOrder = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
    final buckets = {for (final d in dayOrder) d: <int>[]};

    for (final r in _history) {
      if (r.day.length < 3 || r.worked == '—' || r.worked == 'In Session') continue;
      final key = r.day.substring(0, 3);
      if (!buckets.containsKey(key)) continue;
      final mins = _IstTime.parseWorkedMinutes(r.worked);
      if (mins != null) buckets[key]!.add(mins);
    }

    return dayOrder.map((day) {
      final arr = buckets[day]!;
      if (arr.isEmpty) return _WeekdayPattern(day: day, hours: '—', pct: 0.0);
      final avg = arr.reduce((a, b) => a + b) / arr.length;
      final h = (avg / 60).toStringAsFixed(1);
      final pct = (avg / 480).clamp(0.0, 1.0);
      return _WeekdayPattern(day: day, hours: '${h}h', pct: pct);
    }).toList();
  }

  List<AttendanceRecord> _filteredHistory() {
    final istNow = _IstTime.now();
    final todayDate = DateTime(istNow.year, istNow.month, istNow.day);
    final weekStart = todayDate.subtract(Duration(days: todayDate.weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 6));

    return _history.where((item) {
      if (_statusFilter != 'All' && item.status != _statusFilter) return false;
      if (_modeFilter != 'All' && item.mode != _modeFilter) return false;
      if (_searchQuery.isNotEmpty &&
          !item.date.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }

      if (_datePeriod != DatePeriodFilter.all) {
        final parsed = _IstTime.parseDisplayDate(item.date);
        if (parsed == null) return false;
        final itemDate = DateTime(parsed.year, parsed.month, parsed.day);

        switch (_datePeriod) {
          case DatePeriodFilter.all:
            break;
          case DatePeriodFilter.today:
            if (itemDate != todayDate) return false;
            break;
          case DatePeriodFilter.thisWeek:
            if (itemDate.isBefore(weekStart) || itemDate.isAfter(weekEnd)) return false;
            break;
          case DatePeriodFilter.thisMonth:
            if (itemDate.year != todayDate.year || itemDate.month != todayDate.month) {
              return false;
            }
            break;
          case DatePeriodFilter.custom:
            if (_customRange != null) {
              final start = DateTime(
                _customRange!.start.year,
                _customRange!.start.month,
                _customRange!.start.day,
              );
              final end = DateTime(
                _customRange!.end.year,
                _customRange!.end.month,
                _customRange!.end.day,
              );
              if (itemDate.isBefore(start) || itemDate.isAfter(end)) return false;
            }
            break;
        }
      }
      return true;
    }).toList();
  }

  void _changeMonth(int delta) {
    setState(() {
      final next = DateTime(_calendarYear, _calendarMonth + delta, 1);
      _calendarYear = next.year;
      _calendarMonth = next.month;
    });
    if (_isAdminView) {
      _fetchAttendance();
    }
  }

  Future<void> _pickCustomRange() async {
    final istNow = _IstTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(istNow.year + 1, 12, 31),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(istNow.year, istNow.month, 1),
            end: DateTime(istNow.year, istNow.month, istNow.day),
          ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _WorkackColors.primaryTeal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _WorkackColors.darkSlate,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _datePeriod = DatePeriodFilter.custom;
      });
    }
  }

  void _openDateDetailSheet(AttendanceRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AttendanceDateDetailSheet(
        record: record,
        employee: _targetEmployee,
      ),
    );
  }

  // ===========================================================================
  // BUILD
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final calendarCells = _buildCalendarCells();
    final stats = _computeStats(calendarCells);
    final avgWorkday = _computeAvgWorkday();
    final weeklyPattern = _computeWeeklyPattern();
    final filteredRecords = _filteredHistory();

    final isPreJoiningToday = _joiningDate != null &&
        _joiningDate!.isNotEmpty &&
        _IstTime.todayIso().compareTo(_joiningDate!) < 0;

    final showFourCards = _targetEmployee.role != 'CFO';

    return Scaffold(
      backgroundColor: _WorkackColors.softBackground,
      body: SafeArea(
        child: RefreshIndicator(
          color: _WorkackColors.primaryTeal,
          onRefresh: _loadInitial,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 64),
            children: [
              if (_isAdminView) _buildAdminBackHeader(),
              _buildHeroCard(stats),
              const SizedBox(height: 16),
              if (!_isAdminView) ...[
                widget.workSessionCard ?? _DefaultWorkSessionBanner(session: _session),
                const SizedBox(height: 16),
              ],
              if (_loading) _buildLoadingBanner(),
              if (_errorMessage != null) _buildErrorBanner(),
              if (showFourCards) ...[
                _buildLiveTimeSummaryGrid(isPreJoiningToday: isPreJoiningToday),
                const SizedBox(height: 16),
              ],
              _buildCalendarCard(calendarCells),
              const SizedBox(height: 16),
              _buildHistoryLogCard(filteredRecords),
              const SizedBox(height: 16),
              _buildWeeklyWorkPatternCard(weeklyPattern, avgWorkday),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. ADMIN / MANAGER BACK HEADER
  // ===========================================================================

  Widget _buildAdminBackHeader() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded, size: 16, color: _WorkackColors.mutedSlate),
          label: Text(
            'Back to Attendance Management',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _WorkackColors.darkSlate,
            ),
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            side: const BorderSide(color: _WorkackColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 2. HERO CARD + ANIMATED RING
  // ===========================================================================

  Widget _buildHeroCard(_ComputedStats stats) {
    final monthLabel =
        '${_IstTime.monthNames[_calendarMonth - 1].toUpperCase()} $_calendarYear';

    final titleText = _isAdminView
        ? (_targetEmployee.name.isNotEmpty
            ? "${_targetEmployee.name}'s Attendance Logs"
            : (_loading ? 'Loading Employee Attendance...' : 'Employee Attendance Logs'))
        : 'Your time, clearly tracked.';

    final subtitleText = _isAdminView
        ? (_targetEmployee.name.isNotEmpty
            ? 'Viewing monthly attendance sheets for ${_targetEmployee.name} (${_targetEmployee.designation}).'
            : (_loading
                ? 'Fetching selected employee details from database...'
                : 'Unable to load selected employee profile.'))
        : 'Track your work sessions, attendance records and working patterns in one place.';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _WorkackColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_available_rounded,
                  size: 16, color: _WorkackColors.primaryTeal),
              const SizedBox(width: 6),
              Text(
                'TIME & ATTENDANCE',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: _WorkackColors.primaryTeal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            titleText,
            style: GoogleFonts.inter(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
              color: _WorkackColors.darkSlate,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitleText,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: _WorkackColors.mutedSlate,
              height: 1.4,
            ),
          ),
          if (_isAdminView && _targetEmployee.name.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_targetEmployee.empId.isNotEmpty)
                  _ContextChip(
                    label: 'ID: ${_targetEmployee.empId}',
                    bg: const Color(0xFFF1F5F9),
                    fg: _WorkackColors.darkSlate,
                    border: _WorkackColors.border,
                    monospace: true,
                  ),
                if (_targetEmployee.department.isNotEmpty)
                  _ContextChip(
                    label: 'Dept: ${_targetEmployee.department}',
                    bg: const Color(0xFFF0FDFA),
                    fg: _WorkackColors.primaryTeal,
                    border: const Color(0xFF99F6E4),
                  ),
                if (_targetEmployee.designation.isNotEmpty)
                  _ContextChip(
                    label: 'Designation: ${_targetEmployee.designation}',
                    bg: const Color(0xFFF1F5F9),
                    fg: _WorkackColors.darkSlate,
                    border: _WorkackColors.border,
                  ),
                if (_targetEmployee.role.isNotEmpty)
                  _ContextChip(
                    label: 'Role: ${_targetEmployee.role}',
                    bg: _WorkackColors.emeraldBg,
                    fg: _WorkackColors.emeraldText,
                    border: _WorkackColors.emeraldBorder,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                monthLabel,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _WorkackColors.mutedSlate,
                ),
              ),
              const Text('•', style: TextStyle(color: _WorkackColors.mutedSlate)),
              Text(
                '${stats.presentDays} PRESENT DAYS',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _WorkackColors.darkSlate,
                ),
              ),
              if (!_isOfficeOnly) ...[
                const Text('•', style: TextStyle(color: _WorkackColors.mutedSlate)),
                Text(
                  '${stats.wfhDays} WFH DAYS',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _WorkackColors.purpleText,
                  ),
                ),
              ],
              const Text('•', style: TextStyle(color: _WorkackColors.mutedSlate)),
              Text(
                '${_formatRate(stats.onTimeRate)}% ON TIME',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _WorkackColors.emeraldText,
                ),
              ),
              if (stats.notJoinedDays > 0) ...[
                const Text('•', style: TextStyle(color: _WorkackColors.mutedSlate)),
                Text(
                  '${stats.notJoinedDays} NOT JOINED',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _WorkackColors.mutedSlate,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _WorkackColors.softBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _WorkackColors.subtleBorder),
            ),
            child: Row(
              children: [
                _AnimatedAttendanceRing(ratePercent: stats.onTimeRate),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ATTENDANCE RATE',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: _WorkackColors.darkSlate,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${stats.onTimeCount} of ${stats.totalTracked} Days On-Time',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: _WorkackColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatRate(double rate) {
    return rate == rate.roundToDouble() ? rate.toInt().toString() : rate.toStringAsFixed(1);
  }

  // ===========================================================================
  // LOADING & ERROR BANNERS
  // ===========================================================================

  Widget _buildLoadingBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _WorkackColors.primaryTeal,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              _isAdminView
                  ? 'Loading employee attendance records from database...'
                  : 'Loading your attendance records from database...',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _WorkackColors.mutedSlate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _WorkackColors.roseBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _WorkackColors.roseBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _WorkackColors.roseText, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _WorkackColors.roseText,
              ),
            ),
          ),
          TextButton(
            onPressed: _errorStatusCode == 401 && widget.onUnauthorized != null
                ? widget.onUnauthorized
                : _loadInitial,
            child: Text(
              _errorStatusCode == 401 ? 'Log In' : 'Retry',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _WorkackColors.roseText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3. 4-CARD LIVE TIME SUMMARY GRID
  // ===========================================================================

  Widget _buildLiveTimeSummaryGrid({required bool isPreJoiningToday}) {
    final netWorkedStr =
        isPreJoiningToday ? '00h 00m' : _IstTime.formatHhMm(_session.netWorkSeconds);
    final liveBreakSec = isPreJoiningToday ? 0 : _session.liveBreakSeconds;
    final breakStr = isPreJoiningToday ? '00h 00m' : _IstTime.formatHhMm(liveBreakSec);

    const int fullDaySec = 8 * 3600;
    final int expectedSeconds = isPreJoiningToday ? 0 : fullDaySec;
    final int balanceSeconds = isPreJoiningToday
        ? 0
        : math.max(0, expectedSeconds - _session.netWorkSeconds);

    final expectedStr = isPreJoiningToday ? '00h 00m' : '08h 00m';
    final balanceStr = isPreJoiningToday ? '00h 00m' : _IstTime.formatHhMm(balanceSeconds);

    final workedPct = expectedSeconds > 0
        ? (_session.netWorkSeconds / expectedSeconds).clamp(0.0, 1.0)
        : 0.0;
    final breakPct = (liveBreakSec / 3600).clamp(0.0, 1.0);
    final balancePct =
        expectedSeconds > 0 ? (balanceSeconds / expectedSeconds).clamp(0.0, 1.0) : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 600 ? 4 : 2;
        return GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 108,
          ),
          children: [
        _MetricCard(
          label: 'WORKED TODAY',
          labelColor: _WorkackColors.mutedSlate,
          value: netWorkedStr,
          valueColor: _WorkackColors.darkSlate,
          barColor: _WorkackColors.primaryTeal,
          progress: workedPct,
          badge: _session.state == AttendanceSessionState.working
              ? const _StatusPill(
                  text: 'ACTIVE',
                  bg: _WorkackColors.emeraldBg,
                  fg: _WorkackColors.emeraldText,
                  border: _WorkackColors.emeraldBorder,
                )
              : (_session.state == AttendanceSessionState.onBreak
                  ? const _StatusPill(
                      text: 'PAUSED',
                      bg: _WorkackColors.amberBg,
                      fg: _WorkackColors.amberText,
                      border: _WorkackColors.amberBorder,
                    )
                  : null),
        ),
        _MetricCard(
          label: 'BREAK LOGGED',
          labelColor: _WorkackColors.amberText,
          value: breakStr,
          valueColor: _WorkackColors.amberText,
          barColor: _WorkackColors.amberBar,
          progress: breakPct,
          badge: _session.state == AttendanceSessionState.onBreak
              ? const _PulsingBreakBadge()
              : null,
        ),
        _MetricCard(
          label: 'EXPECTED WORK',
          labelColor: _WorkackColors.mutedSlate,
          value: expectedStr,
          valueColor: _WorkackColors.darkSlate,
          barColor: _WorkackColors.mutedSlate,
          progress: expectedSeconds > 0 ? 1.0 : 0.0,
        ),
        _MetricCard(
          label: 'BALANCE REMAINING',
          labelColor: _WorkackColors.blueText,
          value: balanceStr,
          valueColor: _WorkackColors.blueText,
          barColor: _WorkackColors.blueBar,
          progress: balancePct,
        ),
      ],
        );
      },
    );
  }

  // ===========================================================================
  // 4. INTERACTIVE MONTHLY CALENDAR GRID (MONDAY-FIRST)
  // ===========================================================================

  Widget _buildCalendarCard(List<CalendarDayCell> cells) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _NavIconButton(
                icon: Icons.chevron_left_rounded,
                onTap: () => _changeMonth(-1),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_IstTime.monthNames[_calendarMonth - 1]} $_calendarYear',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _WorkackColors.darkSlate,
                      ),
                    ),
                    Text(
                      'Daily attendance status from database',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _WorkackColors.mutedSlate,
                      ),
                    ),
                  ],
                ),
              ),
              _NavIconButton(
                icon: Icons.chevron_right_rounded,
                onTap: () => _changeMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              const _LegendPill(
                label: 'Present',
                dot: _WorkackColors.emerald,
                bg: _WorkackColors.emeraldBg,
                fg: _WorkackColors.emeraldText,
                border: _WorkackColors.emeraldBorder,
              ),
              if (!_isOfficeOnly)
                const _LegendPill(
                  label: 'WFH',
                  dot: _WorkackColors.purpleText,
                  bg: _WorkackColors.purpleBg,
                  fg: _WorkackColors.purpleText,
                  border: _WorkackColors.purpleBorder,
                ),
              const _LegendPill(
                label: 'Late',
                dot: _WorkackColors.amberBar,
                bg: _WorkackColors.amberBg,
                fg: _WorkackColors.amberText,
                border: _WorkackColors.amberBorder,
              ),
              const _LegendPill(
                label: 'Absent',
                dot: _WorkackColors.roseText,
                bg: _WorkackColors.roseBg,
                fg: _WorkackColors.roseText,
                border: _WorkackColors.roseBorder,
              ),
              const _LegendPill(
                label: 'Not Joined',
                dot: _WorkackColors.mutedSlate,
                bg: _WorkackColors.softBackground,
                fg: _WorkackColors.mutedSlate,
                border: _WorkackColors.border,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: weekdays
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d.toUpperCase(),
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: _WorkackColors.mutedSlate,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cells.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 5,
              mainAxisSpacing: 5,
              mainAxisExtent: 46,
            ),
            itemBuilder: (context, index) {
              final cell = cells[index];
              if (cell.isPadding) return const SizedBox.shrink();

              final isSelected = _selectedDateStr == cell.dateStr;
              return _CalendarCellTile(
                cell: cell,
                isSelected: isSelected,
                onTap: () {
                  setState(() => _selectedDateStr = cell.dateStr);
                  _openDateDetailSheet(cell.toRecord());
                },
              );
            },
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 5. ATTENDANCE HISTORY LOG + FILTERS
  // ===========================================================================

  Widget _buildHistoryLogCard(List<AttendanceRecord> records) {
    final statusOptions = [
      'All',
      'Present',
      if (!_isOfficeOnly) 'WFH',
      'Late',
      'Absent',
      'Leave',
    ];
    final modeOptions = [
      'All',
      'Office',
      if (!_isOfficeOnly) 'Remote',
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Attendance History Log',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _WorkackColors.darkSlate,
                      ),
                    ),
                    Text(
                      _history.isNotEmpty
                          ? '${_history.length} records from database'
                          : 'No records found in database',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _WorkackColors.mutedSlate,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _WorkackColors.softBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _WorkackColors.subtleBorder),
            ),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  style: GoogleFonts.inter(fontSize: 13, color: _WorkackColors.darkSlate),
                  decoration: InputDecoration(
                    hintText: 'Search date (e.g. 08 Dec)...',
                    hintStyle: GoogleFonts.inter(fontSize: 12, color: _WorkackColors.mutedSlate),
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 18, color: _WorkackColors.mutedSlate),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 16),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _WorkackColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _WorkackColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _WorkackColors.primaryTeal),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _FilterDropdown<DatePeriodFilter>(
                        value: _datePeriod,
                        items: DatePeriodFilter.values
                            .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                            .toList(),
                        onChanged: (val) {
                          if (val == null) return;
                          if (val == DatePeriodFilter.custom) {
                            _pickCustomRange();
                          } else {
                            setState(() => _datePeriod = val);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FilterDropdown<String>(
                        value: statusOptions.contains(_statusFilter) ? _statusFilter : 'All',
                        items: statusOptions
                            .map((s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(s == 'All' ? 'All Statuses' : s),
                                ))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _statusFilter = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FilterDropdown<String>(
                        value: modeOptions.contains(_modeFilter) ? _modeFilter : 'All',
                        items: modeOptions
                            .map((m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(m == 'All' ? 'All Modes' : m),
                                ))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _modeFilter = val);
                        },
                      ),
                    ),
                  ],
                ),
                if (_datePeriod == DatePeriodFilter.custom && _customRange != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.date_range_rounded,
                          size: 14, color: _WorkackColors.primaryTeal),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${DateFormat('dd MMM yyyy').format(_customRange!.start)} – '
                          '${DateFormat('dd MMM yyyy').format(_customRange!.end)}',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _WorkackColors.primaryTeal,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _pickCustomRange,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!_loading && records.isEmpty && _errorMessage == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.event_available_rounded,
                        size: 40, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 10),
                    Text(
                      'No attendance records yet',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _WorkackColors.mutedSlate,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isAdminView
                          ? 'No attendance logs recorded for ${_targetEmployee.name.isNotEmpty ? _targetEmployee.name : 'this employee'} in ${_IstTime.monthNames[_calendarMonth - 1]} $_calendarYear.'
                          : 'Check in to start recording your attendance in the database.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: _WorkackColors.mutedSlate,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: records.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = records[index];
                return _HistoryRowCard(
                  record: item,
                  onTap: () {
                    setState(() => _selectedDateStr = item.date);
                    _openDateDetailSheet(item);
                  },
                );
              },
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 6. WEEKLY WORK PATTERN CARD
  // ===========================================================================

  Widget _buildWeeklyWorkPatternCard(List<_WeekdayPattern> pattern, String avgWorkday) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'WEEKLY WORK PATTERN',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _WorkackColors.darkSlate,
                ),
              ),
              Text(
                avgWorkday != '—' ? 'Avg $avgWorkday / Day' : 'No data yet',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _WorkackColors.primaryTeal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...pattern.map(
            (wp) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        wp.day,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _WorkackColors.darkSlate,
                        ),
                      ),
                      Text(
                        wp.hours,
                        style: GoogleFonts.robotoMono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _WorkackColors.mutedSlate,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: Stack(
                      children: [
                        Container(
                          height: 8,
                          width: double.infinity,
                          color: const Color(0xFFF1F5F9),
                        ),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: wp.pct),
                          duration: const Duration(milliseconds: 800),
                          curve: Curves.easeOutCubic,
                          builder: (context, animatedPct, _) {
                            return FractionallySizedBox(
                              widthFactor: animatedPct,
                              child: Container(
                                height: 8,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      _WorkackColors.primaryTeal,
                                      _WorkackColors.emerald,
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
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
// PRIVATE HELPER TYPES & SUB-WIDGETS
// =============================================================================

class _ComputedStats {
  final int presentDays;
  final int wfhDays;
  final int notJoinedDays;
  final double onTimeRate;
  final int totalTracked;
  final int onTimeCount;

  const _ComputedStats({
    required this.presentDays,
    required this.wfhDays,
    required this.notJoinedDays,
    required this.onTimeRate,
    required this.totalTracked,
    required this.onTimeCount,
  });
}

class _WeekdayPattern {
  final String day;
  final String hours;
  final double pct;

  const _WeekdayPattern({
    required this.day,
    required this.hours,
    required this.pct,
  });
}

class _ContextChip extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final bool monospace;

  const _ContextChip({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    this.monospace = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: (monospace ? GoogleFonts.robotoMono : GoogleFonts.inter)(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _AnimatedAttendanceRing extends StatelessWidget {
  final double ratePercent;

  const _AnimatedAttendanceRing({required this.ratePercent});

  @override
  Widget build(BuildContext context) {
    final target = (ratePercent / 100.0).clamp(0.0, 1.0);
    final label = ratePercent == ratePercent.roundToDouble()
        ? '${ratePercent.toInt()}%'
        : '${ratePercent.toStringAsFixed(1)}%';

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        return SizedBox(
          width: 60,
          height: 60,
          child: CustomPaint(
            painter: _RingPainter(progress: value),
            child: Center(
              child: Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: _WorkackColors.darkSlate,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;

  const _RingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 6) / 2;

    final trackPaint = Paint()
      ..color = _WorkackColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;

    final activePaint = Paint()
      ..color = _WorkackColors.emerald
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.progress != progress;
}

class _DefaultWorkSessionBanner extends StatelessWidget {
  final WorkSession session;

  const _DefaultWorkSessionBanner({required this.session});

  @override
  Widget build(BuildContext context) {
    final (String label, Color bg, Color fg, IconData icon) = switch (session.state) {
      AttendanceSessionState.working => (
          'Session Active (${session.workMode ?? 'Office'})',
          _WorkackColors.emeraldBg,
          _WorkackColors.emeraldText,
          Icons.play_circle_filled_rounded,
        ),
      AttendanceSessionState.onBreak => (
          'Currently On Break',
          _WorkackColors.amberBg,
          _WorkackColors.amberText,
          Icons.pause_circle_filled_rounded,
        ),
      AttendanceSessionState.completed => (
          'Workday Completed',
          const Color(0xFFF1F5F9),
          _WorkackColors.darkSlate,
          Icons.check_circle_rounded,
        ),
      AttendanceSessionState.notJoined => (
          'Pre-Joining Period',
          const Color(0xFFF1F5F9),
          _WorkackColors.mutedSlate,
          Icons.schedule_rounded,
        ),
      AttendanceSessionState.notCheckedIn => (
          'Not Checked In Today',
          Colors.white,
          _WorkackColors.mutedSlate,
          Icons.radio_button_unchecked_rounded,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: fg, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "TODAY'S WORK SESSION",
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: _WorkackColors.mutedSlate,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
          Text(
            _IstTime.formatHhMm(session.netWorkSeconds),
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: _WorkackColors.primaryTeal,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final Color labelColor;
  final String value;
  final Color valueColor;
  final Color barColor;
  final double progress;
  final Widget? badge;

  const _MetricCard({
    required this.label,
    required this.labelColor,
    required this.value,
    required this.valueColor,
    required this.barColor,
    required this.progress,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: labelColor,
                  ),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 4),
                badge!,
              ],
            ],
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: valueColor,
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, animatedVal, _) {
                return LinearProgressIndicator(
                  value: animatedVal,
                  minHeight: 6,
                  backgroundColor: const Color(0xFFF1F5F9),
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final Color? border;

  const _StatusPill({
    required this.text,
    required this.bg,
    required this.fg,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
        border: border != null ? Border.all(color: border!) : null,
      ),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}

class _PulsingBreakBadge extends StatefulWidget {
  const _PulsingBreakBadge();

  @override
  State<_PulsingBreakBadge> createState() => _PulsingBreakBadgeState();
}

class _PulsingBreakBadgeState extends State<_PulsingBreakBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.55, end: 1.0).animate(_controller),
      child: const _StatusPill(
        text: 'ON BREAK (LIVE)',
        bg: _WorkackColors.amberBg,
        fg: _WorkackColors.amberText,
        border: _WorkackColors.amberBorder,
      ),
    );
  }
}

class _NavIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _NavIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: _WorkackColors.mutedSlate),
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  final String label;
  final Color dot;
  final Color bg;
  final Color fg;
  final Color border;

  const _LegendPill({
    required this.label,
    required this.dot,
    required this.bg,
    required this.fg,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarCellTile extends StatelessWidget {
  final CalendarDayCell cell;
  final bool isSelected;
  final VoidCallback onTap;

  const _CalendarCellTile({
    required this.cell,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Color textColor;

    if (isSelected) {
      bg = const Color(0xFFF0FDFA);
      border = _WorkackColors.primaryTeal;
      textColor = _WorkackColors.primaryTeal;
    } else if (cell.isCurrentDay) {
      bg = _WorkackColors.primaryTeal;
      border = _WorkackColors.primaryTeal;
      textColor = Colors.white;
    } else {
      switch (cell.status) {
        case 'Present':
          bg = _WorkackColors.emeraldBg;
          border = _WorkackColors.emeraldBorder;
          textColor = _WorkackColors.emeraldText;
          break;
        case 'WFH':
          bg = _WorkackColors.purpleBg;
          border = _WorkackColors.purpleBorder;
          textColor = _WorkackColors.purpleText;
          break;
        case 'Late':
          bg = _WorkackColors.amberBg;
          border = _WorkackColors.amberBorder;
          textColor = _WorkackColors.amberText;
          break;
        case 'Absent':
          bg = _WorkackColors.roseBg;
          border = _WorkackColors.roseBorder;
          textColor = _WorkackColors.roseText;
          break;
        case 'Not Joined':
        case 'Pre-Joining':
          bg = const Color(0xFFF8FAFC);
          border = const Color(0xFFE2E8F0);
          textColor = const Color(0xFF94A3B8);
          break;
        case 'Weekend':
          bg = const Color(0xFFF1F5F9);
          border = _WorkackColors.border;
          textColor = _WorkackColors.mutedSlate;
          break;
        default:
          bg = _WorkackColors.softBackground;
          border = _WorkackColors.border;
          textColor = _WorkackColors.mutedSlate;
      }
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${cell.dayNum ?? ''}',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: textColor,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              cell.status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 7.5,
                fontWeight: FontWeight.w700,
                color: textColor.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _FilterDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _WorkackColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _WorkackColors.darkSlate,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _HistoryRowCard extends StatelessWidget {
  final AttendanceRecord record;
  final VoidCallback onTap;

  const _HistoryRowCard({required this.record, required this.onTap});

  (Color bg, Color fg) _statusColors(String status) {
    switch (status) {
      case 'Present':
        return (_WorkackColors.emeraldBg, _WorkackColors.emeraldText);
      case 'WFH':
        return (_WorkackColors.purpleBg, _WorkackColors.purpleText);
      case 'Late':
        return (_WorkackColors.amberBg, _WorkackColors.amberText);
      case 'Absent':
        return (_WorkackColors.roseBg, _WorkackColors.roseText);
      case 'Leave':
        return (_WorkackColors.orangeBg, _WorkackColors.orangeText);
      default:
        return (const Color(0xFFE2E8F0), _WorkackColors.darkSlate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (statusBg, statusFg) = _statusColors(record.status);
    final dayNum = record.date.length >= 2 ? record.date.substring(0, 2) : '--';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _WorkackColors.softBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _WorkackColors.subtleBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _WorkackColors.border),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    record.day.toUpperCase(),
                    style: GoogleFonts.inter(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: _WorkackColors.mutedSlate,
                    ),
                  ),
                  Text(
                    dayNum,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: _WorkackColors.darkSlate,
                    ),
                  ),
                ],
              ),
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
                          record.date,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _WorkackColors.darkSlate,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _StatusPill(text: record.status, bg: statusBg, fg: statusFg),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'In: ${_IstTime.formatIstTime(record.checkIn)}  •  Out: ${_IstTime.formatIstTime(record.checkOut)}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _WorkackColors.mutedSlate,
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
                  record.worked,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _WorkackColors.primaryTeal,
                  ),
                ),
                Text(
                  'Break: ${record.breakDur}',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _WorkackColors.amberText,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _WorkackColors.border),
                  ),
                  child: Text(
                    record.mode,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _WorkackColors.darkSlate,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// DATE DETAIL BOTTOM SHEET (CONVERTS AttendanceDateDetailModal)
// =============================================================================

class _AttendanceDateDetailSheet extends StatelessWidget {
  final AttendanceRecord record;
  final AttendanceEmployee employee;

  const _AttendanceDateDetailSheet({
    required this.record,
    required this.employee,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
                  color: _WorkackColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${record.day}, ${record.date}',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: _WorkackColors.darkSlate,
                        ),
                      ),
                      if (employee.name.isNotEmpty)
                        Text(
                          employee.name,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _WorkackColors.mutedSlate,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _WorkackColors.emeraldBg,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: _WorkackColors.emeraldBorder),
                  ),
                  child: Text(
                    record.status,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: _WorkackColors.emeraldText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _DetailRow(
              icon: Icons.login_rounded,
              label: 'Check-In Time',
              value: _IstTime.formatIstTime(record.checkIn),
            ),
            _DetailRow(
              icon: Icons.logout_rounded,
              label: 'Check-Out Time',
              value: _IstTime.formatIstTime(record.checkOut),
            ),
            _DetailRow(
              icon: Icons.timelapse_rounded,
              label: 'Net Worked Duration',
              value: record.worked,
              valueColor: _WorkackColors.primaryTeal,
            ),
            _DetailRow(
              icon: Icons.coffee_rounded,
              label: 'Break Duration',
              value: record.breakDur,
              valueColor: _WorkackColors.amberText,
            ),
            _DetailRow(
              icon: record.mode == 'Remote' ? Icons.laptop_mac_rounded : Icons.location_city_rounded,
              label: 'Work Mode',
              value: record.mode,
            ),
            _DetailRow(
              icon: record.faceVerified ? Icons.verified_user_rounded : Icons.shield_outlined,
              label: 'Verification Status',
              value: record.faceVerified
                  ? 'Face Verified • ${record.locationVerified}'
                  : record.locationVerified,
              valueColor: record.faceVerified ? _WorkackColors.emeraldText : _WorkackColors.mutedSlate,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _WorkackColors.primaryTeal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  'Close',
                  style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _WorkackColors.softBackground,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _WorkackColors.border),
            ),
            child: Icon(icon, size: 17, color: _WorkackColors.primaryTeal),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _WorkackColors.mutedSlate,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: valueColor ?? _WorkackColors.darkSlate,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
