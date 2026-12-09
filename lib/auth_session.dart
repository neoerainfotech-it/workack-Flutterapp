import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';
import 'login_screen.dart';

/// Thrown when an API request receives a 401 Unauthorized response.
class UnauthorizedException implements Exception {
  final String message;

  const UnauthorizedException([
    this.message = 'Session expired. Please log in again.',
  ]);

  @override
  String toString() => message;
}

/// Shared helper for reading, clearing, and recovering from expired JWT tokens.
class AuthSession {
  static bool _isRedirecting = false;

  static const List<String> _tokenKeys = [
    ApiConstants.tokenKey,
    'token',
    'auth_token',
    'access_token',
  ];

  static Future<String?> getToken([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    for (final key in _tokenKeys) {
      final value = prefs.getString(key)?.trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  static Future<void> clearSession([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    await prefs.setBool('isLoggedIn', false);
    for (final key in _tokenKeys) {
      await prefs.remove(key);
    }
  }

  static Future<void> handleUnauthorized(
    BuildContext context, {
    String? message,
  }) async {
    if (_isRedirecting) return;
    _isRedirecting = true;
    try {
      await clearSession();
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(message ?? 'Session expired. Please log in again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } finally {
      _isRedirecting = false;
    }
  }
}
