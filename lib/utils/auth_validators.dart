import 'package:email_validator/email_validator.dart';

/// Password requirement evaluation model
class PasswordRequirements {
  final bool hasMinLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasNumber;
  final bool hasSpecialChar;

  const PasswordRequirements({
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasNumber,
    required this.hasSpecialChar,
  });

  bool get isAllSatisfied =>
      hasMinLength &&
      hasUppercase &&
      hasLowercase &&
      hasNumber &&
      hasSpecialChar;

  int get metCount {
    int count = 0;
    if (hasMinLength) count++;
    if (hasUppercase) count++;
    if (hasLowercase) count++;
    if (hasNumber) count++;
    if (hasSpecialChar) count++;
    return count;
  }
}

enum PasswordStrength {
  none,
  weak,
  fair,
  good,
  strong,
}

class AuthValidators {
  // Regex patterns
  static final RegExp _nameRegExp = RegExp(r"^[a-zA-Z\s'-]{2,50}$");
  static final RegExp _usernameRegExp = RegExp(r'^[a-zA-Z0-9_]{3,20}$');
  static final RegExp _uppercaseRegExp = RegExp(r'[A-Z]');
  static final RegExp _lowercaseRegExp = RegExp(r'[a-z]');
  static final RegExp _numberRegExp = RegExp(r'[0-9]');
  static final RegExp _specialCharRegExp = RegExp(r'[!@#\$%^&*(),.?":{}|<>\-_=+\\\/\[\]~`]');

  /// Validates full name: required, trimmed, 2-50 characters, letters only with spaces/hyphens/apostrophes
  static String? validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Full name is required';
    }
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      return 'Name must be at least 2 characters';
    }
    if (trimmed.length > 50) {
      return 'Name cannot exceed 50 characters';
    }
    if (!_nameRegExp.hasMatch(trimmed)) {
      return 'Name can only contain letters, spaces, hyphens, and apostrophes';
    }
    return null;
  }

  /// Validates username: required, 3-20 chars, alphanumeric + underscores
  static String? validateUsername(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Username is required';
    }
    final trimmed = value.trim();
    if (trimmed.length < 3) {
      return 'Username must be at least 3 characters';
    }
    if (trimmed.length > 20) {
      return 'Username cannot exceed 20 characters';
    }
    if (!_usernameRegExp.hasMatch(trimmed)) {
      return 'Username can only contain letters, numbers, and underscores';
    }
    return null;
  }

  /// Validates email address format
  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email address is required';
    }
    final trimmed = value.trim();
    if (!EmailValidator.validate(trimmed)) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  /// Evaluates password requirements
  static PasswordRequirements evaluatePassword(String password) {
    return PasswordRequirements(
      hasMinLength: password.length >= 8,
      hasUppercase: _uppercaseRegExp.hasMatch(password),
      hasLowercase: _lowercaseRegExp.hasMatch(password),
      hasNumber: _numberRegExp.hasMatch(password),
      hasSpecialChar: _specialCharRegExp.hasMatch(password),
    );
  }

  /// Validates password field for form submission
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    final reqs = evaluatePassword(value);
    if (!reqs.hasMinLength) {
      return 'Password must be at least 8 characters';
    }
    if (!reqs.hasUppercase) {
      return 'Password must contain at least one uppercase letter';
    }
    if (!reqs.hasLowercase) {
      return 'Password must contain at least one lowercase letter';
    }
    if (!reqs.hasNumber) {
      return 'Password must contain at least one number';
    }
    if (!reqs.hasSpecialChar) {
      return 'Password must contain at least one special character';
    }
    return null;
  }

  /// Evaluates password strength category
  static PasswordStrength evaluateStrength(String password) {
    if (password.isEmpty) return PasswordStrength.none;
    final reqs = evaluatePassword(password);
    final count = reqs.metCount;

    if (count <= 2) {
      return PasswordStrength.weak;
    } else if (count == 3) {
      return PasswordStrength.fair;
    } else if (count == 4) {
      return PasswordStrength.good;
    } else {
      return password.length >= 12 ? PasswordStrength.strong : PasswordStrength.good;
    }
  }

  /// Validates confirm password
  static String? validateConfirmPassword(String? value, String originalPassword) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != originalPassword) {
      return 'Passwords do not match';
    }
    return null;
  }
}

