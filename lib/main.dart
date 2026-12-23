import 'screens/growth/events.dart';
import 'services/growth.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'services/diagnostics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'config/theme.dart';
import 'config/emulator_config.dart';
import 'providers/auth_provider.dart' as app_auth;
import 'screens/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/home/home_screen.dart';
import 'firebase_options.dart';

final _nav = GlobalKey<NavigatorState>();
const _eventChannel = MethodChannel('xchangehub/events');
void _receiveEvent(String? raw) {
  if (raw == null || eventParam(Uri.parse(eventLink(raw))) == null) return;
  final c = _nav.currentContext;
  if (c != null &&
      FirebaseAuth.instance.currentUser != null &&
      c.read<app_auth.AuthProvider>().isAuthenticated) {
    _nav.currentState!.push(MaterialPageRoute(builder: (_) => Events(id: raw)));
  } else {
    invitation = raw;
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) invitation = eventParam(Uri.base);
  runApp(const StartupGate(initialize: initializeServices, child: MyApp()));
}

Future<void> initializeServices() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Connect to Firebase Emulators if USE_EMULATOR=true flag is provided
  connectToEmulatorsIfEnabled();

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    _eventChannel.setMethodCallHandler((call) async {
      if (call.method == 'invitation') _receiveEvent(call.arguments as String?);
    });
    try {
      _receiveEvent(await _eventChannel.invokeMethod<String>('invitation'));
    } on PlatformException {
    } on MissingPluginException {}
  }
  // Note: Firebase Auth persistence is ALREADY enabled by default on Android/iOS
  // No additional setup needed - user will stay logged in!
}

void startOptionalServices() {
  unawaited(Diagnostics.install());
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (user == null || user.isAnonymous) return;
      try {
        final status = await Permission.notification.request();
        if (status.isGranted)
          await const MethodChannel('xchangehub/push').invokeMethod('sync');
      } on PlatformException {
        /* Permissions are optional. */
      }
    });
  }
}

class StartupGate extends StatefulWidget {
  final Future<void> Function() initialize;
  final Widget child;
  final VoidCallback onReady;
  const StartupGate({
    super.key,
    required this.initialize,
    required this.child,
    this.onReady = startOptionalServices,
  });
  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  late Future<void> pending;
  @override
  void initState() {
    super.initState();
    pending = start();
  }

  Future<void> start() async {
    await Future.sync(widget.initialize).timeout(const Duration(seconds: 12));
    if (mounted)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onReady();
      });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: pending,
    builder: (context, snapshot) {
      final done = snapshot.connectionState == ConnectionState.done;
      if (done && !snapshot.hasError) return widget.child;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'XChangeHub',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (!done)
                      const CircularProgressIndicator()
                    else ...[
                      const Text(
                        'Couldn’t start XChangeHub. Try again or check for an app update.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => setState(() {
                          pending = start();
                        }),
                        child: const Text('Try again'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => app_auth.AuthProvider()),
        ChangeNotifierProvider(create: (_) => Growth(false)),
      ],
      child: MaterialApp(
        title: 'XChangeHub',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        navigatorKey: _nav,
        home: const SplashScreen(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/register': (context) => const RegisterScreen(),
          '/home': (context) => const HomeScreen(),
        },
      ),
    );
  }
}
