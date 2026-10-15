import '../../data/models/user.dart';

String? accountAccessRedirect(UserModel user, String path) {
  if (user.mustChangePassword)
    return path == '/change-password' ? null : '/change-password';
  if (path == '/change-password') return null;
  if (user.role != 'platform_admin' && user.centreStatus != 'active') {
    if (path == '/centre-status' ||
        (path == '/centre-profile' && user.role == 'center_head'))
      return null;
    return '/centre-status';
  }
  return null;
}
