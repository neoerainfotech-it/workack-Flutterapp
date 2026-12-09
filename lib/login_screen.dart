import 'package:http/http.dart' as http;
import 'dart:async';
import 'dart:convert';
import 'api_constants.dart'; 
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart'; 
import 'package:local_auth/local_auth.dart'; 
import 'package:flutter_secure_storage/flutter_secure_storage.dart'; 
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';
import 'dart:ui'; 
import 'constants.dart';
import 'permission_screen.dart'; // 🟢 ADD THIS IMPORT

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  bool _isPasswordVisible = false;
  bool _isLoading = false;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  // --- BIOMETRIC & VAULT VARIABLES ---
  final LocalAuthentication auth = LocalAuthentication();
  final FlutterSecureStorage secureStorage = const FlutterSecureStorage();
  bool _canCheckBiometrics = false;
  bool _hasSavedCredentials = false;

  @override
  void initState() {
    super.initState();
    
    // Entrance Animations Setup
    _animController = AnimationController(
      vsync: this, 
      duration: const Duration(milliseconds: 800)
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOut)
    );
    _slideAnimation = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutQuart)
    );
    
    _animController.forward();
    
    // Check for Biometrics on Startup
    _checkBiometricAvailability();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _animController.dispose();
    super.dispose();
  }

  // =====================================================================
  // BIOMETRIC LOGIC
  // =====================================================================
  Future<void> _checkBiometricAvailability() async {
    try {
      final bool canAuthenticateWithBiometrics = await auth.canCheckBiometrics;
      final bool canAuthenticate = canAuthenticateWithBiometrics || await auth.isDeviceSupported();
      
      // Look inside the secure vault
      String? savedEmail = await secureStorage.read(key: 'saved_email');
      String? savedPassword = await secureStorage.read(key: 'saved_password');

      if (mounted) {
        setState(() {
          _canCheckBiometrics = canAuthenticate;
          _hasSavedCredentials = (savedEmail != null && savedPassword != null);
        });
      }
    } catch (e) {
      debugPrint("Error checking biometrics: $e");
    }
  }

  Future<void> _authenticateWithBiometrics() async {
    try {
      final bool didAuthenticate = await auth.authenticate(
        localizedReason: 'Scan your face or fingerprint to log in to Workack',
      );

      if (didAuthenticate) {
        // Unlock the vault and grab the credentials
        String? savedEmail = await secureStorage.read(key: 'saved_email');
        String? savedPassword = await secureStorage.read(key: 'saved_password');
        
        if (savedEmail != null && savedPassword != null) {
          _emailController.text = savedEmail;
          _passwordController.text = savedPassword;
          _handleLogin(isBiometricLogin: true);
        }
      }
    } catch (e) {
      _showErrorSnackBar("Biometric authentication failed or was canceled.");
    }
  }

  // =====================================================================
  // 自由 GROUND PERMISSIONS HANDSHAKE ENGINE
  // =====================================================================
  Future<void> _ensureAppPermissions() async {
    if (kIsWeb) return; // Skip hardware constraints on web environments

    // 1. Core Permissions Map Checklist Request
    Map<Permission, PermissionStatus> statuses = await [
      Permission.camera,
      Permission.locationWhenInUse,
    ].request();

    // 2. Safe Dynamic Storage Level Assessment (Handles newer Android SDK 33+ vs Legacy Storage)
    if (defaultTargetPlatform == TargetPlatform.android) {
      // For modern Android devices, request photos/media access natively instead of broken legacy blocks
      await Permission.photos.request();
    } else {
      await Permission.storage.request();
    }

    // 3. Proactive Location Check Escalation
    // If locationWhenInUse is granted, smoothly escalate to locationAlways to avoid background check-out lockouts
    if (statuses[Permission.locationWhenInUse]!.isGranted) {
      await Permission.locationAlways.request();
    }

    // 4. Force System Settings Check fallback if permanently blocked by user choice
    if (statuses[Permission.locationWhenInUse]!.isPermanentlyDenied || 
        statuses[Permission.camera]!.isPermanentlyDenied) {
      _showInlineStatusSnackBar("Camera & Location tracking are required for Workack. Opening settings...");
      await Future.delayed(const Duration(seconds: 2));
      await openAppSettings();
    }
  }

  // =====================================================================
  // SERVER LOGIN LOGIC
  // =====================================================================
  Future<void> _handleLogin({bool isBiometricLogin = false}) async {
    if (_formKey.currentState!.validate() || isBiometricLogin) {
      FocusScope.of(context).unfocus();
      setState(() => _isLoading = true);
      
      try {
        final response = await http.post(
          Uri.parse(ApiConstants.login),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'email': _emailController.text.trim(),
            'password': _passwordController.text,
          }),
        ).timeout(const Duration(seconds: 15));

        if (!mounted) return;

        Map<String, dynamic>? responseData;
        final cleanBody =
            response.body.trim().replaceFirst(RegExp(r'^\ufeff'), '');
        if (cleanBody.isNotEmpty) {
          try {
            final decoded = jsonDecode(cleanBody);
            if (decoded is Map<String, dynamic>) {
              responseData = decoded;
            }
          } catch (_) {}
        }

        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            responseData != null &&
            (responseData['success'] == true ||
                responseData['status'] == 'success')) {
          final dynamic dataBlock = responseData['data'];
          final token = (responseData['token'] ??
                  (dataBlock is Map ? dataBlock['token'] : null) ??
                  '')
              .toString()
              .trim();
          final rawUser = responseData['user'] ??
              (dataBlock is Map ? (dataBlock['user'] ?? dataBlock) : null);
          final Map<String, dynamic> user = rawUser is Map<String, dynamic>
              ? rawUser
              : <String, dynamic>{};

          if (token.isEmpty) {
            _showErrorSnackBar(
              'Authentication token missing from server response.',
            );
            return;
          }

          // Save local application preferences baseline
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('isLoggedIn', true);
          await prefs.setString(ApiConstants.tokenKey, token);
          await prefs.setString('token', token);
          await prefs.setString('auth_token', token);
          await prefs.setString('access_token', token);
          await prefs.setString('user_id', user['id']?.toString() ?? '');
          await prefs.setString(
            'emp_id',
            user['employeeId']?.toString() ??
                user['empId']?.toString() ??
                user['id']?.toString() ??
                '',
          );
          await prefs.setString(
            'full_name',
            (user['name'] ?? user['fullName'] ?? '').toString(),
          );
          await prefs.setString(
            'company_id',
            (user['companyId'] ?? user['company_id'] ?? '').toString(),
          );
          await prefs.setString(
            'role_name',
            (user['roleName'] ?? user['role'] ?? 'Employee').toString(),
          );

          // Biometric initialization choice sequence
          if (!isBiometricLogin && _canCheckBiometrics) {
            if (!mounted) return;

            bool? wantsBiometrics = await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (dialogContext) => AlertDialog(
                title: Text("Enable Fast Login?", style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
                content: Text("Use Fingerprint or Face ID for future logins?", style: GoogleFonts.inter()),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text("No")),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryGreen),
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text("Enable", style: TextStyle(color: Colors.white))
                  ),
                ],
              ),
            );

            if (!mounted) return;

            if (wantsBiometrics == true) {
              await secureStorage.write(key: 'saved_email', value: _emailController.text.trim());
              await secureStorage.write(key: 'saved_password', value: _passwordController.text);
            }
          }

          // 🟢 CRITICAL SYNC: Ensure permissions are fully granted right before structural screen swaps
          await _ensureAppPermissions();

          if (!mounted) return;
          // 🟢 REDIRECT ROUTE CHANGE: Send users to the beautifully isolated Permission Screen first
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const PermissionScreen()),
            (route) => false,
          );
        } else if (response.statusCode == 401 || response.statusCode == 403) {
          final serverMessage = responseData?['message']?.toString().trim();
          _showErrorSnackBar(
            (serverMessage != null && serverMessage.isNotEmpty)
                ? serverMessage
                : 'Invalid credentials or unauthorized access.',
          );
        } else {
          final serverMessage = responseData?['message']?.toString().trim();
          _showErrorSnackBar(
            (serverMessage != null && serverMessage.isNotEmpty)
                ? serverMessage
                : 'Server error: ${response.statusCode}',
          );
        }
      } on TimeoutException {
        if (!mounted) return;
        _showErrorSnackBar('Connection timed out. Please try again.');
      } catch (e) {
        if (!mounted) return;
        _showErrorSnackBar('Network error. Please check your connection.');
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  void _showInlineStatusSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.inter(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
        backgroundColor: kTextDark.withValues(alpha: 0.9),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  InputDecoration _buildLocalInputDecoration({required String hint, required IconData prefixIcon, Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(color: kTextMuted),
      prefixIcon: Icon(prefixIcon, color: kPrimaryGreen),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.05))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kPrimaryGreen, width: 2)),
    );
  }

  // =====================================================================
  // UI LAYOUT
  // =====================================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9), 
      body: Stack(
        children: [
          Positioned(
            top: -100,
            right: -50,
            child: _buildBackgroundOrb(250, kPrimaryGreen.withValues(alpha: 0.15)),
          ),
          Positioned(
            bottom: -50,
            left: -100,
            child: _buildBackgroundOrb(300, kSecondaryGreen.withValues(alpha: 0.1)),
          ),
          
          SafeArea(
            child: Center( 
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 450),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: SlideTransition(
                              position: _slideAnimation,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _buildAppHeader(),
                                  const SizedBox(height: 40),

                                  Container(
                                    padding: const EdgeInsets.all(32),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(color: Colors.black.withValues(alpha: 0.03)),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.04),
                                          blurRadius: 24,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: Form(
                                      key: _formKey,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "Welcome Back",
                                            style: GoogleFonts.inter(fontSize: 26, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.5),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            "Enter your credentials to manage your workforce.",
                                            style: GoogleFonts.inter(fontSize: 14, color: kTextMuted, height: 1.4),
                                          ),
                                          
                                          const SizedBox(height: 32),

                                          // Email Input
                                          Text("Email Address", style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: kTextDark, letterSpacing: 0.5)),
                                          const SizedBox(height: 8),
                                          TextFormField(
                                            controller: _emailController,
                                            keyboardType: TextInputType.emailAddress,
                                            textInputAction: TextInputAction.next,
                                            style: GoogleFonts.inter(fontWeight: FontWeight.w500),
                                            validator: (value) {
                                              if (value == null || value.isEmpty) return 'Please enter your email';
                                              if (!value.contains('@')) return 'Enter a valid email address';
                                              return null;
                                            },
                                            decoration: _buildLocalInputDecoration(hint: "name@company.com", prefixIcon: Icons.email_outlined),
                                          ),

                                          const SizedBox(height: 20),

                                          // Password Input
                                          Text("Password", style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: kTextDark, letterSpacing: 0.5)),
                                          const SizedBox(height: 8),
                                          TextFormField(
                                            controller: _passwordController,
                                            obscureText: !_isPasswordVisible,
                                            textInputAction: TextInputAction.done,
                                            onFieldSubmitted: (_) {
                                              if (!_isLoading) _handleLogin();
                                            },
                                            style: GoogleFonts.inter(fontWeight: FontWeight.w500),
                                            validator: (value) {
                                              if (value == null || value.isEmpty) return 'Please enter your password';
                                              if (value.length < 6) return 'Password must be at least 6 characters';
                                              return null;
                                            },
                                            decoration: _buildLocalInputDecoration(
                                              hint: "••••••••",
                                              prefixIcon: Icons.lock_outline_rounded,
                                              suffixIcon: IconButton(
                                                icon: Icon(_isPasswordVisible ? Icons.visibility_off : Icons.visibility, color: kTextMuted, size: 20),
                                                onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                                              ),
                                            ),
                                          ),

                                          const SizedBox(height: 24),

                                          // Actions Row
                                          Row(
                                            children: [
                                              Expanded(
                                                child: SizedBox(
                                                  height: 56,
                                                  child: ElevatedButton(
                                                    onPressed: _isLoading ? null : () => _handleLogin(),
                                                    style: ElevatedButton.styleFrom(
                                                      padding: EdgeInsets.zero,
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                                      elevation: 8,
                                                      shadowColor: kPrimaryGreen.withValues(alpha: 0.3),
                                                    ),
                                                    child: Ink(
                                                      decoration: BoxDecoration(
                                                        gradient: const LinearGradient(colors: [kPrimaryGreen, kSecondaryGreen], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                                        borderRadius: BorderRadius.circular(16),
                                                      ),
                                                      child: Container(
                                                        alignment: Alignment.center,
                                                        child: _isLoading 
                                                          ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                                                          : Text("Sign In", style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              
                                              // Biometric Fast Login Button
                                              if (_canCheckBiometrics && _hasSavedCredentials) ...[
                                                const SizedBox(width: 16),
                                                SizedBox(
                                                  height: 56,
                                                  width: 56,
                                                  child: OutlinedButton(
                                                    onPressed: _isLoading ? null : _authenticateWithBiometrics,
                                                    style: OutlinedButton.styleFrom(
                                                      padding: EdgeInsets.zero,
                                                      side: const BorderSide(color: kPrimaryGreen, width: 2),
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                                    ),
                                                    child: const Icon(Icons.fingerprint_rounded, color: kPrimaryGreen, size: 28),
                                                  ),
                                                ),
                                              ]
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 40), 
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppHeader() {
    return Column(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(color: kPrimaryGreen.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 10)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset(
              'assets/images/logo.png', 
              width: 80,
              height: 80,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: kPrimaryGreen,
                child: const Icon(Icons.apartment_rounded, color: Colors.white, size: 40),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          "Workack",
          style: GoogleFonts.inter(fontSize: 28, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -1),
        ),
        const SizedBox(height: 4),
        Text(
          "Smart Attendance System",
          style: GoogleFonts.inter(fontSize: 13, color: kTextMuted, fontWeight: FontWeight.w500, letterSpacing: 0.5),
        ),
      ],
    );
  }

  Widget _buildBackgroundOrb(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
        child: Container(color: Colors.transparent),
      ),
    );
  }
}