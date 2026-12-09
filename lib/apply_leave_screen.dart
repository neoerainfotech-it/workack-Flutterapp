import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';
import 'auth_session.dart';

// =============================================================================
// WORKACK DESIGN TOKENS
// =============================================================================

class _LeaveColors {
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

  static const Color amberBg = Color(0xFFFFFBEB);
  static const Color amberText = Color(0xFF92400E);
  static const Color amberBorder = Color(0xFFFDE68A);

  static const Color roseBg = Color(0xFFFFF1F2);
  static const Color roseText = Color(0xFFBE123C);
  static const Color roseBorder = Color(0xFFFECDD3);
}

// =============================================================================
// TYPED MODELS
// =============================================================================

enum LeavePeriodFilter {
  all('ALL'),
  today('Today'),
  thisWeek('This Week'),
  thisMonth('This Month'),
  custom('Custom Range');

  const LeavePeriodFilter(this.label);
  final String label;
}

class LeaveBalance {
  final String type;
  final int total;
  final int used;
  final int available;
  final int pending;

  const LeaveBalance({
    required this.type,
    required this.total,
    required this.used,
    required this.available,
    required this.pending,
  });

  double get usedPct => total > 0 ? (used / total).clamp(0.0, 1.0) : 0.0;
}

class LeaveRequestModel {
  final String id;
  final String leaveType;
  final String startDate;
  final String endDate;
  final DateTime? startDateRaw;
  final DateTime? endDateRaw;
  final int totalDays;
  final String duration;
  final String reason;
  final String status;
  final String submittedDate;
  final String approver;

  const LeaveRequestModel({
    required this.id,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    this.startDateRaw,
    this.endDateRaw,
    required this.totalDays,
    required this.duration,
    required this.reason,
    required this.status,
    required this.submittedDate,
    this.approver = 'Admin / HR',
  });

  factory LeaveRequestModel.fromJson(Map<String, dynamic> json) {
    final rawStart = (json['startDateRaw'] ??
            json['startDate'] ??
            json['start_date'] ??
            json['fromDate'] ??
            json['from_date'] ??
            '')
        .toString();
    final rawEnd = (json['endDateRaw'] ??
            json['endDate'] ??
            json['end_date'] ??
            json['toDate'] ??
            json['to_date'] ??
            '')
        .toString();
    final parsedStart = DateTime.tryParse(rawStart);
    final parsedEnd = DateTime.tryParse(rawEnd);

    final days = int.tryParse(
            (json['totalDays'] ?? json['total_days'] ?? json['days'] ?? '')
                .toString()) ??
        ((parsedStart != null && parsedEnd != null)
            ? math.max(1, parsedEnd.difference(parsedStart).inDays + 1)
            : 1);

    final fmt = DateFormat('dd MMM yyyy');
    final startDisplay = parsedStart != null ? fmt.format(parsedStart) : rawStart;
    final endDisplay = parsedEnd != null ? fmt.format(parsedEnd) : rawEnd;

    final rawCreated = (json['submittedDate'] ?? json['created_at'] ?? '').toString();
    final parsedCreated = DateTime.tryParse(rawCreated);
    final submittedDisplay = parsedCreated != null
        ? fmt.format(parsedCreated)
        : (rawCreated.isNotEmpty ? rawCreated : '—');

    final rawStatus = (json['status'] ?? 'Pending').toString().trim();
    final normalizedStatus = rawStatus.isEmpty
        ? 'Pending'
        : '${rawStatus[0].toUpperCase()}${rawStatus.substring(1).toLowerCase()}';

    return LeaveRequestModel(
      id: (json['id'] ?? json['request_id'] ?? '').toString(),
      leaveType: (json['leaveType'] ?? json['leave_type'] ?? 'Leave').toString(),
      startDate: startDisplay,
      endDate: endDisplay,
      startDateRaw: parsedStart,
      endDateRaw: parsedEnd,
      totalDays: days,
      duration: (json['duration'] ?? '$days ${days == 1 ? 'Day' : 'Days'}').toString(),
      reason: (json['reason'] ?? '').toString(),
      status: normalizedStatus,
      submittedDate: submittedDisplay,
      approver: (json['approverName'] ?? json['approver'] ?? json['approved_by'] ?? 'Admin / HR').toString(),
    );
  }
}

class LeaveUserProfile {
  final String name;
  final String title;
  final String department;
  final String roleName;
  final String? joiningDate;

  const LeaveUserProfile({
    this.name = 'User',
    this.title = 'Employee',
    this.department = 'Operations',
    this.roleName = 'Employee',
    this.joiningDate,
  });

  bool get isCfo => roleName.toUpperCase() == 'CFO';
}

class LeaveDashboardData {
  final List<LeaveRequestModel> requests;
  final List<LeaveBalance> balances;
  final LeaveUserProfile user;
  final String? joiningDate;

  const LeaveDashboardData({
    required this.requests,
    required this.balances,
    required this.user,
    this.joiningDate,
  });
}

// =============================================================================
// REPOSITORY INTERFACE & LIVE BACKEND IMPLEMENTATION
// =============================================================================

abstract class LeaveRepository {
  Future<LeaveDashboardData> getMyLeaves();

  Future<List<String>> getAvailableLeaveTypes();

  Future<void> submitLeaveRequest({
    required String leaveType,
    required DateTime startDate,
    required DateTime endDate,
    required int totalDays,
    required String reason,
  });

