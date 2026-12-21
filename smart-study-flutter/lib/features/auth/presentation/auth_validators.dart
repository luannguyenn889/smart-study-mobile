/// Inline form validators for Auth screens (matching backend schema rules).
abstract final class AuthValidators {
  static final RegExp _emailRegex = RegExp(
    r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$',
  );

  static String? validateFullName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập họ và tên.';
    }
    if (trimmed.length < 2) {
      return 'Họ và tên phải có ít nhất 2 ký tự.';
    }
    return null;
  }

  static String? validateEmail(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập email.';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Email không đúng định dạng.';
    }
    return null;
  }

  static String? validatePassword(String value) {
    if (value.isEmpty) {
      return 'Vui lòng nhập mật khẩu.';
    }
    if (value.length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự.';
    }
    return null;
  }

  static String? validateConfirmPassword(String password, String confirm) {
    if (confirm.isEmpty) {
      return 'Vui lòng xác nhận mật khẩu.';
    }
    if (password != confirm) {
      return 'Mật khẩu xác nhận không khớp.';
    }
    return null;
  }
}
