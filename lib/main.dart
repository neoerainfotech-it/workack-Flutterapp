import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';

import 'api_constants.dart';
import 'constants.dart';
import 'splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark, 
  ));

  final prefs = await SharedPreferences.getInstance();
  final bool onboardingCompleted = prefs.getBool('onboardingCompleted') ?? false;
  final bool isLoggedInFlag = prefs.getBool('isLoggedIn') ?? false;
  final String savedToken = (prefs.getString(ApiConstants.tokenKey) ??
          prefs.getString('token') ??
          prefs.getString('auth_token') ??
          prefs.getString('access_token') ??
          '')
      .trim();
  final String savedEmpId = (prefs.getString('emp_id') ?? '').trim();
  final bool isLoggedIn =
      isLoggedInFlag && (savedToken.isNotEmpty || savedEmpId.isNotEmpty);

  runApp(AttendanceApp(
    onboardingCompleted: onboardingCompleted, 
    isLoggedIn: isLoggedIn, 
  ));
}

class AttendanceApp extends StatelessWidget {
  final bool onboardingCompleted;
  final bool isLoggedIn; 
  
  const AttendanceApp({
    super.key, 
    required this.onboardingCompleted,
    required this.isLoggedIn,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Workack Attendance',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: kMilkWhite,
        primaryColor: kPrimaryGreen,
        textTheme: GoogleFonts.interTextTheme(Theme.of(context).textTheme),
        useMaterial3: true,
      ),
      home: SplashScreen(
        onboardingCompleted: onboardingCompleted,
        isLoggedIn: isLoggedIn,
      ),
    );
  }
}