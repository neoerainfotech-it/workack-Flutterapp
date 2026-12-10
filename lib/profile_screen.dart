import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';
import 'auth_session.dart';
import 'login_screen.dart';
import 'skeleton_loader.dart';

// =============================================================================
// WORKACK DESIGN TOKENS
// =============================================================================

class _ProfileColors {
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

  static const Color tealBg = Color(0xFFF0FDFA);
  static const Color tealText = Color(0xFF0F766E);
  static const Color tealBorder = Color(0xFF99F6E4);

  static const Color roseBg = Color(0xFFFFF1F2);
  static const Color roseText = Color(0xFFBE123C);
  static const Color roseBorder = Color(0xFFFECDD3);
}

// =============================================================================
// TYPED PROFILE MODEL
// =============================================================================

class EmployeeProfileData {
  final String empId;
  final String name;
  final String email;
  final String personalEmail;
  final String phone;
  final String emergencyContact;
  final String location;
  final String department;
  final String designation;
  final String roleName;
  final String joiningDate;
  final String managerName;
  final String workMode;
  final List<String> skills;
  final List<String> availableLocations;

  const EmployeeProfileData({
    this.empId = '',
    this.name = '',
    this.email = '',
    this.personalEmail = '',
    this.phone = '',
    this.emergencyContact = '',
    this.location = '',
    this.department = '',
    this.designation = '',
    this.roleName = '',
    this.joiningDate = '',
    this.managerName = '',
    this.workMode = '',
    this.skills = const [],
    this.availableLocations = const [],
  });

  bool get isCfo =>
      roleName.toUpperCase() == 'CFO' || name.toLowerCase() == 'deepak';

  static String _normalizeManagerValue(dynamic raw) {
    if (raw == null) return '';
    String resolved = '';
    if (raw is Map) {
      resolved = (raw['fullName'] ??
              raw['full_name'] ??
              raw['name'] ??
              raw['displayName'] ??
              raw['display_name'] ??
              '')
          .toString()
          .trim();
    } else {
      resolved = raw.toString().trim();
    }
    if (resolved.isEmpty) return '';
    final lower = resolved.toLowerCase();
    if (lower == 'null' ||
        lower == 'no manager assigned' ||
        lower == 'none' ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'unassigned' ||
        lower == '-' ||
        lower == '--') {
      return '';
    }
    return resolved;
  }

  static String _extractManagerName(Map<String, dynamic> json) {
    final sources = <Map<String, dynamic>>[
      json,
      if (json['profile'] is Map<String, dynamic>)
        json['profile'] as Map<String, dynamic>,
      if (json['employee'] is Map<String, dynamic>)
        json['employee'] as Map<String, dynamic>,
      if (json['user'] is Map<String, dynamic>)
        json['user'] as Map<String, dynamic>,
    ];
    const keys = [
      'reportingManager',
      'managerName',
      'reporting_manager_name',
      'reportingManagerName',
      'manager_name',
      'manager',
      'reporting_manager',
    ];
    for (final src in sources) {
      for (final key in keys) {
        final candidate = _normalizeManagerValue(src[key]);
        if (candidate.isNotEmpty) {
          return candidate;
        }
      }
    }
    return '';
  }

