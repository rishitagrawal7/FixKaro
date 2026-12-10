import 'package:flutter/material.dart';
import 'admin_services_catalog_view.dart';

class AdminServiceManagementScreen extends StatelessWidget {
  const AdminServiceManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Service Management'),
      ),
      body: const AdminServicesCatalogView(),
    );
  }
}
