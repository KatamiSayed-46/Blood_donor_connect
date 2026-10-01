import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/session.dart';
import 'core/ui.dart';
import 'features/auth/auth_screens.dart';
import 'features/home/home_shell.dart';

void main() {
  runApp(ChangeNotifierProvider(create: (_) => Session()..init(), child: const BloodDonorApp()));
}

class BloodDonorApp extends StatelessWidget {
  const BloodDonorApp({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    return MaterialApp(
      title: 'Blood Donor Connect',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: !s.ready
          ? const Scaffold(body: Center(child: Icon(Icons.bloodtype, size: 80, color: brand)))
          : s.loggedIn
              ? const HomeShell()
              : const LoginScreen(),
    );
  }
}
