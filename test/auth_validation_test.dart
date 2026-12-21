import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/utils/auth_validators.dart';

void main() {
  group('AuthValidators - Full Name Validation', () {
    test('rejects null or empty full name', () {
      expect(AuthValidators.validateFullName(null), 'Full name is required');
      expect(AuthValidators.validateFullName(''), 'Full name is required');
      expect(AuthValidators.validateFullName('   '), 'Full name is required');
    });

    test('rejects names shorter than 2 characters', () {
      expect(AuthValidators.validateFullName('A'), 'Name must be at least 2 characters');
    });

    test('rejects names with invalid characters or numbers', () {
      expect(
        AuthValidators.validateFullName('John123'),
        'Name can only contain letters, spaces, hyphens, and apostrophes',
      );
      expect(
        AuthValidators.validateFullName('John_Doe'),
        'Name can only contain letters, spaces, hyphens, and apostrophes',
      );
      expect(
        AuthValidators.validateFullName('User@Name'),
        'Name can only contain letters, spaces, hyphens, and apostrophes',
      );
    });

    test('accepts valid full names with hyphens and apostrophes', () {
      expect(AuthValidators.validateFullName('John Doe'), isNull);
      expect(AuthValidators.validateFullName("Mary-Jane O'Connor"), isNull);
      expect(AuthValidators.validateFullName('  Dr. Watson  '), isNotNull); // dot is not allowed
      expect(AuthValidators.validateFullName('  Watson  '), isNull); // properly trimmed
    });
  });

  group('AuthValidators - Username Validation', () {
    test('rejects null, empty, or whitespace username', () {
      expect(AuthValidators.validateUsername(null), 'Username is required');
      expect(AuthValidators.validateUsername(''), 'Username is required');
      expect(AuthValidators.validateUsername('   '), 'Username is required');
    });

    test('rejects usernames shorter than 3 or longer than 20 characters', () {
      expect(AuthValidators.validateUsername('ab'), 'Username must be at least 3 characters');
      expect(
        AuthValidators.validateUsername('a' * 21),
        'Username cannot exceed 20 characters',
      );
    });

    test('rejects usernames with spaces or special characters', () {
      expect(
        AuthValidators.validateUsername('john doe'),
        'Username can only contain letters, numbers, and underscores',
      );
      expect(
        AuthValidators.validateUsername('john-doe'),
        'Username can only contain letters, numbers, and underscores',
      );
      expect(
        AuthValidators.validateUsername('user@hub'),
        'Username can only contain letters, numbers, and underscores',
      );
    });

    test('accepts valid alphanumeric and underscored usernames', () {
      expect(AuthValidators.validateUsername('john_doe'), isNull);
      expect(AuthValidators.validateUsername('alex123'), isNull);
      expect(AuthValidators.validateUsername('Code_Master_99'), isNull);
    });
  });

  group('AuthValidators - Email Validation', () {
    test('rejects null or empty email', () {
      expect(AuthValidators.validateEmail(null), 'Email address is required');
      expect(AuthValidators.validateEmail(''), 'Email address is required');
      expect(AuthValidators.validateEmail('   '), 'Email address is required');
    });

    test('rejects malformed email addresses', () {
      expect(AuthValidators.validateEmail('plainaddress'), 'Please enter a valid email address');
      expect(AuthValidators.validateEmail('@missingusername.com'), 'Please enter a valid email address');
      expect(AuthValidators.validateEmail('user@.com'), 'Please enter a valid email address');
      expect(AuthValidators.validateEmail('user@domain'), 'Please enter a valid email address');
    });

    test('accepts valid email addresses', () {
      expect(AuthValidators.validateEmail('user@example.com'), isNull);
      expect(AuthValidators.validateEmail('first.last@company.org'), isNull);
      expect(AuthValidators.validateEmail('  student+test@edu.co.in  '), isNull);
    });
  });

  group('AuthValidators - Password Rule Evaluation', () {
    test('detects missing length requirement', () {
      final reqs = AuthValidators.evaluatePassword('Ab1!');
      expect(reqs.hasMinLength, isFalse);
      expect(reqs.hasUppercase, isTrue);
      expect(reqs.hasLowercase, isTrue);
      expect(reqs.hasNumber, isTrue);
      expect(reqs.hasSpecialChar, isTrue);
      expect(reqs.isAllSatisfied, isFalse);
    });

    test('detects missing uppercase letter', () {
      final reqs = AuthValidators.evaluatePassword('password123!');
      expect(reqs.hasMinLength, isTrue);
      expect(reqs.hasUppercase, isFalse);
      expect(reqs.isAllSatisfied, isFalse);
    });

    test('detects missing lowercase letter', () {
      final reqs = AuthValidators.evaluatePassword('PASSWORD123!');
      expect(reqs.hasMinLength, isTrue);
      expect(reqs.hasLowercase, isFalse);
      expect(reqs.isAllSatisfied, isFalse);
    });

    test('detects missing number', () {
      final reqs = AuthValidators.evaluatePassword('Password!@#');
      expect(reqs.hasMinLength, isTrue);
      expect(reqs.hasNumber, isFalse);
      expect(reqs.isAllSatisfied, isFalse);
    });

    test('detects missing special character', () {
      final reqs = AuthValidators.evaluatePassword('Password123');
      expect(reqs.hasMinLength, isTrue);
      expect(reqs.hasSpecialChar, isFalse);
      expect(reqs.isAllSatisfied, isFalse);
    });

    test('evaluates fully compliant password correctly', () {
      final reqs = AuthValidators.evaluatePassword('XchangeHub#2026');
      expect(reqs.hasMinLength, isTrue);
      expect(reqs.hasUppercase, isTrue);
      expect(reqs.hasLowercase, isTrue);
      expect(reqs.hasNumber, isTrue);
      expect(reqs.hasSpecialChar, isTrue);
      expect(reqs.isAllSatisfied, isTrue);
      expect(reqs.metCount, 5);
    });

    test('form validator returns specific message for first missing rule', () {
      expect(AuthValidators.validatePassword(null), 'Password is required');
      expect(AuthValidators.validatePassword(''), 'Password is required');
      expect(AuthValidators.validatePassword('Abc1!'), 'Password must be at least 8 characters');
      expect(AuthValidators.validatePassword('abcdef123!'), 'Password must contain at least one uppercase letter');
      expect(AuthValidators.validatePassword('ABCDEF123!'), 'Password must contain at least one lowercase letter');
      expect(AuthValidators.validatePassword('Abcdefgh!'), 'Password must contain at least one number');
      expect(AuthValidators.validatePassword('Abcdefgh1'), 'Password must contain at least one special character');
      expect(AuthValidators.validatePassword('ValidPass123#'), isNull);
    });
  });

  group('AuthValidators - Password Strength', () {
    test('returns none for empty password', () {
      expect(AuthValidators.evaluateStrength(''), PasswordStrength.none);
    });

    test('returns weak when meeting <= 2 criteria', () {
      expect(AuthValidators.evaluateStrength('short'), PasswordStrength.weak);
      expect(AuthValidators.evaluateStrength('12345678'), PasswordStrength.weak);
    });

    test('returns fair when meeting 3 criteria', () {
      expect(AuthValidators.evaluateStrength('password123'), PasswordStrength.fair);
    });

    test('returns good when meeting 4 criteria or 5 criteria under 12 chars', () {
      expect(AuthValidators.evaluateStrength('Pass12!a'), PasswordStrength.good);
      expect(AuthValidators.evaluateStrength('Pass123456'), PasswordStrength.good);
    });

    test('returns strong when meeting all criteria with 12+ chars', () {
      expect(AuthValidators.evaluateStrength('XchangeHub!2026Secure'), PasswordStrength.strong);
    });
  });

  group('AuthValidators - Confirm Password Validation', () {
    test('rejects null or empty confirm password', () {
      expect(
        AuthValidators.validateConfirmPassword(null, 'Password123!'),
        'Please confirm your password',
      );
      expect(
        AuthValidators.validateConfirmPassword('', 'Password123!'),
        'Please confirm your password',
      );
    });

    test('rejects mismatched password', () {
      expect(
        AuthValidators.validateConfirmPassword('Different123!', 'Password123!'),
        'Passwords do not match',
      );
    });

    test('accepts matching password', () {
      expect(
        AuthValidators.validateConfirmPassword('Password123!', 'Password123!'),
        isNull,
      );
    });
  });
}
