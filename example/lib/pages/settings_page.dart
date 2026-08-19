import 'package:flutter/material.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    const payload = {'user_id': '12', 'locale': 'ar'};
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const ListTile(
              title: Text('Notifications'),
              subtitle: Text('Manage push alerts')),
          const ListTile(title: Text('Dark mode')),
          ListTile(
            title: const Text('Language'),
            subtitle: Text('Current: ${payload['locale']}'),
          ),
          const ListTile(title: Text('Log out')),
          Text('version 1.0.0', style: const TextStyle(fontFamily: 'Roboto')),
          const Text('حساب جديد'),
          Text('Deleting your account is permanent. '
              'This cannot be undone.'),
        ],
      ),
    );
  }
}