  Future<void> cancelLeaveRequest(String requestId);
}

class HttpLeaveRepository implements LeaveRepository {
  final http.Client _client;

  HttpLeaveRepository({http.Client? client}) : _client = client ?? http.Client();

  Future<({String token, String savedName, String savedRole})> _readAuth() async {
    final prefs = await SharedPreferences.getInstance();
    final token = (prefs.getString(ApiConstants.tokenKey) ??
            prefs.getString('token') ??
            prefs.getString('auth_token') ??
            prefs.getString('access_token') ??
            '')
        .trim();
    if (token.isEmpty) {
      throw const UnauthorizedException();
    }
    return (
      token: token,
      savedName: prefs.getString('full_name') ?? 'User',
      savedRole: prefs.getString('role_name') ?? 'Employee',
    );
  }

  Map<String, String> _headers(String token, {bool jsonBody = false}) {
    return {
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  dynamic _decodeBody(http.Response res, String actionLabel) {
    final clean = res.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    dynamic decoded;
    if (clean.isNotEmpty) {
      try {
        decoded = jsonDecode(clean);
      } catch (_) {}
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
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
              .map((e) => e is Map ? (e['message'] ?? e['msg'] ?? e).toString() : e.toString())
              .join(', ')
              .trim();
        }
      }
      if (res.statusCode == 401) {
        throw UnauthorizedException(
          (msg != null && msg.isNotEmpty)
              ? msg
              : 'Session expired. Please log in again.',
        );
      }
      throw Exception(
        (msg != null && msg.isNotEmpty)
            ? msg
            : 'Server error (${res.statusCode}) while $actionLabel.',
      );
    }

    if (decoded is Map &&
        (decoded['success'] == false ||
            decoded['status']?.toString().toLowerCase() == 'error')) {
      final msg = (decoded['message'] ?? decoded['error'])?.toString().trim();
      throw Exception(
        (msg != null && msg.isNotEmpty) ? msg : 'Failed while $actionLabel.',
      );
    }

    return decoded;
  }

  bool _isActivePolicy(Map<String, dynamic> item) {
    final activeFlag = item['isActive'] ?? item['is_active'];
    if (activeFlag == false ||
        activeFlag == 0 ||
        activeFlag?.toString() == '0' ||
        activeFlag?.toString().toLowerCase() == 'false') {
      return false;
    }
    final status = item['status']?.toString().trim().toLowerCase();
    if (status == 'inactive' || status == 'disabled' || status == 'archived') {
      return false;
    }
    return true;
  }

  dynamic _unwrapLeavePayload(dynamic decoded) {
    dynamic current = decoded;
    for (int i = 0; i < 4; i++) {
      if (current is Map<String, dynamic>) {
        if (current['policies'] != null) {
          current = current['policies'];
        } else if (current['balances'] != null) {
          current = current['balances'];
        } else if (current['types'] != null) {
          current = current['types'];
        } else if (current['data'] != null) {
          current = current['data'];
        } else {
          break;
        }
      } else {
        break;
      }
    }
    return current;
  }