  factory EmployeeProfileData.fromJson(Map<String, dynamic> json) {
    final rawSkills = json['skills'];
    List<String> parsedSkills = [];
    if (rawSkills is List) {
      parsedSkills = rawSkills.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    } else if (rawSkills is String && rawSkills.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSkills);
        if (decoded is List) {
          parsedSkills = decoded.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
        }
      } catch (_) {
        parsedSkills = rawSkills
            .split(',')
            .map((e) => e.trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }

    final rawLocs = json['availableLocations'];
    final List<String> parsedLocs = [];
    if (rawLocs is List) {
      for (final loc in rawLocs) {
        if (loc is Map) {
          final v = (loc['displayName'] ?? loc['name'] ?? '').toString();
          if (v.isNotEmpty) parsedLocs.add(v);
        } else {
          final v = loc.toString();
          if (v.isNotEmpty) parsedLocs.add(v);
        }
      }
    }

    return EmployeeProfileData(
      empId: (json['empId'] ?? json['employeeId'] ?? json['employee_id'] ?? '').toString(),
      name: (json['fullName'] ?? json['full_name'] ?? json['name'] ?? '').toString(),
      email: (json['workEmail'] ?? json['email'] ?? '').toString(),
      personalEmail: (json['personalEmail'] ?? json['personal_email'] ?? '').toString(),
      phone: (json['phoneNumber'] ?? json['phone_number'] ?? json['phone'] ?? '').toString(),
      emergencyContact: (json['emergencyContact'] ?? json['emergency_contact'] ?? '').toString(),
      location: (json['location'] ??
              json['residentialAddress'] ??
              json['residential_address'] ??
              json['address'] ??
              '')
          .toString(),
      department: (json['department'] ?? '').toString(),
      designation: (json['jobTitle'] ?? json['designation'] ?? json['title'] ?? '').toString(),
      roleName: (json['roleName'] ?? json['role_name'] ?? json['role'] ?? json['jobTitle'] ?? '').toString(),
      joiningDate: (json['joiningDate'] ?? json['joining_date'] ?? json['date_of_joining'] ?? '').toString(),
<<<<<<< HEAD
      managerName: (() {
        final mgrMap = json['manager'] is Map<String, dynamic>
            ? json['manager'] as Map<String, dynamic>
            : (json['reportingManager'] is Map<String, dynamic>
                ? json['reportingManager'] as Map<String, dynamic>
                : null);
        return (json['managerName'] ??
                json['manager_name'] ??
                json['managerFullName'] ??
                json['reportingManagerName'] ??
                json['reporting_manager_name'] ??
                json['reportingTo'] ??
                json['reporting_to'] ??
                mgrMap?['name'] ??
                mgrMap?['fullName'] ??
                mgrMap?['full_name'] ??
                (json['manager'] is String ? json['manager'] : null) ??
                (json['reportingManager'] is String ? json['reportingManager'] : null) ??
                '')
            .toString()
            .trim();
      })(),
=======
      managerName: _extractManagerName(json),
>>>>>>> a9fd207ea44f71875083378cd298b682a7903f8a
      workMode: (json['workMode'] ?? json['work_mode'] ?? '').toString(),
      skills: parsedSkills,
      availableLocations: parsedLocs,
    );
  }
}

// =============================================================================
// PROFILE SCREEN
// =============================================================================

class ProfileScreen extends StatefulWidget {
  final bool isActiveTab;

  const ProfileScreen({super.key, this.isActiveTab = true});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  EmployeeProfileData _profile = const EmployeeProfileData();
  bool _isLoading = true;
  String? _errorMsg;
  String? _successMsg;

  @override
  void initState() {
    super.initState();
    _fetchProfileData();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActiveTab && widget.isActiveTab) {
      _fetchProfileData(silent: true);
    }
  }

  String? _readToken(SharedPreferences prefs) {
    final raw = prefs.getString(ApiConstants.tokenKey) ??
        prefs.getString('token') ??
        prefs.getString('auth_token') ??
        prefs.getString('access_token');
    return (raw != null && raw.trim().isNotEmpty) ? raw.trim() : null;
  }

  dynamic _decodeJsonSafe(String body) {
    final clean = body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    if (clean.isEmpty) return null;
    try {
      return json.decode(clean);
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _authHeaders(
    String token, {
    bool jsonBody = false,
  }) {
    return {
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

<<<<<<< HEAD
  Future<void> _fetchProfileData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMsg = null;
      });
    }
=======
  Map<String, dynamic> _unwrapProfilePayload(Map<String, dynamic> decoded) {
    final Map<String, dynamic> root = decoded['data'] is Map<String, dynamic>
        ? decoded['data'] as Map<String, dynamic>
        : decoded;
    final Map<String, dynamic> merged = <String, dynamic>{};

    void mergeFrom(dynamic candidate) {
      if (candidate is! Map<String, dynamic>) return;
      candidate.forEach((key, value) {
        if (value == null) return;
        if (value is String && value.trim().isEmpty) return;
        merged[key] = value;
      });
    }

    mergeFrom(decoded);
    mergeFrom(root);
    mergeFrom(decoded['user']);
    mergeFrom(decoded['employee']);
    mergeFrom(decoded['profile']);
    mergeFrom(root['user']);
    mergeFrom(root['employee']);
    mergeFrom(root['profile']);
    final innerUser = root['user'] ?? decoded['user'];
    if (innerUser is Map<String, dynamic>) {
      mergeFrom(innerUser['employee']);
      mergeFrom(innerUser['profile']);
    }
    return merged;
  }

  Future<void> _fetchProfileData() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });
