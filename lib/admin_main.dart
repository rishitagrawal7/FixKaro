import 'package:flutter/material.dart';
import 'core/theme/fixkaro_theme.dart';
import 'features/admin/presentation/admin_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FixKaro Operations Console',
      theme: FixKaroTheme.lightTheme,
      home: const AdminShell(),
    ),
  );
}
