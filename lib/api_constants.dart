class ApiConstants {
  static const String baseUrl =
      'https://workack.com/HRMS-Workack/api_proxy.php/api/hrms';

  static const String tokenKey = 'jwt_token';

  // ==========================================
  // AUTHENTICATION & PROFILE (HRMS-Workack)
  // ==========================================
  static const String login = '$baseUrl/auth/login';
  static const String me = '$baseUrl/auth/me';
  static const String updateProfile = '$baseUrl/auth/profile';
  static const String changePassword = '$baseUrl/auth/change-password';

  // ==========================================
  // CORE MODULES (HRMS-Workack)
  // ==========================================
  static const String tasks = '$baseUrl/tasks';
  static const String wfh = '$baseUrl/wfh';
  static const String attendance = '$baseUrl/attendance';
  static const String leaves = '$baseUrl/leaves';
  static const String announcements = '$baseUrl/announcements';
  static const String chat = '$baseUrl/chat';
}
