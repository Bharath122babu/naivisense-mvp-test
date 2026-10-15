import '../user.dart';

class AuthResponse {
  final String accessToken;
  final String refreshToken;
  final UserModel user;
  final bool verificationRequired;

  const AuthResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    this.verificationRequired = false,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> j) {
    return AuthResponse(
      accessToken: j['cookieSession'] == true
          ? 'cookie-session'
          : (j['accessToken'] as String? ?? ''),
      refreshToken: j['cookieSession'] == true
          ? 'cookie-session'
          : (j['refreshToken'] as String? ?? ''),
      user: UserModel.fromJson(j['user']),
      verificationRequired: j['verificationRequired'] == true,
    );
  }
}
