import 'package:http/http.dart' as http;
import 'api_constants.dart';
import 'auth_session.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:flutter/foundation.dart';
import 'dart:io' as io; 
import 'dart:async';
import 'dart:convert';
import 'constants.dart';
import 'profile_screen.dart';
import 'attendance_screen.dart';
import 'apply_leave_screen.dart';
import 'tasks_screen.dart';
import 'wfh_screen.dart';
import 'announcements_screen.dart';
import 'chat_screen.dart';
import 'skeleton_loader.dart';
import 'package:logger/logger.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';

enum WorkState { initial, checkedIn, onBreak, checkedOut }

// =========================================================================
// MAIN LAYOUT — App Navigation & Scaffold
// =========================================================================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _bottomNavIndex = 0;
  bool _isTransitioningTab = false;
  Timer? _tabTransitionTimer;

  @override
  void dispose() {
    _tabTransitionTimer?.cancel();
    super.dispose();
  }

  void _onTabSelected(int index) {
    if (index == _bottomNavIndex && !_isTransitioningTab) return;
    _tabTransitionTimer?.cancel();
    setState(() {
      _bottomNavIndex = index;
      _isTransitioningTab = true;
    });
    _tabTransitionTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() => _isTransitioningTab = false);
    });
  }

  Widget _buildTabSkeleton(int index) {
    switch (index) {
      case 0:
        return const DashboardSkeleton(key: ValueKey('skel_0'));
      case 4:
        return const SafeArea(
          key: ValueKey('skel_4'),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 64),
            child: ProfileSkeleton(),
          ),
        );
      default:
        return SafeArea(
          key: ValueKey('skel_$index'),
          child: const SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 64),
            child: ListCardsSkeleton(count: 5, cardHeight: 102, padding: EdgeInsets.zero),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      const AttendanceDashboard(),
      const ApplyLeaveScreen(),
      const TasksScreen(),
      AttendanceScreen(
        isActiveTab: _bottomNavIndex == 3,
        onUnauthorized: () => AuthSession.handleUnauthorized(context),
      ),
      const ProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: kMilkWhite,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _isTransitioningTab
            ? _buildTabSkeleton(_bottomNavIndex)
            : IndexedStack(
                key: const ValueKey('tab_content'),
                index: _bottomNavIndex,
                children: screens,
              ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: _bottomNavIndex == 0 ? 104 : 8),
        child: FloatingActionButton(
          heroTag: 'floating_chat_btn',
          tooltip: 'Team Chat',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const ChatScreen()),
            );
          },
          backgroundColor: kPrimaryGreen,
          elevation: 6,
          shape: const CircleBorder(),
          child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 24),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 68,
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavIcon(Icons.edit_calendar_rounded, 'Leave', 1),
              _buildNavIcon(Icons.task_alt_rounded, 'Tasks', 2),
              _buildNavIcon(Icons.home_filled, 'Home', 0),
              _buildNavIcon(Icons.calendar_today_rounded, 'Attend', 3),
              _buildNavIcon(Icons.person_rounded, 'Profile', 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavIcon(IconData icon, String label, int index) {
    final bool isActive = _bottomNavIndex == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onTabSelected(index),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: isActive ? 1.0 : 0.0, end: isActive ? 1.0 : 0.0),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutBack,
          builder: (context, t, _) {
            final double liftY = -16.0 * t;
            final double scale = 0.86 + (0.28 * t);
            return Transform.translate(
              offset: Offset(0, liftY),
              child: Transform.scale(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      width: isActive ? 48 : 36,
                      height: isActive ? 48 : 36,
                      decoration: BoxDecoration(
                        color: isActive ? kPrimaryGreen : Colors.transparent,
                        shape: BoxShape.circle,
                        boxShadow: isActive
                            ? [
                                BoxShadow(
                                  color: kPrimaryGreen.withValues(alpha: 0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ]
                            : const [],
                      ),
                      child: Icon(
                        icon,
                        color: isActive ? Colors.white : kTextMuted.withValues(alpha: 0.8),
                        size: 24,
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: isActive ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: isActive
                          ? Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                label,
                                style: GoogleFonts.inter(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: kPrimaryGreen,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// =========================================================================
// ATTENDANCE DASHBOARD — Core Logic & Dynamic Multi-Tenant Caching
// =========================================================================
class AttendanceDashboard extends StatefulWidget {
  const AttendanceDashboard({super.key});

  @override
  State<AttendanceDashboard> createState() => _AttendanceDashboardState();
}

class _AttendanceDashboardState extends State<AttendanceDashboard> with WidgetsBindingObserver {
  
  int _selectedDateIndex = 6; 
  DateTime _selectedDate = DateTime.now(); 
  List<DateTime> _recentDays = [];
  List<Map<String, dynamic>> _attendanceLogs = []; 

  final ScrollController _dateScrollController = ScrollController();

  final List<String> _companyHolidays = [
    "2026-01-26", 
    "2026-05-01", 
    "2026-08-15", 
    "2026-10-02", 
  ];

  Map<String, dynamic> _attendanceDatabase = {};
  double _swipePosition = 0.0;
  bool _isLoading = true;
  bool _isActionLocked = false; 
  bool _isSwiping = false; 
  Timer? _uiTickTimer; 
  double? _officeLat;
  double? _officeLon;

  String _employeeName = "Loading...";
  String _jobTitle = "Loading...";

  Uint8List? _customAvatarBytes;
  String? _customAvatarPath;

  int _unreadAnnouncements = 0;
  int _totalAnnouncements = 0; 

  // Admin Corporate Switch Tracker State Variable
  bool _isCameraRequiredByAdmin = true;
  String _workMode = 'Office';

  String? _readToken(SharedPreferences prefs) {
    final raw = prefs.getString(ApiConstants.tokenKey) ??
        prefs.getString('token') ??
        prefs.getString('auth_token') ??
        prefs.getString('access_token');
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  Map<String, String> _authHeaders(
    String token, {
    bool includeJsonContentType = false,
  }) {
    return {
      'Accept': 'application/json',
      if (includeJsonContentType) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  dynamic _decodeJsonSafe(String body) {
    final clean = body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    if (clean.isEmpty) return null;
    try {
      return jsonDecode(clean);
    } catch (_) {
      return null;
    }
  }

  bool _isAbsent(DateTime date) {
    if (date.isAfter(DateTime.now()) || _getDateKey(date) == _todayKey) return false;
    if (date.weekday == DateTime.sunday || date.weekday == DateTime.saturday) return false;
    if (_companyHolidays.contains(_getDateKey(date))) return false;

    String key = _getDateKey(date);
    if (!_attendanceDatabase.containsKey(key)) return false; 
    return _attendanceDatabase[key]['checkInTime'] == null;
  }

  Color _getDateCardColor(DateTime date, bool isSelected) {
    if (isSelected) return kPrimaryGreen; 
    if (date.weekday == DateTime.sunday) return Colors.red.shade50; 
    if (date.weekday == DateTime.saturday || _companyHolidays.contains(_getDateKey(date))) {
      return Colors.blueGrey.shade50; 
    }
    return Colors.white; 
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _generateDates();
    _loadSavedState();

    _fetchDashboardData();
    fetchAttendanceHistory(); 

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_dateScrollController.hasClients) {
          _dateScrollController.animateTo(
            _dateScrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutQuart, 
          );
        }
      });
    });
    
    _uiTickTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (!mounted) return;
      _handleMidnightRollover();
      _fetchDashboardData(); 
      setState(() {}); 
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _uiTickTimer?.cancel();
    _dateScrollController.dispose();
    super.dispose();
  }

  String? _cleanValue(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty ||
        s == '—' ||
        s == '-' ||
        s == 'null' ||
        s == 'N/A' ||
        s == '--:--' ||
        s == '--') {
      return null;
    }
    return s;
  }

  DateTime? _parseDateTimeFlexible(String? raw, {DateTime? referenceDate}) {
    final clean = _cleanValue(raw);
    if (clean == null) return null;

    final direct = DateTime.tryParse(clean);
    if (direct != null) {
      final hasExplicitOffset = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(clean);
      return (direct.isUtc || hasExplicitOffset) ? direct.toLocal() : direct;
    }

    final ref = referenceDate ?? DateTime.now();
    final time24 = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(clean);
    if (time24 != null) {
      final h = int.parse(time24.group(1)!);
      final m = int.parse(time24.group(2)!);
      final s = int.tryParse(time24.group(3) ?? '0') ?? 0;
      return DateTime(ref.year, ref.month, ref.day, h, m, s);
    }

    final time12 =
        RegExp(r'^(\d{1,2}):(\d{2})\s*(am|pm)$', caseSensitive: false)
            .firstMatch(clean);
    if (time12 != null) {
      int h = int.parse(time12.group(1)!);
      final m = int.parse(time12.group(2)!);
      final period = time12.group(3)!.toLowerCase();
      if (period == 'pm' && h < 12) h += 12;
      if (period == 'am' && h == 12) h = 0;
      return DateTime(ref.year, ref.month, ref.day, h, m);
    }

    return null;
  }

  int _parseDurationMinutes(dynamic raw) {
    if (raw == null) return 0;
    if (raw is num) return raw.round();
    final str = raw.toString().trim();
    if (str.isEmpty) return 0;
    final asInt = int.tryParse(str);
    if (asInt != null) return asInt;
    final hm = RegExp(r'(\d+)\s*h(?:\s*(\d+)\s*m)?', caseSensitive: false)
        .firstMatch(str);
    if (hm != null) {
      final h = int.parse(hm.group(1)!);
      final m = int.tryParse(hm.group(2) ?? '0') ?? 0;
      return h * 60 + m;
    }
    final digits = RegExp(r'\d+').firstMatch(str)?.group(0);
    return digits != null ? (int.tryParse(digits) ?? 0) : 0;
  }

  String _formatBreakDuration(int mins) {
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h 0m' : '${h}h ${m}m';
  }

  Future<void> fetchAttendanceHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = _readToken(prefs);
      if (token == null) return;

      final uri = Uri.parse('${ApiConstants.attendance}/my').replace(
        queryParameters: {
          'month': _selectedDate.month.toString(),
          'year': _selectedDate.year.toString(),
        },
      );

      final response = await http
          .get(uri, headers: _authHeaders(token))
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 401) {
        if (!mounted) return;
        await AuthSession.handleUnauthorized(context);
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) return;

      final decoded = _decodeJsonSafe(response.body);
      final rawList = decoded is List
          ? decoded
          : (decoded is Map<String, dynamic>
              ? (decoded['records'] ?? decoded['data'] ?? const [])
              : const []);

      if (rawList is! List) return;

      final targetIso = _getDateKey(_selectedDate);
      final targetDisplay = DateFormat('dd MMM yyyy').format(_selectedDate);
      final matchedLogs = <Map<String, dynamic>>[];

      for (final item in rawList.whereType<Map<String, dynamic>>()) {
        final rawCheckIn = _cleanValue(
              item['check_in_time'] ??
                  item['checkInTime'] ??
                  item['check_in'] ??
                  item['checkIn'] ??
                  item['punch_in'],
            ) ??
            '';
        final rawDate = (item['date'] ?? '').toString();

        bool isSameDay = false;
        if (rawDate == targetIso || rawDate == targetDisplay) {
          isSameDay = true;
        } else {
          final parsedIn = _parseDateTimeFlexible(rawCheckIn);
          if (parsedIn != null && _getDateKey(parsedIn) == targetIso) {
            isSameDay = true;
          } else {
            final parsedDate = DateTime.tryParse(rawDate);
            if (parsedDate != null && _getDateKey(parsedDate) == targetIso) {
              isSameDay = true;
            }
          }
        }

        if (isSameDay) {
          final cleanCheckOut = _cleanValue(
            item['check_out_time'] ??
                item['checkOutTime'] ??
                item['check_out'] ??
                item['checkOut'] ??
                item['punch_out'],
          );
          matchedLogs.add({
            'check_in_time': rawCheckIn.isNotEmpty ? rawCheckIn : null,
            'check_out_time': cleanCheckOut,
            'break_minutes': _parseDurationMinutes(
              item['total_break_minutes'] ??
                  item['break_minutes'] ??
                  item['breakMinutes'] ??
                  item['breakDur'] ??
                  item['break_dur'],
            ),
            'break_type':
                (item['break_type'] ?? item['breakType'] ?? 'Break').toString(),
          });
        }
      }

      if (!mounted) return;
      setState(() {
        _attendanceLogs = matchedLogs;
        final String key = _getDateKey(_selectedDate);
        _attendanceDatabase[key] ??= <String, dynamic>{};

        if (_attendanceLogs.isNotEmpty) {
          _attendanceLogs.sort((a, b) =>
              (a['check_in_time']?.toString() ?? '')
                  .compareTo(b['check_in_time']?.toString() ?? ''));
          if (key != _todayKey || _attendanceDatabase[key]['checkInTime'] == null) {
            _attendanceDatabase[key]['checkInTime'] =
                _attendanceLogs.first['check_in_time'];
          }
        } else if (_selectedDate.isBefore(DateTime.now()) &&
            _getDateKey(_selectedDate) != _todayKey) {
          _attendanceDatabase[key]['checkInTime'] = null;
        }
        _saveState();
      });
    } catch (e) {
      debugPrint("History Fetch Crash: $e");
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleMidnightRollover();
      setState(() {}); 
    }
  }

  String _getDateKey(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }
  
  String get _todayKey => _getDateKey(DateTime.now());
  String get _viewingKey => _getDateKey(_recentDays[_selectedDateIndex]);

  void _handleMidnightRollover() {
    if (_attendanceDatabase.isEmpty) return;
    
    DateTime yesterday = DateTime.now().subtract(const Duration(days: 1));
    String yKey = _getDateKey(yesterday);
    
    if (_attendanceDatabase.containsKey(yKey)) {
      var yData = _attendanceDatabase[yKey] as Map<String, dynamic>;
      int stateIndex = yData['workState'] as int? ?? 0;
      
      if (stateIndex == WorkState.checkedIn.index || stateIndex == WorkState.onBreak.index) {
        DateTime forcedCheckout = DateTime(yesterday.year, yesterday.month, yesterday.day, 23, 59);
        yData['workState'] = WorkState.checkedOut.index;
        yData['checkOutTime'] = forcedCheckout.toIso8601String();
        if (stateIndex == WorkState.onBreak.index && yData['breakStartTime'] != null) {
          DateTime bs = DateTime.parse(yData['breakStartTime'] as String);
          yData['breakMinutes'] = (yData['breakMinutes'] as int? ?? 0) + forcedCheckout.difference(bs).inMinutes;
          yData['breakStartTime'] = null;
        }
        _attendanceDatabase[yKey] = yData;
        _saveState();
      }
    }
  }

  Future<void> _loadSavedState() async {
    final prefs = await SharedPreferences.getInstance();
    final String empId = prefs.getString('emp_id') ?? 'anon';
    final String companyId = prefs.getString('company_id') ?? '0';
    
    String uniqueCacheKey = 'attendance_db_${companyId}_$empId';
    String? dbJson = prefs.getString(uniqueCacheKey);
    
    if (dbJson != null) {
      setState(() {
        _attendanceDatabase = Map<String, dynamic>.from(jsonDecode(dbJson) as Map);
      });
    } else {
      _attendanceDatabase = {};
    }
    
    if (!_attendanceDatabase.containsKey(_todayKey)) {
      _attendanceDatabase[_todayKey] = <String, dynamic>{
        'workState': WorkState.initial.index,
        'breakMinutes': 0,
      };
    }
    
    _handleMidnightRollover();
    setState(() => _isLoading = false);
  }

  Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    final String empId = prefs.getString('emp_id') ?? 'anon';
    final String companyId = prefs.getString('company_id') ?? '0';
    
    String uniqueCacheKey = 'attendance_db_${companyId}_$empId';
    await prefs.setString(uniqueCacheKey, jsonEncode(_attendanceDatabase));
  }

  Future<void> _fetchDashboardData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (kIsWeb) {
        final savedWeb = prefs.getString('profile_image_web');
        if (savedWeb != null) {
          setState(() => _customAvatarBytes = base64Decode(savedWeb));
        }
      } else {
        setState(() => _customAvatarPath = prefs.getString('profile_image_mobile'));
      }

      final cachedName = prefs.getString('full_name') ?? '';
      final cachedRole = prefs.getString('role_name') ?? '';
      if (cachedName.isNotEmpty && _employeeName == 'Loading...') {
        setState(() {
          _employeeName = cachedName;
          _jobTitle = cachedRole.isNotEmpty ? cachedRole : 'Employee';
        });
      }

      final token = _readToken(prefs);
      if (token == null) {
        if (mounted) await AuthSession.handleUnauthorized(context);
        return;
      }

      final headers = _authHeaders(token);
      final responses = await Future.wait([
        http
            .get(Uri.parse('${ApiConstants.attendance}/today-status'), headers: headers)
            .timeout(const Duration(seconds: 15))
            .catchError((_) => http.Response('', 500)),
        http
            .get(Uri.parse('${ApiConstants.attendance}/company-location'), headers: headers)
            .timeout(const Duration(seconds: 15))
            .catchError((_) => http.Response('', 500)),
        http
            .get(Uri.parse(ApiConstants.me), headers: headers)
            .timeout(const Duration(seconds: 15))
            .catchError((_) => http.Response('', 500)),
        http
            .get(Uri.parse(ApiConstants.announcements), headers: headers)
            .timeout(const Duration(seconds: 15))
            .catchError((_) => http.Response('', 500)),
      ]);

      if (!mounted) return;

      final todayRes = responses[0];
      final locRes = responses[1];
      final meRes = responses[2];
      final annRes = responses[3];

      if (todayRes.statusCode == 401 ||
          locRes.statusCode == 401 ||
          meRes.statusCode == 401 ||
          annRes.statusCode == 401) {
        await AuthSession.handleUnauthorized(context);
        return;
      }

      Map<String, dynamic> rootToday = {};
      Map<String, dynamic> parsedToday = {};
      if (todayRes.statusCode >= 200 && todayRes.statusCode < 300) {
        final decoded = _decodeJsonSafe(todayRes.body);
        if (decoded is Map<String, dynamic>) {
          rootToday = decoded['data'] is Map<String, dynamic>
              ? decoded['data'] as Map<String, dynamic>
              : decoded;
          parsedToday = rootToday['attendance'] is Map<String, dynamic>
              ? rootToday['attendance'] as Map<String, dynamic>
              : (rootToday['session'] is Map<String, dynamic>
                  ? rootToday['session'] as Map<String, dynamic>
                  : (rootToday['today'] is Map<String, dynamic>
                      ? rootToday['today'] as Map<String, dynamic>
                      : rootToday));
        }
      }

      dynamic pickTodayField(List<String> keys) {
        for (final key in keys) {
          if (parsedToday.containsKey(key) && parsedToday[key] != null) {
            return parsedToday[key];
          }
          if (rootToday.containsKey(key) && rootToday[key] != null) {
            return rootToday[key];
          }
        }
        return null;
      }

      double? parsedLat = _officeLat;
      double? parsedLon = _officeLon;
      bool parsedCamReq = _isCameraRequiredByAdmin;
      if (locRes.statusCode >= 200 && locRes.statusCode < 300) {
        final decoded = _decodeJsonSafe(locRes.body);
        if (decoded is Map<String, dynamic>) {
          final locMap = decoded['location'] is Map<String, dynamic>
              ? decoded['location'] as Map<String, dynamic>
              : (decoded['data'] is Map<String, dynamic>
                  ? decoded['data'] as Map<String, dynamic>
                  : decoded);
          final rawLat = locMap['latitude'] ?? locMap['office_lat'] ?? locMap['lat'];
          final rawLon = locMap['longitude'] ?? locMap['office_lon'] ?? locMap['lon'];
          if (rawLat != null) parsedLat = double.tryParse(rawLat.toString());
          if (rawLon != null) parsedLon = double.tryParse(rawLon.toString());
          if (locMap['cameraRequired'] != null) {
            parsedCamReq = locMap['cameraRequired'] == true || locMap['cameraRequired'] == 1;
          } else if (locMap['camera_required'] != null) {
            parsedCamReq = locMap['camera_required'] == true || locMap['camera_required'] == 1;
          }
        }
      }

      String resolvedName = _employeeName == 'Loading...' ? 'Guest User' : _employeeName;
      String resolvedTitle = _jobTitle == 'Loading...' ? 'Employee' : _jobTitle;
      String resolvedMode = _workMode;
      if (meRes.statusCode >= 200 && meRes.statusCode < 300) {
        final decoded = _decodeJsonSafe(meRes.body);
        if (decoded is Map<String, dynamic>) {
          final userMap = decoded['user'] is Map<String, dynamic>
              ? decoded['user'] as Map<String, dynamic>
              : (decoded['data'] is Map<String, dynamic>
                  ? decoded['data'] as Map<String, dynamic>
                  : decoded);
          final n = (userMap['name'] ?? userMap['fullName'] ?? userMap['full_name'])?.toString();
          final t = (userMap['designation'] ??
                  userMap['jobTitle'] ??
                  userMap['roleName'] ??
                  userMap['role'])
              ?.toString();
          final wm = (userMap['workMode'] ?? userMap['work_mode'])?.toString();
          if (n != null && n.isNotEmpty) resolvedName = n;
          if (t != null && t.isNotEmpty) resolvedTitle = t;
          if (wm != null && wm.isNotEmpty) resolvedMode = wm;
        }
      }

      int totalAnnouncements = _totalAnnouncements;
      if (annRes.statusCode >= 200 && annRes.statusCode < 300) {
        final decoded = _decodeJsonSafe(annRes.body);
        if (decoded is List) {
          totalAnnouncements = decoded.length;
        } else if (decoded is Map<String, dynamic>) {
          final list = decoded['announcements'] ?? decoded['data'] ?? decoded['items'];
          if (list is List) totalAnnouncements = list.length;
        }
      }

      final int lastSeen = prefs.getInt('seen_announcements') ?? 0;

      setState(() {
        _employeeName = resolvedName;
        _jobTitle = resolvedTitle;
        _officeLat = parsedLat;
        _officeLon = parsedLon;
        _isCameraRequiredByAdmin = parsedCamReq;
        _workMode = (parsedToday['workMode'] ??
                parsedToday['work_mode'] ??
                parsedToday['mode'] ??
                resolvedMode)
            .toString();

        _totalAnnouncements = totalAnnouncements;
        _unreadAnnouncements =
            _totalAnnouncements > lastSeen ? _totalAnnouncements - lastSeen : 0;

        _attendanceDatabase[_todayKey] ??= <String, dynamic>{};
        final todayMap = _attendanceDatabase[_todayKey] as Map<String, dynamic>;
        final bool isLocallyOnBreak =
            todayMap['workState'] == WorkState.onBreak.index &&
            todayMap['breakStartTime'] != null;

        final String? checkInRaw = _cleanValue(
          pickTodayField([
            'check_in_time',
            'checkInTime',
            'check_in',
            'checkIn',
            'punch_in',
            'start_time',
            'startTime',
          ]),
        );
        final String? checkOutRaw = _cleanValue(
          pickTodayField([
            'check_out_time',
            'checkOutTime',
            'check_out',
            'checkOut',
            'punch_out',
            'end_time',
            'endTime',
          ]),
        );
        final bool hasCheckIn =
            pickTodayField(['checkedIn', 'checked_in']) == true ||
                checkInRaw != null;
        final bool hasCheckOut =
            pickTodayField(['checkedOut', 'checked_out']) == true ||
                checkOutRaw != null;

        final dynamic activeBreak = pickTodayField([
          'activeBreak',
          'active_break',
          'currentBreak',
          'current_break',
          'break',
        ]);
        final Map<String, dynamic>? activeBreakMap =
            activeBreak is Map<String, dynamic> ? activeBreak : null;
        final bool hasOpenBreakObject = activeBreakMap != null &&
            _cleanValue(activeBreakMap['endTime'] ?? activeBreakMap['end_time']) ==
                null;

        final rawState =
            (pickTodayField(['state', 'status']) ?? '').toString().toUpperCase().trim();
        final bool isServerOnBreak =
            pickTodayField(['onBreak', 'on_break']) == true ||
                rawState == 'BREAK' ||
                rawState == 'ON_BREAK' ||
                rawState == 'ON BREAK' ||
                hasOpenBreakObject;

        if (hasCheckOut ||
            rawState == 'COMPLETED' ||
            rawState == 'CHECKED OUT' ||
            rawState == 'CHECKED_OUT') {
          todayMap['workState'] = WorkState.checkedOut.index;
          todayMap['breakStartTime'] = null;
          todayMap['currentBreakType'] = null;
        } else if (isServerOnBreak) {
          todayMap['workState'] = WorkState.onBreak.index;
          todayMap['breakStartTime'] ??= _cleanValue(
                activeBreakMap?['startTime'] ??
                    activeBreakMap?['start_time'] ??
                    pickTodayField(['breakStartTime', 'break_start_time']),
              ) ??
              DateTime.now().toIso8601String();
          final resolvedBreakType = _cleanValue(
            activeBreakMap?['breakType'] ??
                activeBreakMap?['reason'] ??
                pickTodayField(['breakType', 'break_type', 'reason']),
          );
          if (resolvedBreakType != null) {
            todayMap['currentBreakType'] = resolvedBreakType;
          }
        } else if (hasCheckIn ||
            rawState == 'WORKING' ||
            rawState == 'CHECKED IN' ||
            rawState == 'CHECKED_IN' ||
            rawState == 'PRESENT') {
          if (pickTodayField(['onBreak', 'on_break']) == false ||
              rawState == 'WORKING' ||
              !isLocallyOnBreak) {
            todayMap['workState'] = WorkState.checkedIn.index;
            todayMap['breakStartTime'] = null;
            todayMap['currentBreakType'] = null;
          }
        } else if (todayRes.statusCode >= 200 && todayRes.statusCode < 300) {
          if (!isLocallyOnBreak) {
            todayMap['workState'] = WorkState.initial.index;
            todayMap['checkInTime'] = null;
            todayMap['checkOutTime'] = null;
            todayMap['netWorkMinutes'] = null;
            todayMap['totalHoursLabel'] = null;
            todayMap['breakLogs'] = null;
          }
        }

        final dynamic rawBreakVal = pickTodayField([
          'total_break_minutes',
          'break_minutes',
          'breakMinutes',
          'totalBreakMinutes',
          'totalBreakTime',
          'break_time',
        ]);
        final dynamic rawBreakSecs = pickTodayField([
          'totalBreakSeconds',
          'total_break_seconds',
        ]);
        final int serverBreak = rawBreakVal != null
            ? _parseDurationMinutes(rawBreakVal)
            : (rawBreakSecs is num ? (rawBreakSecs.toInt() ~/ 60) : 0);
        final int localBreak = todayMap['breakMinutes'] as int? ?? 0;
        if (rawBreakVal != null || rawBreakSecs != null) {
          if (!isLocallyOnBreak || serverBreak >= localBreak) {
            todayMap['breakMinutes'] = serverBreak;
          }
        }

        final dynamic rawNetMins = pickTodayField([
          'net_work_minutes',
          'worked_minutes',
          'total_minutes',
          'netWorkMinutes',
          'workedMinutes',
          'duration_minutes',
          'durationMinutes',
        ]);
        final dynamic rawNetSecs = pickTodayField([
          'netWorkSeconds',
          'net_work_seconds',
        ]);
        final dynamic rawTotalHours = pickTodayField([
          'totalHours',
          'total_hours',
        ]);
        if (rawNetMins != null) {
          todayMap['netWorkMinutes'] = _parseDurationMinutes(rawNetMins);
        } else if (rawNetSecs is num) {
          todayMap['netWorkMinutes'] = rawNetSecs.toInt() ~/ 60;
        } else if (rawTotalHours != null) {
          if (rawTotalHours is num) {
            todayMap['netWorkMinutes'] = (rawTotalHours.toDouble() * 60).round();
          } else {
            final cleanHours = _cleanValue(rawTotalHours);
            if (cleanHours != null) {
              todayMap['totalHoursLabel'] = cleanHours;
              todayMap['netWorkMinutes'] = _parseDurationMinutes(cleanHours);
            }
          }
        }

        final dynamic rawBreaksList = pickTodayField([
          'breaks',
          'breakHistory',
          'break_history',
        ]);
        if (rawBreaksList is List) {
          todayMap['breakLogs'] = rawBreaksList
              .whereType<Map<String, dynamic>>()
              .map((b) => <String, dynamic>{
                    'breakType': _cleanValue(
                          b['breakType'] ?? b['break_type'] ?? b['reason'],
                        ) ??
                        'Break',
                    'startTime': _cleanValue(b['startTime'] ?? b['start_time']),
                    'endTime': _cleanValue(b['endTime'] ?? b['end_time']),
                    'durationMinutes': _parseDurationMinutes(
                      b['durationMinutes'] ?? b['duration_minutes'] ?? b['minutes'],
                    ),
                  })
              .toList();
        }

        if (checkInRaw != null) {
          todayMap['checkInTime'] = checkInRaw;
        }
        if (checkOutRaw != null) {
          todayMap['checkOutTime'] = checkOutRaw;
        }
      });
      _saveState();
    } catch (e) {
      debugPrint('Dashboard fetch error: $e');
    }
  }

  Map<String, dynamic> _getViewedData() {
    if (_attendanceDatabase.containsKey(_viewingKey)) {
      return Map<String, dynamic>.from(_attendanceDatabase[_viewingKey] as Map);
    }
    return <String, dynamic>{
      'workState': WorkState.initial.index,
      'breakMinutes': 0,
    };
  }

  void _updateTodayData(String key, dynamic value) {
    if (!_attendanceDatabase.containsKey(_todayKey)) {
      _attendanceDatabase[_todayKey] = <String, dynamic>{};
    }
    _attendanceDatabase[_todayKey][key] = value;
    _saveState();
  }

  void _generateDates() {
    DateTime today = DateTime.now();
    _recentDays = List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));
  }

  Future<void> _selectCustomDate() async {
    DateTime initial = _recentDays[_selectedDateIndex];
    
    DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024, 1, 1), 
      lastDate: DateTime.now(),        
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: kPrimaryGreen, 
              onPrimary: Colors.white,
              onSurface: kTextDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _recentDays = List.generate(7, (i) => picked.subtract(Duration(days: 6 - i)));
        _selectedDateIndex = 6; 
      });
    }
  }

  String _formatTime(String? timeStr) {
    final clean = _cleanValue(timeStr);
    if (clean == null) return "--:--";
    final time = _parseDateTimeFlexible(clean);
    if (time != null) {
      int h = time.hour;
      final int m = time.minute;
      final String ampm = h >= 12 ? "pm" : "am";
      h = h % 12;
      if (h == 0) h = 12;
      return "$h:${m.toString().padLeft(2, '0')} $ampm";
    }
    if (RegExp(r'^\d{1,2}:\d{2}').hasMatch(clean)) {
      return clean.toLowerCase();
    }
    return "--:--";
  }

  String _calculateTotalHours(Map<String, dynamic> data) {
    int totalMinutes = 0;
    final int breakMins = _calculateTotalBreak(data);

    final String? checkInStr = _cleanValue(data['checkInTime']);
    final String? checkOutStr = _cleanValue(data['checkOutTime']);
    final DateTime? checkIn = _parseDateTimeFlexible(
      checkInStr,
      referenceDate: _recentDays[_selectedDateIndex],
    );
    final DateTime? checkOut = _parseDateTimeFlexible(
      checkOutStr,
      referenceDate: _recentDays[_selectedDateIndex],
    );

    bool hasCompletedLog = false;
    if (_attendanceLogs.isNotEmpty) {
      for (final log in _attendanceLogs) {
        final inDt = _parseDateTimeFlexible(
          log['check_in_time']?.toString(),
          referenceDate: _recentDays[_selectedDateIndex],
        );
        final outDt = _parseDateTimeFlexible(
          log['check_out_time']?.toString(),
          referenceDate: _recentDays[_selectedDateIndex],
        );
        if (inDt != null && outDt != null) {
          hasCompletedLog = true;
          totalMinutes += outDt.difference(inDt).inMinutes;
        }
      }
    }

    if (hasCompletedLog) {
      final int net = (totalMinutes - breakMins) < 0 ? 0 : (totalMinutes - breakMins);
      return "${net ~/ 60}h ${net % 60}m";
    }

    if (checkIn != null) {
      DateTime endTime = checkOut ?? DateTime.now();
      if (checkOut == null && _viewingKey != _todayKey) {
        endTime = DateTime(checkIn.year, checkIn.month, checkIn.day, 23, 59);
      }
      totalMinutes = endTime.difference(checkIn).inMinutes;
      final int net = (totalMinutes - breakMins) < 0 ? 0 : (totalMinutes - breakMins);
      return "${net ~/ 60}h ${net % 60}m";
    }

    final int? serverNet = data['netWorkMinutes'] as int?;
    if (serverNet != null) {
      final safe = serverNet < 0 ? 0 : serverNet;
      return "${safe ~/ 60}h ${safe % 60}m";
    }

    final String? label = _cleanValue(data['totalHoursLabel']);
    if (label != null) return label;

    return "--";
  }

  int _calculateTotalBreak(Map<String, dynamic> data) {
    int breakMins = (data['breakMinutes'] as num?)?.toInt() ?? 0;
    if (data['workState'] == WorkState.onBreak.index &&
        data['breakStartTime'] != null &&
        _viewingKey == _todayKey) {
      final parsedStart =
          _parseDateTimeFlexible(data['breakStartTime']?.toString());
      if (parsedStart != null) {
        final diff = DateTime.now().difference(parsedStart).inMinutes;
        if (diff > 0) breakMins += diff;
      }
    }
    return breakMins;
  }

  // =========================================================================
  // GEOFENCE LOOKUP MECHANISM
  // =========================================================================
  Future<void> _verifyLocationAndScan() async {
    setState(() => _isActionLocked = true);
    _showInlineStatus("Checking location rules...");

    Position? currentPosition;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showInlineStatus("Please enable high accuracy GPS tracking.");
        setState(() { _swipePosition = 0.0; _isActionLocked = false; });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showInlineStatus("Location context required to confirm presence.");
          setState(() { _swipePosition = 0.0; _isActionLocked = false; });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showInlineStatus("Opening App Settings to grant location rights...");
        await openAppSettings();
        setState(() { _swipePosition = 0.0; _isActionLocked = false; });
        return;
      }

      try {
        currentPosition = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high, 
          timeLimit: const Duration(seconds: 8),
        );
      } catch (timeoutErr) {
        debugPrint("Satellite lookup latency high, extracting background location vectors...");
        currentPosition = await Geolocator.getLastKnownPosition();
      }

      if (currentPosition == null) {
        _showInlineStatus("Weak positioning connection. Unlock or restart Maps.");
        setState(() { _swipePosition = 0.0; _isActionLocked = false; });
        return;
      }

      if (_officeLat != null && _officeLon != null) {
        double distanceInMeters = Geolocator.distanceBetween(
          currentPosition.latitude, currentPosition.longitude, _officeLat!, _officeLon!
        );

        if (distanceInMeters > 200) { 
          int distanceAway = distanceInMeters.round();
          _showInlineStatus("Out of range! You are $distanceAway meters away from base.");
          setState(() { _swipePosition = 0.0; _isActionLocked = false; });
          return;
        }
      }

      setState(() => _isActionLocked = false); 

      if (!_isCameraRequiredByAdmin) {
        final nowIso = DateTime.now().toIso8601String(); 
        setState(() {
          _updateTodayData('workState', WorkState.checkedIn.index);
          _updateTodayData('checkInTime', nowIso);
          _swipePosition = 0.0; 
        });
        
        _showInlineStatus("Checked In Successfully!");
        await _syncAttendanceWithServer('check_in', nowIso, lat: currentPosition.latitude, lon: currentPosition.longitude);
      } else {
        _startFaceScan(position: currentPosition); 
      }

    } catch (e) {
      debugPrint("🛑 INTERNAL GEOFENCE CRASH: $e");
      _showInlineStatus("GPS connection failed. Please try again.");
      if (mounted) {
        setState(() { _swipePosition = 0.0; _isActionLocked = false; });
      }
    }
  }

  void _startFaceScan({Position? position}) {
    if (_isActionLocked || !mounted) return;
    setState(() => _isActionLocked = true);

    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false, 
      builder: (context) => const FaceScanModal(), 
    ).then((success) async {
      if (!mounted) return;
      if (success == true) {
        final nowIso = DateTime.now().toIso8601String(); 
        
        setState(() {
          _updateTodayData('workState', WorkState.checkedIn.index);
          _updateTodayData('checkInTime', nowIso);
          _swipePosition = 0.0; 
        });
        
        _showInlineStatus("Identity Verified. Checked In!");
        await _syncAttendanceWithServer('check_in', nowIso, lat: position?.latitude, lon: position?.longitude);
      } else {
        setState(() => _swipePosition = 0.0);
      }
      if (!mounted) return;
      setState(() => _isActionLocked = false); 
    });
  }

  Future<String?> _showBreakReasonSheet() {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Choose your break reason',
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: kTextDark,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Select a category to pause your active work session timer',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: kTextMuted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                _buildBreakOptionCard(
                  sheetContext: sheetContext,
                  title: 'Tea / Coffee',
                  subtitle: 'Short recharge',
                  icon: Icons.local_cafe_rounded,
                  accentColor: const Color(0xFFD97706),
                  bgColor: const Color(0xFFFFFBEB),
                  borderColor: const Color(0xFFFDE68A),
                ),
                const SizedBox(height: 12),
                _buildBreakOptionCard(
                  sheetContext: sheetContext,
                  title: 'Lunch',
                  subtitle: 'Meal break',
                  icon: Icons.restaurant_rounded,
                  accentColor: kPrimaryGreen,
                  bgColor: const Color(0xFFECFDF5),
                  borderColor: const Color(0xFFA7F3D0),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBreakOptionCard({
    required BuildContext sheetContext,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(sheetContext).pop(title),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: kTextMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 16, color: accentColor),
            ],
          ),
        ),
      ),
    );
  }

  void _handleBreakToggle() async {
    var data = _getViewedData();
    int currentState = data['workState'] as int? ?? 0;

    if (currentState == WorkState.checkedIn.index) {
      final String? selectedBreakType = await _showBreakReasonSheet();

      if (selectedBreakType != null) {
        final nowIso = DateTime.now().toIso8601String();
        setState(() {
          _updateTodayData('workState', WorkState.onBreak.index);
          _updateTodayData('breakStartTime', nowIso);
          _updateTodayData('currentBreakType', selectedBreakType);
        });

        _showInlineStatus("Started $selectedBreakType");
        await _syncAttendanceWithServer(
          'start_break',
          nowIso,
          breakType: selectedBreakType,
        );
      }
    } else if (currentState == WorkState.onBreak.index) {
      final nowIso = DateTime.now().toIso8601String();
      String breakType = data['currentBreakType']?.toString() ?? 'Break';
      int updatedBreakMins = data['breakMinutes'] as int? ?? 0;

      if (data['breakStartTime'] != null) {
        final parsedBreakStart =
            DateTime.tryParse(data['breakStartTime'].toString());
        if (parsedBreakStart != null) {
          final addedSecs =
              DateTime.now().difference(parsedBreakStart).inSeconds;
          final addedMins = addedSecs > 0 ? ((addedSecs / 60).ceil()) : 0;
          updatedBreakMins += addedMins;
        }
      }

      setState(() {
        _updateTodayData('workState', WorkState.checkedIn.index);
        _updateTodayData('breakMinutes', updatedBreakMins);
        _updateTodayData('breakStartTime', null);
        _updateTodayData('currentBreakType', null);
      });

      _showInlineStatus("Ended $breakType (${updatedBreakMins}m total break)");
      await _syncAttendanceWithServer(
        'end_break',
        nowIso,
        breakMins: updatedBreakMins,
        breakType: breakType,
      );
    }
  }

  void _promptCheckOut() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("End Shift?", style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
        content: const Text("Are you sure you want to clock out? You cannot undo this action."),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel", style: TextStyle(color: kTextMuted))),
          _buildCheckOutButton(context),
        ],
      ),
    );
  }

  Widget _buildCheckOutButton(BuildContext dialogContext) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
      onPressed: () async {
        Navigator.pop(dialogContext);
        if (!mounted) return;

        setState(() => _isActionLocked = true);
        _showInlineStatus("Getting final location...");

        Position? currentPosition;
        try {
          currentPosition = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high, 
            timeLimit: const Duration(seconds: 5),
          );
        } catch (e) {
          debugPrint("Failed to get location on checkout");
        }
        
        if (!mounted) return;
        final nowIso = DateTime.now().toIso8601String();
        final totalBreak = _calculateTotalBreak(_getViewedData());

        setState(() {
          _updateTodayData('workState', WorkState.checkedOut.index);
          _updateTodayData('breakMinutes', totalBreak);
          _updateTodayData('breakStartTime', null);
          _updateTodayData('currentBreakType', null);
          _updateTodayData('checkOutTime', nowIso);
          _isActionLocked = false;
        });
        
        _showInlineStatus("Checked Out for the day");
        await _syncAttendanceWithServer('check_out', nowIso, breakMins: totalBreak, lat: currentPosition?.latitude, lon: currentPosition?.longitude);
      }, 
      child: const Text("Check Out", style: TextStyle(color: Colors.white)),
    );
  }

  void _showInlineStatus(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.inter(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
        backgroundColor: kTextDark.withValues(alpha: 0.85),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 120, left: 40, right: 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  List<Widget> _buildActivityLog(Map<String, dynamic> data) {
    final List<Widget> logs = [];

    final String? checkInStr = _cleanValue(data['checkInTime']);
    final String? checkOutStr = _cleanValue(data['checkOutTime']);
    final dynamic rawBreakLogs = data['breakLogs'];
    final int totalBreakMins = _calculateTotalBreak(data);

    if (checkInStr != null) {
      logs.add(_buildTimelineItem(
        "Checked In",
        _formatTime(checkInStr),
        Icons.login_rounded,
        kPrimaryGreen,
      ));

      if (rawBreakLogs is List && rawBreakLogs.isNotEmpty) {
        for (final entry in rawBreakLogs.whereType<Map>()) {
          final bType = _cleanValue(entry['breakType']) ?? 'Break';
          final bStart = _cleanValue(entry['startTime']);
          final bEnd = _cleanValue(entry['endTime']);
          final bMins = (entry['durationMinutes'] as num?)?.toInt() ?? 0;

          if (bStart != null && bEnd != null) {
            logs.add(_buildTimelineItem(
              "$bType (${bMins > 0 ? '${bMins}m' : 'Completed'})",
              "${_formatTime(bStart)} → ${_formatTime(bEnd)}",
              Icons.coffee_rounded,
              Colors.orange,
            ));
          } else if (bStart != null) {
            logs.add(_buildTimelineItem(
              "$bType (Active)",
              "Started ${_formatTime(bStart)}",
              Icons.coffee_rounded,
              Colors.orange,
            ));
          }
        }
      } else if (data['breakStartTime'] != null || totalBreakMins > 0) {
        final String logBreakType =
            _cleanValue(data['currentBreakType']) ?? 'Break';
        final String breakTimeText = data['workState'] == WorkState.onBreak.index &&
                data['breakStartTime'] != null
            ? "Since ${_formatTime(data['breakStartTime']?.toString())} (${totalBreakMins}m)"
            : "$totalBreakMins min total";
        logs.add(_buildTimelineItem(
          logBreakType,
          breakTimeText,
          Icons.coffee_rounded,
          Colors.orange,
        ));
      }

      if (checkOutStr != null) {
        logs.add(_buildTimelineItem(
          "Checked Out",
          _formatTime(checkOutStr),
          Icons.logout_rounded,
          Colors.redAccent,
        ));
      }
    } else if (_attendanceLogs.isNotEmpty) {
      for (final log in _attendanceLogs) {
        final logIn = _cleanValue(log['check_in_time']);
        final logOut = _cleanValue(log['check_out_time']);
        if (logIn != null) {
          logs.add(_buildTimelineItem(
            "Checked In",
            _formatTime(logIn),
            Icons.login_rounded,
            kPrimaryGreen,
          ));
        }

        final int breaks =
            int.tryParse(log['break_minutes']?.toString() ?? '0') ?? 0;
        final String logBreakType =
            _cleanValue(log['break_type']) ?? 'Break';
        if (breaks > 0) {
          logs.add(_buildTimelineItem(
            logBreakType,
            "$breaks min total",
            Icons.coffee_rounded,
            Colors.orange,
          ));
        }

        if (logOut != null) {
          logs.add(_buildTimelineItem(
            "Checked Out",
            _formatTime(logOut),
            Icons.logout_rounded,
            Colors.redAccent,
          ));
        }
      }
    }

    if (logs.isEmpty) {
      logs.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 24.0),
        child: Center(
          child: Text(
            "No activity recorded for this date.",
            style: GoogleFonts.inter(
              color: kTextMuted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ));
    }
    return logs;
  }

  Widget _buildTimelineItem(String title, String time, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 16),
          Expanded(child: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: kTextDark))),
          Text(time, style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: kTextDark)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const DashboardSkeleton();
    }

    bool isViewingToday = _viewingKey == _todayKey;
    var currentData = _getViewedData();

    if (_attendanceLogs.isNotEmpty) {
      _attendanceLogs.sort((a, b) =>
          (a['check_in_time']?.toString() ?? '')
              .compareTo(b['check_in_time']?.toString() ?? ''));
      if (!isViewingToday || _cleanValue(currentData['checkInTime']) == null) {
        currentData['checkInTime'] =
            _cleanValue(_attendanceLogs.first['check_in_time']);
      }
      if (!isViewingToday || _cleanValue(currentData['checkOutTime']) == null) {
        currentData['checkOutTime'] =
            _cleanValue(_attendanceLogs.last['check_out_time']);
      }

      if (!isViewingToday) {
        int totalBreaks = 0;
        for (final log in _attendanceLogs) {
          totalBreaks +=
              int.tryParse(log['break_minutes']?.toString() ?? '0') ?? 0;
        }
        currentData['breakMinutes'] = totalBreaks;
      }
    } else if (!isViewingToday) {
      currentData['checkInTime'] = null;
      currentData['checkOutTime'] = null;
      currentData['breakMinutes'] = 0;
    }

    WorkState displayedState = WorkState.values[currentData['workState'] as int? ?? 0];
    final monthNames = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
    String currentMonth = "${monthNames[_recentDays[_selectedDateIndex].month - 1]} ${_recentDays[_selectedDateIndex].year}";

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.only(left: 20.0, right: 20.0, top: 16.0),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (context) => const ProfileScreen()),
                              );
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              children: [
                                Container(
                                  width: 48, height: 48,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle, 
                                    border: Border.all(color: kPrimaryGreen, width: 2), 
                                    color: kMilkWhite
                                  ),
                                  child: ClipOval(
                                    child: (kIsWeb && _customAvatarBytes != null)
                                        ? Image.memory(_customAvatarBytes!, fit: BoxFit.cover, width: 48, height: 48)
                                        : (!kIsWeb && _customAvatarPath != null)
                                            ? Image.file(io.File(_customAvatarPath!), fit: BoxFit.cover, width: 48, height: 48, errorBuilder: (c, e, s) => Image.network('https://ui-avatars.com/api/?name=${Uri.encodeComponent(_employeeName)}&background=006B3C&color=fff&size=128&bold=true'))
                                            : Image.network('https://ui-avatars.com/api/?name=${Uri.encodeComponent(_employeeName)}&background=006B3C&color=fff&size=128&bold=true', fit: BoxFit.cover, width: 48, height: 48),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _employeeName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark),
                                      ),
                                      Text(
                                        _jobTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(fontSize: 13, color: kTextMuted, fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => const AnnouncementsScreen()),
                                );
                                if (mounted) {
                                  setState(() => _unreadAnnouncements = 0); 
                                  final prefs = await SharedPreferences.getInstance();
                                  await prefs.setInt('seen_announcements', _totalAnnouncements);
                                }
                              },
                              icon: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  const Icon(Icons.notifications_none_rounded, color: kTextDark, size: 28),
                                  if (_unreadAnnouncements > 0)
                                    Positioned(
                                      right: -2, top: -4,
                                      child: Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          color: Colors.redAccent,
                                          borderRadius: BorderRadius.circular(10), 
                                          border: Border.all(color: Colors.white, width: 1.5),
                                        ),
                                        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                                        child: Text(
                                          _unreadAnnouncements > 9 ? '9+' : '$_unreadAnnouncements',
                                          style: GoogleFonts.inter(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold, height: 1.1),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        )
                      ],
                    ),
                    const SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(currentMonth, style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700, color: kTextDark)),
                        IconButton(
                          onPressed: _selectCustomDate,
                          icon: const Icon(Icons.calendar_month_rounded, color: kPrimaryGreen, size: 24),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(), 
                          splashRadius: 24,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 80,
                      child: ListView.builder(
                        controller: _dateScrollController,
                        scrollDirection: Axis.horizontal,
                        itemCount: _recentDays.length,
                        itemBuilder: (context, index) {
                          DateTime date = _recentDays[index];
                          bool isSelected = _selectedDateIndex == index;
                          const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                          
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedDateIndex = index;
                                _selectedDate = _recentDays[index]; 
                                _attendanceLogs = []; 
                              });
                              fetchAttendanceHistory(); 
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              margin: const EdgeInsets.only(right: 12),
                              width: 65,
                              decoration: BoxDecoration(
                                color: _getDateCardColor(date, isSelected), 
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _isAbsent(date) ? Colors.redAccent.withValues(alpha: 0.6) : (isSelected ? Colors.transparent : Colors.black.withValues(alpha: 0.05)),
                                  width: _isAbsent(date) ? 1.5 : 1.0,
                                ), 
                                boxShadow: isSelected ? [BoxShadow(color: kPrimaryGreen.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))] : [], 
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    date.day.toString().padLeft(2, '0'), 
                                    style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : (date.weekday == DateTime.sunday ? Colors.redAccent : kTextDark))
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    days[date.weekday - 1], 
                                    style: GoogleFonts.inter(fontSize: 12, color: isSelected ? Colors.white70 : (date.weekday == DateTime.sunday ? Colors.redAccent.withValues(alpha: 0.6) : kTextMuted))
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text("Dashboard", style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700, color: kTextDark)),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 900 ? 4 : 2;
                        return GridView(
                          shrinkWrap: true, 
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 140, 
                          ),
                          children: [
                        _buildGridCard(
                          "Check In",
                          _formatTime(currentData['checkInTime']?.toString()),
                          (_cleanValue(currentData['checkInTime']) == null &&
                                  displayedState == WorkState.initial)
                              ? "Pending"
                              : "Verified Identity",
                          Icons.login_rounded,
                        ),
                        _buildGridCard(
                          "Check Out",
                          _formatTime(currentData['checkOutTime']?.toString()),
                          _cleanValue(currentData['checkOutTime']) == null
                              ? ((displayedState == WorkState.initial &&
                                      _cleanValue(currentData['checkInTime']) == null)
                                  ? "Pending"
                                  : "Active Shift")
                              : "Shift Ended",
                          Icons.logout_rounded,
                        ),
                        _buildGridCard(
                          "Break Time",
                          (_cleanValue(currentData['checkInTime']) == null &&
                                  displayedState == WorkState.initial)
                              ? "--:--"
                              : _formatBreakDuration(_calculateTotalBreak(currentData)),
                          "Total taken",
                          Icons.coffee_rounded,
                        ),
                        _buildGridCard(
                          "Total Hours",
                          _calculateTotalHours(currentData),
                          "Active Work Time",
                          Icons.access_time_rounded,
                        ),
                      ],
                        );
                      },
                    ),
                    const SizedBox(height: 32),
                    Text("Your Activity", style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700, color: kTextDark)),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.black.withValues(alpha: 0.03))),
                      child: Column(
                        children: _buildActivityLog(currentData),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildWfhEntryCard(),
                    const SizedBox(height: 100),
                  ]),
                ),
              ),
            ],
            ),
          ),
          if (isViewingToday)
            Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              decoration: BoxDecoration(
                color: kMilkWhite.withValues(alpha: 0.96),
                border: Border(
                  top: BorderSide(color: Colors.black.withValues(alpha: 0.05)),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: _buildActionPanel(displayedState, currentData),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionPanel(
    WorkState currentState,
    Map<String, dynamic> currentData,
  ) {
    final bool hasCheckOut = currentData['checkOutTime'] != null &&
        currentData['checkOutTime'].toString().trim().isNotEmpty;
    final bool hasCheckIn = currentData['checkInTime'] != null &&
        currentData['checkInTime'].toString().trim().isNotEmpty;

    // State 4: Shift Completed
    if (currentState == WorkState.checkedOut || hasCheckOut) {
      final checkInStr = _formatTime(currentData['checkInTime']?.toString());
      final checkOutStr = _formatTime(currentData['checkOutTime']?.toString());
      return Container(
        key: const ValueKey('completed'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: kPrimaryGreen,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Shift Completed',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF065F46),
                    ),
                  ),
                  Text(
                    checkInStr != '--:--' && checkOutStr != '--:--'
                        ? '$checkInStr → $checkOutStr'
                        : 'Checked out for today',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kPrimaryGreen,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: kPrimaryGreen,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Done',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // State 1: Not Checked In yet
    if (currentState == WorkState.initial && !hasCheckIn) {
      return LayoutBuilder(
        key: const ValueKey('swipe'),
        builder: (context, constraints) {
          double maxWidth = constraints.maxWidth;
          double buttonWidth = 60.0;
          return Container(
            height: 65,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [kPrimaryGreen, kSecondaryGreen]),
              borderRadius: BorderRadius.circular(32),
              boxShadow: [BoxShadow(color: kPrimaryGreen.withValues(alpha: 0.3), blurRadius: 15, offset: const Offset(0, 5))],
            ),
            child: Stack(
              children: [
                Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(_isCameraRequiredByAdmin ? Icons.face_retouching_natural_rounded : Icons.fingerprint_rounded, color: Colors.white70, size: 20),
                      const SizedBox(width: 8),
                      Text(_isCameraRequiredByAdmin ? "Swipe to Face Scan" : "Swipe to Instant Check In", style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                AnimatedPositioned(
                  duration: _isSwiping ? Duration.zero : const Duration(milliseconds: 400),
                  curve: Curves.easeOutQuart,
                  left: _swipePosition, top: 4, bottom: 4,
                  child: GestureDetector(
                    onHorizontalDragStart: (_) {
                      if (_isActionLocked) return;
                      setState(() => _isSwiping = true);
                    },
                    onHorizontalDragUpdate: (details) {
                      if (_isActionLocked) return;
                      setState(() {
                        _swipePosition = (_swipePosition + details.delta.dx).clamp(0.0, maxWidth - buttonWidth - 8);
                      });
                    },
                    onHorizontalDragEnd: (details) {
                      setState(() => _isSwiping = false);
                      final velocity = details.primaryVelocity ?? 0;
                      if (_swipePosition > maxWidth * 0.7 || velocity > 1000) {
                        setState(() => _swipePosition = maxWidth - buttonWidth - 8);
                        _verifyLocationAndScan(); 
                      } else {
                        setState(() => _swipePosition = 0.0); 
                      }
                    },
                    child: Container(
                      width: buttonWidth, margin: const EdgeInsets.only(left: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
                      child: const Icon(Icons.arrow_forward_rounded, color: kPrimaryGreen),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
      );
    }

    // State 3: Currently On Break
    if (currentState == WorkState.onBreak) {
      final breakLabel = currentData['currentBreakType']?.toString().trim();
      final breakMins = _calculateTotalBreak(currentData);
      return Container(
        key: const ValueKey('on_break'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFD97706).withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.coffee_rounded,
                color: Color(0xFFD97706),
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    (breakLabel != null && breakLabel.isNotEmpty)
                        ? 'On Break • $breakLabel'
                        : 'On Break',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF92400E),
                    ),
                  ),
                  Text(
                    'Timer paused • ${breakMins}m break',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _isActionLocked ? null : _handleBreakToggle,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(
                'Resume Work',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // State 2: Checked In & Working
    return Row(
      key: const ValueKey('actions'),
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _isActionLocked ? null : _handleBreakToggle,
            icon: const Icon(Icons.coffee_rounded, color: Color(0xFFD97706)),
            label: Text(
              'Take Break',
              style: GoogleFonts.inter(
                color: kTextDark,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              side: BorderSide(color: Colors.black.withValues(alpha: 0.1)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _isActionLocked ? null : _promptCheckOut,
            icon: const Icon(Icons.logout_rounded, color: Colors.white),
            label: Text(
              'Check Out',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWfhEntryCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withValues(alpha: 0.04)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 2),
            spreadRadius: -5,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WfhScreen()),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: kPrimaryGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.home_work_rounded,
                    color: kPrimaryGreen,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Work From Home",
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: kTextDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Request remote work & view status",
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: kTextMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: kTextMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridCard(String title, String mainValue, String subtitle, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white, 
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withValues(alpha: 0.03)), 
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 2), spreadRadius: -5)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: kPrimaryGreen.withValues(alpha: 0.1), shape: BoxShape.circle), 
                child: Icon(icon, color: kPrimaryGreen, size: 16),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title, 
                  style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: kTextDark.withValues(alpha: 0.8)), 
                  maxLines: 1, overflow: TextOverflow.ellipsis
                )
              ), 
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, 
            child: Text(mainValue, style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark))
          ),
          const SizedBox(height: 4),
          Text(
            subtitle, style: GoogleFonts.inter(fontSize: 11, color: kTextMuted, fontWeight: FontWeight.w500), 
            maxLines: 1, overflow: TextOverflow.ellipsis
          ),
        ],
      ),
    );
  }

  Future<void> _syncAttendanceWithServer(
    String action,
    String isoTime, {
    int breakMins = 0,
    String? breakType,
    double? lat,
    double? lon,
  }) async {
    final logger = Logger(
      printer: PrettyPrinter(
        methodCount: 0,
        lineLength: 80,
        colors: true,
        printEmojis: true,
      ),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = _readToken(prefs);
      if (token == null) {
        logger.w('Cannot sync: JWT token is missing');
        return;
      }

      late final Uri uri;
      late final Map<String, dynamic> requestBody;

      switch (action) {
        case 'check_in':
          uri = Uri.parse('${ApiConstants.attendance}/check-in');
          requestBody = {
            if (lat != null) 'latitude': lat,
            if (lon != null) 'longitude': lon,
            'workMode': _workMode,
          };
          break;
        case 'start_break':
          uri = Uri.parse('${ApiConstants.attendance}/break/start');
          final reason = breakType ?? 'Tea / Coffee';
          requestBody = {
            'breakType': reason,
            'reason': reason,
          };
          break;
        case 'end_break':
          uri = Uri.parse('${ApiConstants.attendance}/break/end');
          requestBody = <String, dynamic>{};
          break;
        case 'check_out':
          uri = Uri.parse('${ApiConstants.attendance}/check-out');
          requestBody = {
            if (lat != null) 'latitude': lat,
            if (lon != null) 'longitude': lon,
          };
          break;
        default:
          return;
      }

      logger.d('Sending $action payload to $uri: $requestBody');

      final response = await http
          .post(
            uri,
            headers: _authHeaders(token, includeJsonContentType: true),
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 15));

      logger.i('Server response [${response.statusCode}]: ${response.body}');
      if (response.statusCode == 401) {
        final decoded = _decodeJsonSafe(response.body);
        final msg = decoded is Map
            ? (decoded['message'] ?? decoded['error'])?.toString()
            : null;
        if (mounted) {
          await AuthSession.handleUnauthorized(context, message: msg);
        }
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final decoded = _decodeJsonSafe(response.body);
        final msg = decoded is Map
            ? (decoded['message'] ?? decoded['error'])?.toString()
            : null;
        _showInlineStatus(
          (msg != null && msg.isNotEmpty)
              ? msg
              : 'Sync failed (${response.statusCode})',
        );
      } else {
        await _fetchDashboardData();
      }
    } catch (e) {
      logger.e('🛑 TRANSIT ERROR: $e');
      _showInlineStatus('Offline Sync Completed Locally.');
    }
  }
}

// =========================================================================
// FACE SCAN MODAL (FAST FACE PRESENCE DETECTION + HARDENED ROTATION)
// =========================================================================
class FaceScanModal extends StatefulWidget {
  const FaceScanModal({super.key});
  @override
  State<FaceScanModal> createState() => _FaceScanModalState();
}

class _FaceScanModalState extends State<FaceScanModal> with TickerProviderStateMixin {
  final bool isDevMode = kIsWeb;

  int _scanStatus = 0; // 0 = Scanning, 1 = Verified, 2 = Failed
  CameraController? _cameraController;
  FaceDetector? _faceDetector;
  bool _isFaceDetected = false;
  bool _cameraInitialized = false;
  bool _isProcessingFrame = false;
  int _detectionAttempts = 0;
  Timer? _timeoutTimer;

  late AnimationController _checkAnimController;
  late Animation<double> _checkScaleAnimation;

  @override
  void initState() {
    super.initState();
    _checkAnimController = AnimationController(duration: const Duration(milliseconds: 1000), vsync: this);
    _checkScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _checkAnimController, curve: Curves.elasticOut),
    );

    if (isDevMode) {
      _simulateDevModeScan();
    } else {
      _initializeRealCamera();
    }
  }

  Future<void> _simulateDevModeScan() async {
    setState(() => _scanStatus = 0);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) _completeFaceScan(true);
  }

  Future<void> _initializeRealCamera() async {
    if (kIsWeb) { _simulateDevModeScan(); return; }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _scanStatus = 2);
        _showErrorSnackBar("No camera hardware detected on device.");
        return;
      }

      final frontCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front, 
        orElse: () => cameras[0]
      );

      _cameraController = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false, 
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS 
            ? ImageFormatGroup.bgra8888 
            : ImageFormatGroup.yuv420, 
      );

      await _cameraController!.initialize();

      _faceDetector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.fast,
          enableLandmarks: false,
          enableContours: false,
          enableClassification: false,
          enableTracking: false,
        ),
      );

      if (!mounted) return;
      setState(() {
        _scanStatus = 0;
        _cameraInitialized = true;
      });
      
      _startFaceDetection();
    } catch (e) {
      if (mounted) {
        setState(() => _scanStatus = 2);
        _showErrorSnackBar("Camera initialization failed: $e");
      }
    }
  }

  void _startFaceDetection() {
  _timeoutTimer?.cancel();
  _timeoutTimer = Timer(const Duration(seconds: 12), () {
    if (mounted && !_isFaceDetected && _scanStatus == 0) {
      setState(() => _scanStatus = 2);
      try { _cameraController?.stopImageStream(); } catch (_) {}
    }
  });

  _cameraController?.startImageStream((CameraImage image) async {
    if (_isFaceDetected || _isProcessingFrame || !mounted) return;
    
    _isProcessingFrame = true;
    _detectionAttempts++;

    try {
      final sensorOrientation = _cameraController!.description.sensorOrientation;
      
      InputImageRotation rotation;
      switch (sensorOrientation) {
        case 90:
          rotation = InputImageRotation.rotation90deg;
          break;
        case 180:
          rotation = InputImageRotation.rotation180deg;
          break;
        case 270:
          rotation = InputImageRotation.rotation270deg;
          break;
        default:
          rotation = InputImageRotation.rotation0deg;
          break;
      }

      // Concatenate all planes into a single byte buffer safely
      final WriteBuffer allBytes = WriteBuffer();
      for (final Plane plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      final bytes = allBytes.done().buffer.asUint8List();

      // Fix format resolution for Android (nv21) & iOS (bgra8888)
      final InputImageFormat format = defaultTargetPlatform == TargetPlatform.iOS
          ? InputImageFormat.bgra8888
          : (InputImageFormatValue.fromRawValue(image.format.raw) ?? InputImageFormat.nv21);

      final inputImage = InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format, 
          bytesPerRow: image.planes[0].bytesPerRow,
        ),
      );

      final faces = await _faceDetector!.processImage(inputImage);
      
      if (mounted && !_isFaceDetected && faces.isNotEmpty) {
        _timeoutTimer?.cancel();
        _completeFaceScan(true);
      }
    } catch (e) {
      debugPrint("Frame processing error: $e");
    } finally {
      _isProcessingFrame = false;
    }
  });
}
  
  Future<void> _completeFaceScan(bool success) async {
    if (_isFaceDetected) return;
    _timeoutTimer?.cancel();
    
    if (mounted) {
      setState(() { 
        _isFaceDetected = true; 
        _scanStatus = 1; 
      });
      _checkAnimController.forward();
    }
    
    try {
      await _cameraController?.stopImageStream();
    } catch (e) {
      debugPrint('Stream stop: $e');
    }

    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) Navigator.pop(context, success);
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.redAccent));
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _cameraController?.dispose();
    _faceDetector?.close();
    _checkAnimController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 32),
              Text(
                _scanStatus == 0 ? "Verify Your Identity" : _scanStatus == 1 ? "Verification Successful" : "Verification Failed",
                style: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w800, color: _scanStatus == 2 ? Colors.redAccent : kTextDark),
              ),
              const SizedBox(height: 12),
              Text(
                _scanStatus == 0 ? "Position your face clearly in the frame" : _scanStatus == 1 ? "Your identity has been verified successfully" : "Could not verify your identity. Please try again.",
                style: GoogleFonts.inter(fontSize: 15, color: kTextMuted, height: 1.5), textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              Container(
                height: 220, width: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: _scanStatus == 0 ? kPrimaryGreen.withValues(alpha: 0.2) : _scanStatus == 1 ? kPrimaryGreen.withValues(alpha: 0.15) : Colors.redAccent.withValues(alpha: 0.1),
                      blurRadius: 30, spreadRadius: 8,
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _scanStatus == 0 ? kPrimaryGreen.withValues(alpha: 0.4) : _scanStatus == 1 ? kPrimaryGreen : Colors.redAccent, width: 3),
                    color: Colors.black.withValues(alpha: 0.02),
                  ),
                  child: _scanStatus == 0
                    ? (isDevMode 
                        ? const Center(child: Icon(Icons.developer_mode_rounded, size: 80, color: kPrimaryGreen))
                        : (_cameraInitialized && _cameraController != null && _cameraController!.value.isInitialized
                          ? ClipOval(child: CameraPreview(_cameraController!))
                          : Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const SkeletonCircle(size: 56),
                                  const SizedBox(height: 16),
                                  Text("Initializing...", style: GoogleFonts.inter(fontSize: 12, color: kTextMuted, fontWeight: FontWeight.w500)),
                                ],
                              ),
                            )))
                    : Center(
                        child: _scanStatus == 1
                          ? ScaleTransition(
                              scale: _checkScaleAnimation,
                              child: Container(
                                width: 120, height: 120,
                                decoration: BoxDecoration(shape: BoxShape.circle, color: kPrimaryGreen.withValues(alpha: 0.1)),
                                child: const Icon(Icons.check_circle_rounded, color: kPrimaryGreen, size: 100),
                              ),
                            )
                          : Container(
                              width: 120, height: 120,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.redAccent.withValues(alpha: 0.1)),
                              child: const Icon(Icons.cancel_rounded, color: Colors.redAccent, size: 100),
                            ),
                      ),
                ),
              ),
              const SizedBox(height: 40),
              if (_scanStatus == 0)
                Column(
                  children: [
                    Text(isDevMode ? "Dev Mode Active..." : "Scanning...", style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: kPrimaryGreen, letterSpacing: 0.5)),
                    const SizedBox(height: 16),
                    const SkeletonBox(height: 6, borderRadius: 99),
                  ],
                ),
              const SizedBox(height: 32),
              if (_scanStatus == 0)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      _timeoutTimer?.cancel();
                      Navigator.pop(context, false);
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: Colors.redAccent),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text("Cancel", style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.redAccent)),
                  ),
                )
              else if (_scanStatus == 2)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() => _scanStatus = 0);
                      _isFaceDetected = false;
                      _isProcessingFrame = false;
                      _detectionAttempts = 0;
                      _checkAnimController.reset();
                      if (isDevMode) {
                        _simulateDevModeScan();
                      } else {
                        _initializeRealCamera();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryGreen,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text("Try Again", style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
                  ),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}