  List<String> _parseLeaveTypesPayload(dynamic decoded) {
    final types = <String>[];
    void addUnique(String value) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty && !types.contains(trimmed)) {
        types.add(trimmed);
      }
    }

    final raw = _unwrapLeavePayload(decoded);

    if (raw is List) {
      for (final item in raw.whereType<Map<String, dynamic>>()) {
        if (!_isActivePolicy(item)) continue;
        final type = (item['leaveType'] ??
                item['leave_type'] ??
                item['type'] ??
                item['name'] ??
                '')
            .toString();
        addUnique(type);
      }
    } else if (raw is Map<String, dynamic>) {
      raw.forEach((key, val) {
        if (val is Map<String, dynamic>) {
          if (_isActivePolicy(val)) {
            final explicitType =
                (val['leaveType'] ?? val['leave_type'] ?? key).toString();
            addUnique(explicitType);
          }
        }
      });
    }

    return types;
  }

  @override
  Future<List<String>> getAvailableLeaveTypes() async {
    final auth = await _readAuth();
    final hdrs = _headers(auth.token);

    final responses = await Future.wait([
      _client
          .get(Uri.parse('${ApiConstants.leaves}/balances/my'), headers: hdrs)
          .timeout(const Duration(seconds: 15))
          .catchError((_) => http.Response('', 500)),
      _client
          .get(Uri.parse('${ApiConstants.leaves}/policies'), headers: hdrs)
          .timeout(const Duration(seconds: 15))
          .catchError((_) => http.Response('', 500)),
    ]);

    final merged = <String>[];
    for (final res in responses) {
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final clean = res.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
        if (clean.isEmpty) continue;
        try {
          final parsed = _parseLeaveTypesPayload(jsonDecode(clean));
          for (final t in parsed) {
            if (!merged.contains(t)) merged.add(t);
          }
        } catch (_) {}
      }
    }
    return merged;
  }

  List<LeaveBalance> _parseBalancesPayload(dynamic decoded) {
    final List<LeaveBalance> balances = [];

    final rawBalances = _unwrapLeavePayload(decoded);

    if (rawBalances is List) {
      for (final item in rawBalances.whereType<Map<String, dynamic>>()) {
        if (!_isActivePolicy(item)) continue;
        final type = (item['leaveType'] ??
                item['leave_type'] ??
                item['type'] ??
                item['name'] ??
                '')
            .toString()
            .trim();
        if (type.isEmpty) continue;
        final total = int.tryParse(
                (item['total'] ?? item['allocated'] ?? item['days'] ?? item['quota'] ?? 0)
                    .toString()) ??
            0;
        final used = int.tryParse(
                (item['used'] ?? item['taken'] ?? 0).toString()) ??
            0;
        final pending = int.tryParse(
                (item['pending'] ?? 0).toString()) ??
            0;
        final available = int.tryParse(
                (item['available'] ?? item['remaining'] ?? item['balance'] ?? '')
                    .toString()) ??
            math.max(0, total - used);

        balances.add(LeaveBalance(
          type: type,
          total: total,
          used: used,
          available: available,
          pending: pending,
        ));
      }
    } else if (rawBalances is Map<String, dynamic>) {
      rawBalances.forEach((type, raw) {
        if (raw is Map<String, dynamic>) {
          if (!_isActivePolicy(raw)) return;
          final total =
              int.tryParse((raw['total'] ?? raw['allocated'] ?? 0).toString()) ??
                  0;
          final used = int.tryParse((raw['used'] ?? 0).toString()) ?? 0;
          final pending = int.tryParse((raw['pending'] ?? 0).toString()) ?? 0;
          final available = int.tryParse(
                  (raw['available'] ?? raw['remaining'] ?? '').toString()) ??
              math.max(0, total - used);
          balances.add(LeaveBalance(
            type: type,
            total: total,
            used: used,
            available: available,
            pending: pending,
          ));
        }
      });
    }

    return balances;
  }

  List<dynamic> _extractRequestsList(dynamic decoded) {
    dynamic current = decoded;
    for (int i = 0; i < 4; i++) {
      if (current is List) return current;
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
    return current is List ? current : const [];
  }

  @override
  Future<LeaveDashboardData> getMyLeaves() async {
    final auth = await _readAuth();
    final hdrs = _headers(auth.token);

    final historyRes = await _client
        .get(Uri.parse('${ApiConstants.leaves}/my'), headers: hdrs)
        .timeout(const Duration(seconds: 20));

    final historyJson = _decodeBody(historyRes, 'loading leaves');
    final rawList = _extractRequestsList(historyJson);

    final requests = rawList
        .whereType<Map<String, dynamic>>()
        .map(LeaveRequestModel.fromJson)
        .toList()
      ..sort((a, b) {
        final da = a.startDateRaw ?? DateTime(1970);
        final db = b.startDateRaw ?? DateTime(1970);
        return db.compareTo(da);
      });

    final int allocatedLeaves = historyJson is Map<String, dynamic>
        ? (int.tryParse(
                (historyJson['allocated_leaves'] ??
                        historyJson['allocatedLeaves'] ??
                        12)
                    .toString()) ??
            12)
        : 12;

    List<LeaveBalance> balances = [];
    try {
      var balRes = await _client
          .get(Uri.parse('${ApiConstants.leaves}/balances/my'), headers: hdrs)
          .timeout(const Duration(seconds: 15));
      if (balRes.statusCode < 200 || balRes.statusCode >= 300) {
        balRes = await _client
            .get(Uri.parse('${ApiConstants.leaves}/policies'), headers: hdrs)
            .timeout(const Duration(seconds: 15));
      }
      if (balRes.statusCode >= 200 && balRes.statusCode < 300) {
        final cleanBal =
            balRes.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
        if (cleanBal.isNotEmpty) {
          balances = _parseBalancesPayload(jsonDecode(cleanBal));
        }
      }
    } catch (_) {}

    if (balances.isEmpty && historyJson is Map<String, dynamic>) {
      balances = _parseBalancesPayload(historyJson);
    }
    if (balances.isEmpty) {
      balances = _deriveBalancesFromRequests(requests, allocatedLeaves);
    }

    LeaveUserProfile userProfile = LeaveUserProfile(
      name: auth.savedName,
      roleName: auth.savedRole,
    );
    String? joiningDate;

    try {
      final meRes = await _client
          .get(Uri.parse(ApiConstants.me), headers: hdrs)
          .timeout(const Duration(seconds: 15));
      if (meRes.statusCode >= 200 && meRes.statusCode < 300) {
        final cleanMe = meRes.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
        final decodedMe = jsonDecode(cleanMe);
        if (decodedMe is Map<String, dynamic>) {
          final u = decodedMe['user'] is Map<String, dynamic>
              ? decodedMe['user'] as Map<String, dynamic>
              : (decodedMe['data'] is Map<String, dynamic>
                  ? decodedMe['data'] as Map<String, dynamic>
                  : decodedMe);
          joiningDate = (u['joiningDate'] ??
                  u['joining_date'] ??
                  u['date_of_joining'])
              ?.toString();
          userProfile = LeaveUserProfile(
            name: (u['name'] ?? u['fullName'] ?? u['full_name'] ?? auth.savedName)
                .toString(),
            title: (u['designation'] ?? u['jobTitle'] ?? u['job_title'] ?? 'Employee')
                .toString(),
            department: (u['department'] ?? 'Operations').toString(),
            roleName: (u['roleName'] ?? u['role'] ?? auth.savedRole).toString(),
            joiningDate: joiningDate,
          );
        }
      }
    } catch (_) {}

    return LeaveDashboardData(
      requests: requests,
      balances: balances,
      user: userProfile,
      joiningDate: joiningDate,
    );
  }

  List<LeaveBalance> _deriveBalancesFromRequests(
    List<LeaveRequestModel> requests,
    int allocatedTotal,
  ) {
    int approvedDays = 0;
    int pendingDays = 0;

    final Map<String, int> usedByType = {};
    final Map<String, int> pendingByType = {};

    for (final r in requests) {
      final s = r.status.toLowerCase();
      if (s == 'approved') {
        approvedDays += r.totalDays;
        usedByType[r.leaveType] = (usedByType[r.leaveType] ?? 0) + r.totalDays;
      } else if (s == 'pending') {
        pendingDays += r.totalDays;
        pendingByType[r.leaveType] = (pendingByType[r.leaveType] ?? 0) + r.totalDays;
      }
    }

    final remaining = math.max(0, allocatedTotal - approvedDays);
    final result = <LeaveBalance>[
      LeaveBalance(
        type: 'Annual Leave Pool',
        total: allocatedTotal,
        used: approvedDays,
        available: remaining,
        pending: pendingDays,
      ),
    ];

    final seenTypes = {...usedByType.keys, ...pendingByType.keys};
    for (final t in seenTypes) {
      final u = usedByType[t] ?? 0;
      final p = pendingByType[t] ?? 0;
      result.add(LeaveBalance(
        type: t,
        total: math.max(u + p, 1),
        used: u,
        available: 0,
        pending: p,
      ));
    }

    return result;
  }

  @override
  Future<void> submitLeaveRequest({
    required String leaveType,
    required DateTime startDate,
    required DateTime endDate,
    required int totalDays,
    required String reason,
  }) async {
    final auth = await _readAuth();

    final res = await _client
        .post(
          Uri.parse(ApiConstants.leaves),
          headers: _headers(auth.token, jsonBody: true),
          body: jsonEncode({
            'leaveType': leaveType,
            'startDate': DateFormat('yyyy-MM-dd').format(startDate),
            'endDate': DateFormat('yyyy-MM-dd').format(endDate),
            'totalDays': totalDays,
            'reason': reason,
          }),
        )
        .timeout(const Duration(seconds: 15));

    _decodeBody(res, 'submitting leave request');
  }

  @override
  Future<void> cancelLeaveRequest(String requestId) async {
    final auth = await _readAuth();

    final res = await _client
        .patch(
          Uri.parse('${ApiConstants.leaves}/$requestId/cancel'),
          headers: _headers(auth.token),
        )
        .timeout(const Duration(seconds: 15));

    _decodeBody(res, 'cancelling leave request');
  }
}

