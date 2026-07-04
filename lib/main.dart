import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/theme.dart';
import 'services/auth_service.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/welcome_splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Supabase.initialize(
      url: 'https://dveeuswurakkzuzkadlo.supabase.co',
      publishableKey:
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2ZWV1c3d1cmFra3p1emthZGxvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODIzMDQwMTAsImV4cCI6MjA5Nzg4MDAxMH0.ylRxePr_s8QlDui3AiQmHTTukZGtVn6k5iBfkK7cXjI',
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );
  } catch (e) {
    debugPrint('Supabase init error: $e');
  }
  runApp(const TeacherApp());
}

class TeacherApp extends StatelessWidget {
  const TeacherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AuthService()..checkLogin(),
      child: MaterialApp(
        title: 'منصة المنافس التعليمية',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        locale: const Locale('ar'),
        builder: (context, child) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          );
        },
        home: WelcomeSplashScreen(
          nextScreen: Consumer<AuthService>(
            builder: (context, auth, _) {
              if (auth.isLoggedIn) return const DashboardScreen();
              return const LoginScreen();
            },
          ),
        ),
      ),
    );
  }
}
