import 'package:flutter/material.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  static const routeName = '/login';

  @override
  Widget build(BuildContext context) {
    final userName = 'Ahmed';
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in to your account')),
      body: Column(
        key: const ValueKey('login_column'),
        children: [
          Image.asset('assets/images/logo.png'),
          const Text('Welcome back!'),
          Text('Hello $userName, you have 3 new messages'),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Email address',
              hintText: 'name@example.com',
            ),
          ),
          TextField(
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          ElevatedButton(
            onPressed: () {
              debugPrint('login button tapped');
              Navigator.of(context).pushNamed('/home');
            },
            child: const Text('Sign in'),
          ),
          TextButton(
            onPressed: () {},
            child: const Text('Forgot password?'),
          ),
          const Text('Welcome back!'),
        ],
      ),
    );
  }
}