// =============================================================================
// APPLY LEAVE SCREEN (FULL LEAVE MANAGEMENT)
// =============================================================================

class ApplyLeaveScreen extends StatefulWidget {
  final LeaveRepository? repository;

  const ApplyLeaveScreen({super.key, this.repository});

  @override
  State<ApplyLeaveScreen> createState() => _ApplyLeaveScreenState();
}

class _ApplyLeaveScreenState extends State<ApplyLeaveScreen> {
  late final LeaveRepository _repo;

  List<LeaveBalance> _balances = const [];
  List<LeaveRequestModel> _requests = const [];
  LeaveUserProfile _user = const LeaveUserProfile();
  String? _joiningDate;

  bool _isLoading = true;
  String? _errorMessage;

  // Filters
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'All';
  LeavePeriodFilter _datePeriod = LeavePeriodFilter.all;
  DateTimeRange? _customRange;

  // Calendar month navigation
  late int _calendarYear;
  late int _calendarMonth;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? HttpLeaveRepository();
    final now = DateTime.now();
    _calendarYear = now.year;
    _calendarMonth = now.month;

    _loadData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) _loadData(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final data = await _repo.getMyLeaves();
      if (!mounted) return;
      setState(() {
        _requests = data.requests;
        _balances = data.balances;
        _user = data.user;
        _joiningDate = data.joiningDate;
        _isLoading = false;
      });
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      if (!silent) setState(() => _isLoading = false);
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  String _greeting() {
    final hrs = DateTime.now().hour;
    if (hrs < 12) return 'Good morning';
    if (hrs < 17) return 'Good afternoon';
    return 'Good evening';
  }

  List<LeaveRequestModel> _filteredRequests() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 6));

    return _requests.where((r) {
      if (_statusFilter != 'All' &&
          r.status.toLowerCase() != _statusFilter.toLowerCase()) {
        return false;
      }

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final match = r.id.toLowerCase().contains(q) ||
            r.leaveType.toLowerCase().contains(q) ||
            r.reason.toLowerCase().contains(q) ||
            r.approver.toLowerCase().contains(q);
        if (!match) return false;
      }

      if (_datePeriod != LeavePeriodFilter.all) {
        final d = r.startDateRaw;
        if (d == null) return false;
        final itemDate = DateTime(d.year, d.month, d.day);

        switch (_datePeriod) {
          case LeavePeriodFilter.all:
            break;
          case LeavePeriodFilter.today:
            if (itemDate != today) return false;
            break;
          case LeavePeriodFilter.thisWeek:
            if (itemDate.isBefore(weekStart) || itemDate.isAfter(weekEnd)) {
              return false;
            }
            break;
          case LeavePeriodFilter.thisMonth:
            if (itemDate.year != today.year || itemDate.month != today.month) {
              return false;
            }
            break;
          case LeavePeriodFilter.custom:
            if (_customRange != null) {
              final start = DateTime(_customRange!.start.year,
                  _customRange!.start.month, _customRange!.start.day);
              final end = DateTime(_customRange!.end.year,
                  _customRange!.end.month, _customRange!.end.day);
              if (itemDate.isBefore(start) || itemDate.isAfter(end)) {
                return false;
              }
            }
            break;
        }
      }

      return true;
    }).toList();
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: now,
          ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _LeaveColors.primaryTeal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _LeaveColors.darkSlate,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _datePeriod = LeavePeriodFilter.custom;
      });
    }
  }

  Future<void> _openApplyLeaveModal() async {
    final preloadedTypes = _balances
        .map((b) => b.type.trim())
        .where((t) => t.isNotEmpty && t != 'Annual Leave Pool')
        .toList();

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ApplyLeaveModalSheet(
        repository: _repo,
        joiningDate: _joiningDate,
        initialLeaveTypes: preloadedTypes,
      ),
    );
    if (submitted == true && mounted) {
      _showToast('Leave request submitted successfully!', isError: false);
      await _loadData();
    }
  }

  Future<void> _cancelRequest(String id) async {
    try {
      await _repo.cancelLeaveRequest(id);
      if (!mounted) return;
      _showToast('Leave request cancelled.', isError: false);
      await _loadData();
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      _showToast(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  void _openDetailModal(LeaveRequestModel req) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LeaveDetailModalSheet(
        request: req,
        onCancel: req.status == 'Pending'
            ? () {
                Navigator.of(context).pop();
                _cancelRequest(req.id);
              }
            : null,
      ),
    );
  }

  void _showToast(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.white),
        ),
        backgroundColor: isError ? _LeaveColors.roseText : _LeaveColors.primaryTeal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final poolBalance = _balances.isNotEmpty ? _balances.first : null;
    final totalAllocated = poolBalance?.total ?? 0;
    final totalUsed = poolBalance?.used ?? 0;
    final totalAvailable = poolBalance?.available ?? 0;
    final utilizationPct =
        totalAllocated > 0 ? ((totalUsed / totalAllocated) * 100).roundToDouble() : 0.0;

    final filtered = _filteredRequests();
    final approvedList =
        _requests.where((r) => r.status.toLowerCase() == 'approved').toList();

    return Scaffold(
      backgroundColor: _LeaveColors.softBackground,
      body: SafeArea(
        child: RefreshIndicator(
          color: _LeaveColors.primaryTeal,
          onRefresh: () => _loadData(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 64),
            children: [
              _buildHeroCard(
                totalAllocated: totalAllocated,
                totalAvailable: totalAvailable,
                totalUsed: totalUsed,
                utilizationPct: utilizationPct,
              ),
              const SizedBox(height: 16),
              if (_errorMessage != null) _buildErrorBanner(),
              if (_balances.isNotEmpty) ...[
                _buildBalancesGrid(),
                const SizedBox(height: 16),
              ],
              _buildUpcomingTimeOffCard(approvedList),
              const SizedBox(height: 16),
              _buildLeaveCalendarCard(),
              const SizedBox(height: 16),
              _buildRequestsLogCard(filtered),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. HERO — LEAVE COMMAND HEADER
  // ===========================================================================

  Widget _buildHeroCard({
    required int totalAllocated,
    required int totalAvailable,
    required int totalUsed,
    required double utilizationPct,
  }) {
    final roleLine = _user.isCfo
        ? 'Executive • Finance'
        : '${_user.title} • ${_user.department}';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _LeaveColors.border),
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
              const Icon(Icons.flight_takeoff_rounded,
                  size: 16, color: _LeaveColors.primaryTeal),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_greeting().toUpperCase()}, ${_user.name.toUpperCase()}',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: _LeaveColors.primaryTeal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            roleLine.toUpperCase(),
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: _LeaveColors.primaryTeal,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _user.isCfo ? 'CFO TIME OFF & LEAVE' : 'MY LEAVE MANAGEMENT',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
              color: _LeaveColors.darkSlate,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Manage your personal leave balances, track submitted requests, and review approval history.',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: _LeaveColors.mutedSlate,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                '${DateTime.now().year} LEAVE CYCLE',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _LeaveColors.mutedSlate,
                ),
              ),
              const Text('•', style: TextStyle(color: _LeaveColors.mutedSlate)),
              Text(
                '$totalAllocated TOTAL DAYS',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: _LeaveColors.darkSlate,
                ),
              ),
              const Text('•', style: TextStyle(color: _LeaveColors.mutedSlate)),
              Text(
                '$totalAvailable DAYS REMAINING',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: _LeaveColors.emeraldText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 340;
              final applyBtn = ElevatedButton.icon(
                onPressed: _openApplyLeaveModal,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(
                  'Apply Leave',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _LeaveColors.primaryTeal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              );

              final utilBox = Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _LeaveColors.softBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _LeaveColors.subtleBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _UtilizationRing(percent: utilizationPct),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'UTILIZATION',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: _LeaveColors.darkSlate,
                          ),
                        ),
                        Text(
                          '$totalUsed Days Used',
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _LeaveColors.emerald,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    applyBtn,
                    const SizedBox(height: 10),
                    utilBox,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: applyBtn),
                  const SizedBox(width: 12),
                  utilBox,
                ],
              );
            },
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
        color: _LeaveColors.roseBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _LeaveColors.roseBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _LeaveColors.roseText, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _LeaveColors.roseText,
              ),
            ),
          ),
          TextButton(
            onPressed: () => _loadData(),
            child: Text(
              'Retry',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _LeaveColors.roseText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. LEAVE BALANCE CARDS
  // ===========================================================================

  Widget _buildBalancesGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 600 ? 4 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _balances.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 126,
          ),
          itemBuilder: (context, index) {
        final b = _balances[index];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _LeaveColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      b.type,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _LeaveColors.darkSlate,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: _LeaveColors.primaryTeal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${b.available} Avail',
                      style: GoogleFonts.inter(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: _LeaveColors.primaryTeal,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${b.available}',
                    style: GoogleFonts.inter(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: _LeaveColors.darkSlate,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Days',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _LeaveColors.mutedSlate,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Used: ${b.used} • Pending: ${b.pending}',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: _LeaveColors.mutedSlate,
                    ),
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: Stack(
                      children: [
                        Container(height: 7, color: const Color(0xFFF1F5F9)),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: b.usedPct),
                          duration: const Duration(milliseconds: 800),
                          curve: Curves.easeOutCubic,
                          builder: (context, animatedPct, _) {
                            return FractionallySizedBox(
                              widthFactor: animatedPct,
                              child: Container(
                                height: 7,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      _LeaveColors.primaryTeal,
                                      _LeaveColors.emerald,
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
            ],
          ),
        );
      },
        );
      },
    );
  }

  // ===========================================================================
  // 3. UPCOMING TIME OFF CARD
  // ===========================================================================

  Widget _buildUpcomingTimeOffCard(List<LeaveRequestModel> approvedList) {
    final nextApproved = approvedList.isNotEmpty ? approvedList.first : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _LeaveColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.flight_takeoff_rounded,
                      size: 16, color: _LeaveColors.primaryTeal),
                  const SizedBox(width: 6),
                  Text(
                    'UPCOMING TIME OFF',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _LeaveColors.darkSlate,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _LeaveColors.emeraldBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${approvedList.length} Approved',
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _LeaveColors.emerald,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (nextApproved != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _LeaveColors.emeraldBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _LeaveColors.emeraldBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        nextApproved.leaveType,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _LeaveColors.emeraldText,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _LeaveColors.emeraldBorder),
                        ),
                        child: Text(
                          nextApproved.duration,
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: _LeaveColors.emeraldText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${nextApproved.startDate} — ${nextApproved.endDate}',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _LeaveColors.emeraldText,
                    ),
                  ),
                  if (nextApproved.reason.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      nextApproved.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _LeaveColors.emeraldText,
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _LeaveColors.softBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _LeaveColors.border),
              ),
              child: Text(
                'No upcoming approved leaves.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _LeaveColors.mutedSlate,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 4. DYNAMIC LEAVE CALENDAR (MONDAY-FIRST)
  // ===========================================================================

  Widget _buildLeaveCalendarCard() {
    final firstDay = DateTime(_calendarYear, _calendarMonth, 1);
    final daysInMonth = DateTime(_calendarYear, _calendarMonth + 1, 0).day;
    final mondayOffset = (firstDay.weekday - 1) % 7;
    final monthName = DateFormat('MMMM yyyy').format(firstDay);

    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _LeaveColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _CalNavBtn(
                icon: Icons.chevron_left_rounded,
                onTap: () => setState(() {
                  final prev = DateTime(_calendarYear, _calendarMonth - 1, 1);
                  _calendarYear = prev.year;
                  _calendarMonth = prev.month;
                }),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _user.isCfo ? 'CFO Leave Calendar' : 'My Leave Calendar',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _LeaveColors.darkSlate,
                      ),
                    ),
                    Text(
                      monthName,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _LeaveColors.mutedSlate,
                      ),
                    ),
                  ],
                ),
              ),
              _CalNavBtn(
                icon: Icons.chevron_right_rounded,
                onTap: () => setState(() {
                  final next = DateTime(_calendarYear, _calendarMonth + 1, 1);
                  _calendarYear = next.year;
                  _calendarMonth = next.month;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: weekdays
                .map((d) => Expanded(
                      child: Center(
                        child: Text(
                          d.toUpperCase(),
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _LeaveColors.mutedSlate,
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: mondayOffset + daysInMonth,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, index) {
              if (index < mondayOffset) return const SizedBox.shrink();
              final day = index - mondayOffset + 1;
              final date = DateTime(_calendarYear, _calendarMonth, day);
              final match = _findRequestForDate(date);

              Color bg = _LeaveColors.softBackground;
              Color border = _LeaveColors.border;
              Color fg = _LeaveColors.darkSlate;

              if (match != null) {
                switch (match.status.toLowerCase()) {
                  case 'approved':
                    bg = _LeaveColors.emeraldBg;
                    border = _LeaveColors.emeraldBorder;
                    fg = _LeaveColors.emeraldText;
                    break;
                  case 'pending':
                    bg = _LeaveColors.amberBg;
                    border = _LeaveColors.amberBorder;
                    fg = _LeaveColors.amberText;
                    break;
                  case 'rejected':
                    bg = _LeaveColors.roseBg;
                    border = _LeaveColors.roseBorder;
                    fg = _LeaveColors.roseText;
                    break;
                }
              }

              return InkWell(
                onTap: match != null ? () => _openDetailModal(match) : null,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: border),
                  ),
                  child: Center(
                    child: Text(
                      '$day',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: match != null ? FontWeight.w900 : FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  LeaveRequestModel? _findRequestForDate(DateTime day) {
    final target = DateTime(day.year, day.month, day.day);
    for (final r in _requests) {
      if (r.startDateRaw == null) continue;
      final start = DateTime(
          r.startDateRaw!.year, r.startDateRaw!.month, r.startDateRaw!.day);
      final end = r.endDateRaw != null
          ? DateTime(r.endDateRaw!.year, r.endDateRaw!.month, r.endDateRaw!.day)
          : start;
      if (!target.isBefore(start) && !target.isAfter(end)) {
        return r;
      }
    }
    return null;
  }

  // ===========================================================================
  // 5. MY LEAVE REQUESTS LOG
  // ===========================================================================

  Widget _buildRequestsLogCard(List<LeaveRequestModel> filtered) {
    const statusOptions = ['All', 'Pending', 'Approved', 'Rejected', 'Cancelled'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _LeaveColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _user.isCfo ? 'My CFO Leave Requests' : 'My Leave Requests',
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _LeaveColors.darkSlate,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Track your submitted requests and approval progress',
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: _LeaveColors.mutedSlate,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            style: GoogleFonts.inter(fontSize: 13, color: _LeaveColors.darkSlate),
            decoration: InputDecoration(
              hintText: 'Search request...',
              hintStyle: GoogleFonts.inter(fontSize: 12, color: _LeaveColors.mutedSlate),
              prefixIcon: const Icon(Icons.search_rounded,
                  size: 18, color: _LeaveColors.mutedSlate),
              filled: true,
              fillColor: _LeaveColors.softBackground,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _LeaveColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _LeaveColors.border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _LeaveDropdown<LeavePeriodFilter>(
                  value: _datePeriod,
                  items: LeavePeriodFilter.values
                      .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                      .toList(),
                  onChanged: (val) {
                    if (val == null) return;
                    if (val == LeavePeriodFilter.custom) {
                      _pickCustomRange();
                    } else {
                      setState(() => _datePeriod = val);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _LeaveDropdown<String>(
                  value: _statusFilter,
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
            ],
          ),
          const SizedBox(height: 14),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: CircularProgressIndicator(color: _LeaveColors.primaryTeal),
              ),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.event_available_rounded,
                        size: 38, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 8),
                    Text(
                      'No leave requests found',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _LeaveColors.mutedSlate,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _searchQuery.isNotEmpty ||
                              _statusFilter != 'All' ||
                              _datePeriod != LeavePeriodFilter.all
                          ? 'No requests match your selected search or filter criteria.'
                          : "You haven't submitted any personal leave requests yet.",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: _LeaveColors.mutedSlate,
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
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final req = filtered[index];
                return _LeaveRequestTile(
                  request: req,
                  onTap: () => _openDetailModal(req),
                  onCancel: req.status == 'Pending'
                      ? () => _cancelRequest(req.id)
                      : null,
                );
              },
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// SUB-WIDGETS & MODALS
// =============================================================================

class _UtilizationRing extends StatelessWidget {
  final double percent;

  const _UtilizationRing({required this.percent});

  @override
  Widget build(BuildContext context) {
    final target = (percent / 100.0).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) {
        return SizedBox(
          width: 48,
          height: 48,
          child: CustomPaint(
            painter: _UtilRingPainter(progress: val),
            child: Center(
              child: Text(
                '${percent.round()}%',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: _LeaveColors.darkSlate,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _UtilRingPainter extends CustomPainter {
  final double progress;

  const _UtilRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 5) / 2;

    final track = Paint()
      ..color = _LeaveColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;

    final active = Paint()
      ..color = _LeaveColors.emerald
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      active,
    );
  }

  @override
  bool shouldRepaint(covariant _UtilRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _CalNavBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CalNavBtn({required this.icon, required this.onTap});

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
        child: Icon(icon, size: 20, color: _LeaveColors.mutedSlate),
      ),
    );
  }
}

class _LeaveDropdown<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _LeaveDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _LeaveColors.softBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _LeaveColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _LeaveColors.darkSlate,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _LeaveRequestTile extends StatelessWidget {
  final LeaveRequestModel request;
  final VoidCallback onTap;
  final VoidCallback? onCancel;

  const _LeaveRequestTile({
    required this.request,
    required this.onTap,
    this.onCancel,
  });

  (Color bg, Color fg) _statusStyle(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return (_LeaveColors.emeraldBg, _LeaveColors.emeraldText);
      case 'pending':
        return (_LeaveColors.amberBg, _LeaveColors.amberText);
      case 'rejected':
        return (_LeaveColors.roseBg, _LeaveColors.roseText);
      default:
        return (const Color(0xFFE2E8F0), _LeaveColors.darkSlate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _statusStyle(request.status);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _LeaveColors.softBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _LeaveColors.subtleBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (request.id.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _LeaveColors.border),
                    ),
                    child: Text(
                      '#${request.id}',
                      style: GoogleFonts.robotoMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _LeaveColors.darkSlate,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    request.leaveType,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _LeaveColors.darkSlate,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    request.status,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${request.startDate} — ${request.endDate} (${request.duration})',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _LeaveColors.mutedSlate,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Submitted: ${request.submittedDate}',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: _LeaveColors.mutedSlate,
                    ),
                  ),
                ),
                if (onCancel != null)
                  TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: _LeaveColors.roseText,
                    ),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                const Icon(Icons.chevron_right_rounded,
                    size: 18, color: _LeaveColors.mutedSlate),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplyLeaveModalSheet extends StatefulWidget {
  final LeaveRepository repository;
  final String? joiningDate;
  final List<String> initialLeaveTypes;

  const _ApplyLeaveModalSheet({
    required this.repository,
    this.joiningDate,
    this.initialLeaveTypes = const [],
  });

  @override
  State<_ApplyLeaveModalSheet> createState() => _ApplyLeaveModalSheetState();
}

class _ApplyLeaveModalSheetState extends State<_ApplyLeaveModalSheet> {
  static const List<String> _fallbackTypes = [
    'Casual Leave',
    'Sick Leave',
    'Earned Leave',
    'Unpaid Leave',
  ];

  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();

  late List<String> _types;
  late String _leaveType;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _loadingTypes = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _types = widget.initialLeaveTypes.isNotEmpty
        ? List<String>.from(widget.initialLeaveTypes)
        : List<String>.from(_fallbackTypes);
    _leaveType = _types.first;
    _loadLeaveTypes();
  }

  Future<void> _loadLeaveTypes() async {
    try {
      final fetched = await widget.repository.getAvailableLeaveTypes();
      if (!mounted) return;
      if (fetched.isNotEmpty) {
        setState(() {
          _types = fetched;
          if (!_types.contains(_leaveType)) {
            _leaveType = _types.first;
          }
          _loadingTypes = false;
        });
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _loadingTypes = false);
  }

  int get _days {
    if (_startDate == null || _endDate == null) return 0;
    if (_endDate!.isBefore(_startDate!)) return 0;
    return _endDate!.difference(_startDate!).inDays + 1;
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final now = DateTime.now();
    final minDate = (widget.joiningDate != null
            ? DateTime.tryParse(widget.joiningDate!)
            : null) ??
        now.subtract(const Duration(days: 30));

    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? (_startDate ?? now) : (_endDate ?? _startDate ?? now),
      firstDate: minDate,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_startDate == null || _endDate == null || _days <= 0) {
      setState(() => _error = 'Please select a valid start and end date.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await widget.repository.submitLeaveRequest(
        leaveType: _leaveType,
        startDate: _startDate!,
        endDate: _endDate!,
        totalDays: _days,
        reason: _reasonCtrl.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(false);
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _LeaveColors.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Apply for Leave',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _LeaveColors.darkSlate,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('leave_type_${_leaveType}_${_types.length}'),
                initialValue: _types.contains(_leaveType) ? _leaveType : null,
                decoration: InputDecoration(
                  labelText: 'Leave Type',
                  suffixIcon: _loadingTypes
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: _types
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _leaveType = v);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(true),
                      icon: const Icon(Icons.calendar_today_rounded, size: 15),
                      label: Text(
                        _startDate != null
                            ? DateFormat('dd MMM yyyy').format(_startDate!)
                            : 'Start Date',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(false),
                      icon: const Icon(Icons.calendar_today_rounded, size: 15),
                      label: Text(
                        _endDate != null
                            ? DateFormat('dd MMM yyyy').format(_endDate!)
                            : 'End Date',
                      ),
                    ),
                  ),
                ],
              ),
              if (_days > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'Duration: $_days ${_days == 1 ? 'Day' : 'Days'}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _LeaveColors.primaryTeal,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Reason',
                  hintText: 'Briefly describe the reason for leave...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Please enter a reason' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _LeaveColors.roseBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _LeaveColors.roseBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: _LeaveColors.roseText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _LeaveColors.roseText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _LeaveColors.primaryTeal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Submit Leave Request',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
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

class _LeaveDetailModalSheet extends StatelessWidget {
  final LeaveRequestModel request;
  final VoidCallback? onCancel;

  const _LeaveDetailModalSheet({required this.request, this.onCancel});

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
                  color: _LeaveColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              request.leaveType,
              style: GoogleFonts.inter(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: _LeaveColors.darkSlate,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Status: ${request.status}',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _LeaveColors.primaryTeal,
              ),
            ),
            const SizedBox(height: 16),
            _DetailItem(label: 'Dates', value: '${request.startDate} — ${request.endDate}'),
            _DetailItem(label: 'Duration', value: request.duration),
            _DetailItem(label: 'Submitted', value: request.submittedDate),
            _DetailItem(label: 'Approver', value: request.approver),
            if (request.reason.isNotEmpty)
              _DetailItem(label: 'Reason', value: request.reason),
            const SizedBox(height: 14),
            Row(
              children: [
                if (onCancel != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onCancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _LeaveColors.roseText,
                        side: const BorderSide(color: _LeaveColors.roseBorder),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel Request'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _LeaveColors.primaryTeal,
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
    );
  }
}

class _DetailItem extends StatelessWidget {
  final String label;
  final String value;

  const _DetailItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _LeaveColors.mutedSlate,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _LeaveColors.darkSlate,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
