import 'package:flutter/material.dart';
import 'core/design_system/admin_editorial_theme.dart';
import 'core/services/storage_service.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/admin/presentation/admin_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FixKaroStorageService.instance.init();
  await AdminRepository.instance.restoreSession();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FixKaro Operations Console',
      theme: AdminEditorialTheme.darkTheme,
      home: const AdminShell(),
    ),
  );
}
