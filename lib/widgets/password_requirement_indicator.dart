import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../utils/auth_validators.dart';

class PasswordRequirementIndicator extends StatelessWidget {
  final String password;

  const PasswordRequirementIndicator({
    super.key,
    required this.password,
  });

  @override
  Widget build(BuildContext context) {
    final reqs = AuthValidators.evaluatePassword(password);
    final strength = AuthValidators.evaluateStrength(password);

    if (password.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        // Strength bar and label
        _buildStrengthBar(strength),
        const SizedBox(height: 12),
        // Requirements checklist
        _buildRequirementItem('At least 8 characters', reqs.hasMinLength),
        _buildRequirementItem('At least 1 uppercase letter (A-Z)', reqs.hasUppercase),
        _buildRequirementItem('At least 1 lowercase letter (a-z)', reqs.hasLowercase),
        _buildRequirementItem('At least 1 number (0-9)', reqs.hasNumber),
        _buildRequirementItem('At least 1 special character (!@#\$%...)', reqs.hasSpecialChar),
      ],
    );
  }

  Widget _buildStrengthBar(PasswordStrength strength) {
    Color barColor;
    String label;
    double progress;

    switch (strength) {
      case PasswordStrength.weak:
        barColor = AppTheme.errorColor;
        label = 'Weak';
        progress = 0.25;
        break;
      case PasswordStrength.fair:
        barColor = AppTheme.warningColor;
        label = 'Fair';
        progress = 0.50;
        break;
      case PasswordStrength.good:
        barColor = const Color(0xFF29B6F6);
        label = 'Good';
        progress = 0.75;
        break;
      case PasswordStrength.strong:
        barColor = AppTheme.successColor;
        label = 'Strong';
        progress = 1.0;
        break;
      case PasswordStrength.none:
        barColor = Colors.grey.shade300;
        label = '';
        progress = 0.0;
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Password Strength',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade700,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: barColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: Colors.grey.shade200,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
            minHeight: 6,
          ),
        ),
      ],
    );
  }

  Widget _buildRequirementItem(String text, bool isMet) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            isMet ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 16,
            color: isMet ? AppTheme.successColor : Colors.grey.shade400,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: isMet ? AppTheme.textPrimaryColor : AppTheme.textSecondaryColor,
                fontWeight: isMet ? FontWeight.w500 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
