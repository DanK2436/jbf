import 'package:flutter/material.dart';
import 'config/app_config.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';
import 'theme/app_layout.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final authService = AuthService();

  runApp(JbfMembreApp(
    authService: authService,
    initialScreen: SplashScreen(authService: authService),
  ));
}

class JbfMembreApp extends StatelessWidget {
  final AuthService authService;
  final Widget initialScreen;

  const JbfMembreApp({
    super.key,
    required this.authService,
    required this.initialScreen,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      builder: (context, child) {
        return MediaQuery(
          data: AppLayout.clampText(MediaQuery.of(context)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: initialScreen,
    );
  }
}