>>>>>>> a9fd207ea44f71875083378cd298b682a7903f8a

    try {
      final prefs = await SharedPreferences.getInstance();
      final String? token = _readToken(prefs);
      final String loggedInEmpId = prefs.getString('emp_id') ?? '';

      if (token == null) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        await AuthSession.handleUnauthorized(context);
        return;
      }

      final response = await http
          .get(Uri.parse(ApiConstants.me), headers: _authHeaders(token))
          .timeout(const Duration(seconds: 20));

      if (!mounted) return;

      final dynamic decoded = _decodeJsonSafe(response.body);
      if (response.statusCode == 401) {
        setState(() => _isLoading = false);
        final msg = decoded is Map
            ? (decoded['message'] ?? decoded['error'])?.toString()
            : null;
        await AuthSession.handleUnauthorized(context, message: msg);
        return;
      }

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
<<<<<<< HEAD
        final Map<String, dynamic> mergedPayload = <String, dynamic>{
          ...decoded,
          if (decoded['data'] is Map<String, dynamic>)
            ...(decoded['data'] as Map<String, dynamic>),
          if (decoded['profile'] is Map<String, dynamic>)
            ...(decoded['profile'] as Map<String, dynamic>),
          if (decoded['user'] is Map<String, dynamic>)
            ...(decoded['user'] as Map<String, dynamic>),
          if (decoded['data'] is Map<String, dynamic> &&
              (decoded['data'] as Map<String, dynamic>)['user']
                  is Map<String, dynamic>)
            ...((decoded['data'] as Map<String, dynamic>)['user']
                as Map<String, dynamic>),
        };

        if (decoded['success'] != false &&
=======
        final userPayload = _unwrapProfilePayload(decoded);

        if (userPayload.isNotEmpty &&
            decoded['success'] != false &&
>>>>>>> a9fd207ea44f71875083378cd298b682a7903f8a
            decoded['status']?.toString().toLowerCase() != 'error') {
          var parsed = EmployeeProfileData.fromJson(mergedPayload);

          // Fallback to /employees/profile or /auth/profile if managerName is missing from /auth/me
          if (parsed.managerName.isEmpty || parsed.availableLocations.isEmpty) {
            for (final url in [
              '${ApiConstants.baseUrl}/employees/profile',
              ApiConstants.updateProfile,
            ]) {
              try {
                final extraRes = await http
                    .get(Uri.parse(url), headers: _authHeaders(token))
                    .timeout(const Duration(seconds: 8));
                if (extraRes.statusCode >= 200 && extraRes.statusCode < 300) {
                  final extraDecoded = _decodeJsonSafe(extraRes.body);
                  if (extraDecoded is Map<String, dynamic>) {
                    final extraMerged = <String, dynamic>{
                      ...extraDecoded,
                      if (extraDecoded['data'] is Map<String, dynamic>)
                        ...(extraDecoded['data'] as Map<String, dynamic>),
                      if (extraDecoded['profile'] is Map<String, dynamic>)
                        ...(extraDecoded['profile'] as Map<String, dynamic>),
                      if (extraDecoded['user'] is Map<String, dynamic>)
                        ...(extraDecoded['user'] as Map<String, dynamic>),
                    };
                    final extraParsed = EmployeeProfileData.fromJson(extraMerged);
                    parsed = EmployeeProfileData(
                      empId: parsed.empId.isNotEmpty ? parsed.empId : extraParsed.empId,
                      name: parsed.name.isNotEmpty ? parsed.name : extraParsed.name,
                      email: parsed.email.isNotEmpty ? parsed.email : extraParsed.email,
                      personalEmail: parsed.personalEmail.isNotEmpty ? parsed.personalEmail : extraParsed.personalEmail,
                      phone: parsed.phone.isNotEmpty ? parsed.phone : extraParsed.phone,
                      emergencyContact: parsed.emergencyContact.isNotEmpty ? parsed.emergencyContact : extraParsed.emergencyContact,
                      location: parsed.location.isNotEmpty ? parsed.location : extraParsed.location,
                      department: parsed.department.isNotEmpty ? parsed.department : extraParsed.department,
                      designation: parsed.designation.isNotEmpty ? parsed.designation : extraParsed.designation,
                      roleName: parsed.roleName.isNotEmpty ? parsed.roleName : extraParsed.roleName,
                      joiningDate: parsed.joiningDate.isNotEmpty ? parsed.joiningDate : extraParsed.joiningDate,
                      managerName: parsed.managerName.isNotEmpty ? parsed.managerName : extraParsed.managerName,
                      workMode: parsed.workMode.isNotEmpty ? parsed.workMode : extraParsed.workMode,
                      skills: parsed.skills.isNotEmpty ? parsed.skills : extraParsed.skills,
                      availableLocations: parsed.availableLocations.isNotEmpty ? parsed.availableLocations : extraParsed.availableLocations,
                    );
                    if (parsed.managerName.isNotEmpty) break;
                  }
                }
              } catch (_) {}
            }
          }

          if (!mounted) return;
          final resolvedEmpId =
              parsed.empId.isNotEmpty ? parsed.empId : loggedInEmpId;
          final savedSkills = resolvedEmpId.isNotEmpty
              ? prefs.getStringList('profile_skills_$resolvedEmpId')
              : null;

          setState(() {
            _profile = EmployeeProfileData(
              empId: resolvedEmpId,
              name: parsed.name.isNotEmpty
                  ? parsed.name
                  : (prefs.getString('full_name') ?? 'Employee'),
              email: parsed.email,
              personalEmail: parsed.personalEmail,
              phone: parsed.phone,
              emergencyContact: parsed.emergencyContact,
              location: parsed.location,
              department: parsed.department,
              designation: parsed.designation,
              roleName: parsed.roleName,
              joiningDate: parsed.joiningDate,
              managerName: parsed.managerName,
              workMode: parsed.workMode,
              skills: parsed.skills.isNotEmpty
                  ? parsed.skills
                  : (savedSkills ?? const []),
              availableLocations: parsed.availableLocations,
            );
            _isLoading = false;
          });
        } else {
          setState(() {
            _isLoading = false;
            _errorMsg = decoded['message']?.toString() ??
                'Failed to load profile data.';
          });
        }
      } else {
        final msg = decoded is Map
            ? (decoded['message'] ?? decoded['error'])?.toString()
            : null;
        setState(() {
          _isLoading = false;
          _errorMsg = (msg != null && msg.isNotEmpty)
              ? msg
              : 'Server error (${response.statusCode})';
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'Request timed out. Please check your connection.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'Failed to load profile data: $e';
      });
    }
  }

  Future<http.Response> _sendProfileUpdate({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse(ApiConstants.updateProfile);
    final headers = _authHeaders(token, jsonBody: true);
    final body = jsonEncode(payload);

    var response = await http
        .put(uri, headers: headers, body: body)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 404 || response.statusCode == 405) {
      response = await http
          .patch(uri, headers: headers, body: body)
          .timeout(const Duration(seconds: 15));
    }
    return response;
  }

  Future<void> _saveProfileUpdate({
    required String name,
    required String email,
    required String phone,
    required String location,
    required String emergencyContact,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final String? token = _readToken(prefs);
    if (token == null) {
      throw const UnauthorizedException();
    }

    final response = await _sendProfileUpdate(
      token: token,
      payload: {
        'name': name,
        'phone': phone,
        'location': location,
        'skills': _profile.skills,
      },
    );

    if (!mounted) return;
    final dynamic decoded = _decodeJsonSafe(response.body);
    final Map<String, dynamic> responseData =
        decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};

    if (response.statusCode == 401) {
      throw UnauthorizedException(
        responseData['message']?.toString() ??
            'Session expired. Please log in again.',
      );
    }

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        responseData['success'] != false &&
        responseData['status']?.toString().toLowerCase() != 'error') {
      await prefs.setString('full_name', name);
      setState(() {
        _successMsg = 'Profile updated successfully!';
      });
      await _fetchProfileData();
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _successMsg = null);
      });
    } else {
      throw Exception(
          responseData['message']?.toString() ?? 'Failed to update profile');
    }
  }

  Future<void> _addSkill(String skill) async {
    final trimmed = skill.trim();
    if (trimmed.isEmpty) return;

    final updated = [..._profile.skills, trimmed];
    setState(() {
      _profile = EmployeeProfileData(
        empId: _profile.empId,
        name: _profile.name,
        email: _profile.email,
        personalEmail: _profile.personalEmail,
        phone: _profile.phone,
        emergencyContact: _profile.emergencyContact,
        location: _profile.location,
        department: _profile.department,
        designation: _profile.designation,
        roleName: _profile.roleName,
        joiningDate: _profile.joiningDate,
        managerName: _profile.managerName,
        workMode: _profile.workMode,
        skills: updated,
        availableLocations: _profile.availableLocations,
      );
    });

    final prefs = await SharedPreferences.getInstance();
    final empId = _profile.empId.isNotEmpty
        ? _profile.empId
        : (prefs.getString('emp_id') ?? '');
    if (empId.isNotEmpty) {
      await prefs.setStringList('profile_skills_$empId', updated);
    }

    final token = _readToken(prefs);
    if (token == null) return;

    try {
      await _sendProfileUpdate(
        token: token,
        payload: {
          'name': _profile.name,
          'phone': _profile.phone,
          'location': _profile.location,
          'skills': updated,
        },
      );
    } catch (_) {}
  }

  Future<void> _openEditModal() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditProfileSheet(
        profile: _profile,
        onSave: _saveProfileUpdate,
      ),
    );
  }

  Future<void> _openAddSkillDialog() async {
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Add New Skill',
          style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Skill Name',
            hintText: 'e.g. Flutter, Python, Agile',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            style: ElevatedButton.styleFrom(
              backgroundColor: _ProfileColors.primaryTeal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (added != null && added.trim().isNotEmpty) {
      await _addSkill(added);
    }
  }

  Future<void> _openChangePasswordSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChangePasswordSheet(empId: _profile.empId),
    );
  }

  void _handleLogout() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.logout_rounded, color: _ProfileColors.roseText),
            const SizedBox(width: 8),
            Text(
              'Log Out',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w800,
                color: _ProfileColors.darkSlate,
              ),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to securely log out of your account?',
          style: GoogleFonts.inter(color: _ProfileColors.mutedSlate),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await AuthSession.clearSession(prefs);
              if (!mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _ProfileColors.roseText,
              foregroundColor: Colors.white,
            ),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }

  String _formatJoiningDate(String raw) {
    if (raw.isEmpty || raw == 'N/A' || raw.startsWith('0000-00-00')) {
      return 'Not Specified';
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return DateFormat('MMMM dd, yyyy').format(parsed);
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final profileName = _profile.name.isNotEmpty
        ? _profile.name
        : (_profile.isCfo ? 'Deepak' : 'Employee');
    final profileTitle = _profile.designation.isNotEmpty
        ? _profile.designation
        : (_profile.roleName.isNotEmpty
            ? _profile.roleName
            : (_profile.isCfo ? 'Chief Financial Officer' : 'Employee'));
    final profileDept = _profile.department.isNotEmpty
        ? _profile.department
        : (_profile.isCfo ? 'Finance & Accounts' : 'Unassigned');

    return Scaffold(
      backgroundColor: _ProfileColors.softBackground,
      body: SafeArea(
        child: RefreshIndicator(
          color: _ProfileColors.primaryTeal,
          onRefresh: _fetchProfileData,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 64),
            children: [
              _buildHeader(),
              const SizedBox(height: 16),
              if (_successMsg != null) _buildSuccessBanner(),
              if (_errorMsg != null) _buildErrorBanner(),
              if (_isLoading)
                const ProfileSkeleton()
              else ...[
                _AnimatedCard(
                  delayMs: 0,
                  child: _buildIdentityCard(profileName, profileTitle),
                ),
                const SizedBox(height: 16),
                _AnimatedCard(
                  delayMs: 70,
                  child: _buildContactCard(),
                ),
                const SizedBox(height: 16),
                _AnimatedCard(
                  delayMs: 140,
                  child: _buildEmploymentDetailsCard(profileDept),
                ),
                const SizedBox(height: 16),
                _AnimatedCard(
                  delayMs: 210,
                  child: _buildSkillsCard(),
                ),
                const SizedBox(height: 16),
                _AnimatedCard(
                  delayMs: 280,
                  child: _buildAccountActionsCard(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. HEADER
  // ===========================================================================

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ProfileColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _ProfileColors.tealBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _ProfileColors.tealBorder),
            ),
            child: Text(
              _profile.isCfo ? 'EXECUTIVE PROFILE' : 'ACCOUNT PREFERENCES',
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.9,
                color: _ProfileColors.tealText,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _profile.isCfo ? 'CFO Executive Profile' : 'My Profile',
                      style: GoogleFonts.inter(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        color: _ProfileColors.darkSlate,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'View and manage your personal information, employment details and account preferences.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _ProfileColors.mutedSlate,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _openEditModal,
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: Text(
                'Edit Profile',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _ProfileColors.primaryTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _ProfileColors.emeraldBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _ProfileColors.emeraldBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded,
              color: _ProfileColors.emerald, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _successMsg!,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _ProfileColors.emeraldText,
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
        color: _ProfileColors.roseBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _ProfileColors.roseBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: _ProfileColors.roseText, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _errorMsg!,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ProfileColors.roseText,
              ),
            ),
          ),
          TextButton(
            onPressed: _fetchProfileData,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. IDENTITY CARD
  // ===========================================================================

  Widget _buildIdentityCard(String name, String title) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ProfileColors.border),
      ),
      child: Column(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: _ProfileColors.primaryTeal,
                child: Text(
                  initial,
                  style: GoogleFonts.inter(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: _ProfileColors.emerald,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            name,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: _ProfileColors.darkSlate,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _ProfileColors.tealText,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: _ProfileColors.emeraldBg,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: _ProfileColors.emeraldBorder),
            ),
            child: Text(
              'Active Status',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _ProfileColors.emeraldText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3. CONTACT INFORMATION CARD
  // ===========================================================================

  Widget _buildContactCard() {
    final displayEmail = _profile.email.isNotEmpty
        ? _profile.email
        : (_profile.personalEmail.isNotEmpty ? _profile.personalEmail : 'N/A');
    final displayPhone =
        _profile.phone.isNotEmpty ? _profile.phone : 'Not provided';
    final displayLocation = _profile.location.isNotEmpty
        ? _profile.location
        : (_profile.availableLocations.isNotEmpty
            ? _profile.availableLocations.first
            : 'Not provided');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ProfileColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Contact Information',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _ProfileColors.darkSlate,
            ),
          ),
          const Divider(height: 22, color: _ProfileColors.subtleBorder),
          _ContactRow(
            icon: Icons.mail_outline_rounded,
            value: displayEmail,
          ),
          const SizedBox(height: 12),
          _ContactRow(
            icon: Icons.phone_outlined,
            value: displayPhone,
          ),
          const SizedBox(height: 12),
          _ContactRow(
            icon: Icons.location_on_outlined,
            value: displayLocation,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 4. EMPLOYMENT DETAILS CARD
  // ===========================================================================

  Widget _buildEmploymentDetailsCard(String dept) {
    final resolvedManager =
        EmployeeProfileData._normalizeManagerValue(_profile.managerName);
    final manager = resolvedManager.isNotEmpty
        ? resolvedManager
        : 'No Manager Assigned';
    final empId =
        _profile.empId.isNotEmpty ? _profile.empId : 'Not Assigned';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ProfileColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Employment Details',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: _ProfileColors.darkSlate,
            ),
          ),
          const Divider(height: 22, color: _ProfileColors.subtleBorder),
          _EmploymentItem(
            label: 'Department',
            icon: Icons.work_outline_rounded,
            value: dept,
          ),
          const SizedBox(height: 14),
          _EmploymentItem(
            label: 'Joining Date',
            icon: Icons.calendar_today_outlined,
            value: _formatJoiningDate(_profile.joiningDate),
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reporting Manager',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _ProfileColors.mutedSlate,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  CircleAvatar(
                    radius: 11,
                    backgroundColor: _ProfileColors.primaryTeal,
                    child: Text(
                      manager[0].toUpperCase(),
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      manager,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ProfileColors.darkSlate,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _EmploymentItem(
            label: 'Employee ID',
            icon: Icons.verified_user_outlined,
            value: empId,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 5. VERIFIED SKILLS CARD
  // ===========================================================================

  Widget _buildSkillsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ProfileColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Verified Skills',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _ProfileColors.darkSlate,
                ),
              ),
              TextButton(
                onPressed: _openAddSkillDialog,
                style: TextButton.styleFrom(
                  foregroundColor: _ProfileColors.primaryTeal,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '+ Add Skill',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: _ProfileColors.subtleBorder),
          if (_profile.skills.isEmpty)
            Text(
              'No verified skills listed yet. Tap Add Skill to get started.',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: _ProfileColors.mutedSlate,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(_profile.skills.length, (idx) {
                final isPrimary = idx < 4;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isPrimary
                        ? _ProfileColors.tealBg
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isPrimary
                          ? _ProfileColors.tealBorder
                          : _ProfileColors.border,
                    ),
                  ),
                  child: Text(
                    _profile.skills[idx],
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isPrimary
                          ? _ProfileColors.tealText
                          : _ProfileColors.darkSlate,
                    ),
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 6. ACCOUNT SECURITY & LOGOUT
  // ===========================================================================

  Widget _buildAccountActionsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _ProfileColors.border),
      ),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openChangePasswordSheet,
              icon: const Icon(Icons.lock_outline_rounded, size: 18),
              label: Text(
                'Update Password',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _ProfileColors.darkSlate,
                side: const BorderSide(color: _ProfileColors.border),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _handleLogout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                'Secure Log Out',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _ProfileColors.roseText,
                side: const BorderSide(color: _ProfileColors.roseBorder),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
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

class _AnimatedCard extends StatelessWidget {
  final int delayMs;
  final Widget child;

  const _AnimatedCard({required this.delayMs, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, val, c) => Opacity(
        opacity: val,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - val)),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final String value;

  const _ContactRow({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: _ProfileColors.mutedSlate),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _ProfileColors.darkSlate,
            ),
          ),
        ),
      ],
    );
  }
}

class _EmploymentItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final String value;

  const _EmploymentItem({
    required this.label,
    required this.icon,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _ProfileColors.mutedSlate,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Icon(icon, size: 17, color: _ProfileColors.tealText),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ProfileColors.darkSlate,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  final EmployeeProfileData profile;
  final Future<void> Function({
    required String name,
    required String email,
    required String phone,
    required String location,
    required String emergencyContact,
  }) onSave;

  const _EditProfileSheet({required this.profile, required this.onSave});

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _emergencyCtrl;
  String? _selectedLocation;
  bool _saving = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profile.name);
    _emailCtrl = TextEditingController(
      text: widget.profile.personalEmail.isNotEmpty
          ? widget.profile.personalEmail
          : widget.profile.email,
    );
    _phoneCtrl = TextEditingController(text: widget.profile.phone);
    _locationCtrl = TextEditingController(text: widget.profile.location);
    _emergencyCtrl = TextEditingController(text: widget.profile.emergencyContact);
    if (widget.profile.availableLocations.contains(widget.profile.location)) {
      _selectedLocation = widget.profile.location;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    _emergencyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      final loc = widget.profile.availableLocations.isNotEmpty
          ? (_selectedLocation ?? _locationCtrl.text.trim())
          : _locationCtrl.text.trim();

      await widget.onSave(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        location: loc,
        emergencyContact: _emergencyCtrl.text.trim(),
      );
      if (mounted) Navigator.of(context).pop();
    } on UnauthorizedException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      await AuthSession.handleUnauthorized(context, message: e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _err = e.toString().replaceFirst('Exception: ', '');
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
                    color: _ProfileColors.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Edit Profile',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _ProfileColors.darkSlate,
                ),
              ),
              const SizedBox(height: 14),
              if (_err != null) ...[
                Text(
                  _err!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _ProfileColors.roseText,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Full Name',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email Address',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Email is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emergencyCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Emergency Contact',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              if (widget.profile.availableLocations.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: _selectedLocation,
                  decoration: InputDecoration(
                    labelText: 'Company Work Location',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: widget.profile.availableLocations
                      .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedLocation = v),
                )
              else
                TextFormField(
                  controller: _locationCtrl,
                  decoration: InputDecoration(
                    labelText: 'Work Location / Address',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _ProfileColors.primaryTeal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _saving
                      ? const SkeletonButtonContent(label: 'Saving...')
                      : Text(
                          'Save Changes',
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

class _ChangePasswordSheet extends StatefulWidget {
  final String empId;

  const _ChangePasswordSheet({required this.empId});

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;
  String? _err;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_currentCtrl.text.isEmpty ||
        _newCtrl.text.isEmpty ||
        _confirmCtrl.text.isEmpty) {
      setState(() => _err = 'All password fields are required.');
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _err = 'New passwords do not match.');
      return;
    }

    setState(() {
      _saving = true;
      _err = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = await AuthSession.getToken(prefs);
      if (token == null) {
        if (!mounted) return;
        Navigator.of(context).pop();
        await AuthSession.handleUnauthorized(context);
        return;
      }

      final uri = Uri.parse(ApiConstants.changePassword);
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };
      final payload = jsonEncode({
        'currentPassword': _currentCtrl.text,
        'newPassword': _newCtrl.text,
        'confirmPassword': _confirmCtrl.text,
      });

      var res = await http
          .post(uri, headers: headers, body: payload)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 404 || res.statusCode == 405) {
        res = await http
            .put(uri, headers: headers, body: payload)
            .timeout(const Duration(seconds: 12));
      }

      if (!mounted) return;
      final clean = res.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
      dynamic decoded;
      if (clean.isNotEmpty) {
        try {
          decoded = jsonDecode(clean);
        } catch (_) {}
      }
      final Map<String, dynamic> data =
          decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};

      if (res.statusCode == 401) {
        Navigator.of(context).pop();
        await AuthSession.handleUnauthorized(
          context,
          message: (data['message'] ?? data['error'])?.toString(),
        );
        return;
      }

      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          data['success'] != false &&
          data['status']?.toString().toLowerCase() != 'error') {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password updated successfully!'),
            backgroundColor: _ProfileColors.primaryTeal,
          ),
        );
      } else {
        setState(() {
          _saving = false;
          _err = (data['message'] ?? data['error'])?.toString() ??
              'Failed to update password.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _err = 'Network error: $e';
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _ProfileColors.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Update Password',
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: _ProfileColors.darkSlate,
            ),
          ),
          const SizedBox(height: 14),
          if (_err != null) ...[
            Text(
              _err!,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ProfileColors.roseText,
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _currentCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'Current Password',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _newCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'New Password',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _confirmCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'Confirm New Password',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: _ProfileColors.primaryTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _saving
                  ? const SkeletonButtonContent(label: 'Updating...')
                  : const Text('Save New Password'),
            ),
          ),
        ],
      ),
    );
  }
}
