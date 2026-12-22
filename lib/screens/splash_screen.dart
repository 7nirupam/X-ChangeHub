import 'package:flutter/foundation.dart' show kIsWeb;
import 'xubi_tour.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../core/design_system/scenes.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));

    _controller.forward();
    _checkAuthAndNavigate();
  }

  Future<void> _checkAuthAndNavigate() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Wait for Firebase Auth to restore session (if any)
    // This gives Firebase time to check if user is already logged in
    await Future.delayed(const Duration(milliseconds: 500));

    // Wait for auth provider to load current user if Firebase user exists
    int attempts = 0;
    while (attempts < 10) {
      if (!mounted) return;

      // If we have a current user, we're authenticated
      if (authProvider.currentUser != null) {
        break;
      }

      // Wait a bit more for auth state to load
      await Future.delayed(const Duration(milliseconds: 200));
      attempts++;
    }

    // Ensure minimum splash duration for UX
    await Future.delayed(const Duration(milliseconds: 1500));

    if (!mounted) return;

    if (await XubiTour.shouldShow() && mounted) {
      await XubiTour.open(context);
    }
    if (!mounted) return;
    // Navigate based on auth state, email verification, and web direct routes
    if (authProvider.isAuthenticated) {
      if (authProvider.isEmailVerified) {
        Navigator.pushReplacementNamed(context, '/home');
      } else {
        Navigator.pushReplacementNamed(context, '/verify-email');
      }
    } else {
      if (kIsWeb && Uri.base.fragment.contains('register')) {
        Navigator.pushReplacementNamed(context, '/register');
      } else {
        Navigator.pushReplacementNamed(context, '/login');
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: lilac,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: const SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(size: Size(158, 170), painter: Scout()),
                  SizedBox(height: 14),
                  Text(
                    'X-ChangeHub',
                    style: TextStyle(
                      color: midnight,
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1,
                    ),
                  ),
                  SizedBox(height: 24),
                  SizedBox(
                    width: 100,
                    child: LinearProgressIndicator(
                      color: midnight,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
