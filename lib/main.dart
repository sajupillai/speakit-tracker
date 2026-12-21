import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'reminder.dart';
import 'screens/classes_screen.dart';
import 'screens/login_screen.dart';
import 'screens/staff_home.dart';
import 'screens/student_home.dart';
import 'screens/ui.dart';
import 'screens/users_screen.dart';
import 'sk.dart';

const kBuild = String.fromEnvironment('BUILD', defaultValue: 'dev');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? problem;
  final options = await loadFirebaseOptions();
  if (options == null) {
    problem = 'Firebase settings missing: google-services.json is not in this build yet.';
  } else {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
    } catch (e) {
      problem = 'Firebase could not start: $e';
    }
  }
  runApp(SpeakItApp(problem: problem));
}

class SpeakItApp extends StatelessWidget {
  final String? problem;
  const SpeakItApp({super.key, this.problem});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SpeakIt Tracker',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: kBrand, useMaterial3: true),
        home: problem == null ? const AuthGate() : Scaffold(body: Center(child: Text(problem!))),
      );
}

/// Signed out → login. Signed in → student or staff home (or the student
/// details form for a new account).
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Future<SkUser?>? _me;
  String _uid = '';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: SkDb.instance.authChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = auth.data;
        if (user == null) {
          _uid = '';
          _me = null;
          return const LoginScreen();
        }
        if (user.uid != _uid || _me == null) {
          _uid = user.uid;
          _me = SkDb.instance.loadMe();
        }
        return FutureBuilder<SkUser?>(
          future: _me,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Could not load your account: ${snap.error}', textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: () => setState(() => _me = null), child: const Text('Try again')),
                      TextButton(onPressed: () => SkDb.instance.signOut(), child: const Text('Sign out')),
                    ]),
                  ),
                ),
              );
            }
            final me = snap.data;
            if (me == null) return StudentSetupScreen(onDone: () => setState(() => _me = null));
            return HomeScreen(me: me);
          },
        );
      },
    );
  }
}

class HomeScreen extends StatelessWidget {
  final SkUser me;
  const HomeScreen({super.key, required this.me});

  Future<void> _signOut() async {
    await DailyReminder.instance.cancelAll();
    await SkDb.instance.signOut();
  }

  void _about(BuildContext context) => showAboutDialog(
        context: context,
        applicationName: 'SpeakIt Tracker',
        applicationVersion: 'build $kBuild',
        applicationIcon: const AppLogo(size: 48),
        children: [
          Text('Signed in as ${me.name} (${me.roleLabel})\n${me.email}'),
          const SizedBox(height: 8),
          const Text('Help desk: sajube82@gmail.com • 9597594167'),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: brandAppBar(me.isStudent ? 'SpeakIt Tracker' : 'SpeakIt • ${me.roleLabel}', actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.account_circle),
          onSelected: (v) {
            switch (v) {
              case 'users':
                Navigator.push(context, MaterialPageRoute(builder: (_) => const UsersScreen()));
              case 'classes':
                Navigator.push(context, MaterialPageRoute(builder: (_) => ClassesScreen(me: me)));
              case 'task':
                editTaskOfDay(context, dayOnly(DateTime.now()));
              case 'about':
                _about(context);
              case 'logout':
                _signOut();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(enabled: false, child: Text('${me.name}\n${me.roleLabel}')),
            if (me.isAdmin)
              const PopupMenuItem(value: 'users', child: ListTile(leading: Icon(Icons.manage_accounts), title: Text('Users and roles'))),
            if (me.canManageClasses)
              const PopupMenuItem(value: 'classes', child: ListTile(leading: Icon(Icons.class_), title: Text('Classes and mentors'))),
            if (me.canSetTask)
              PopupMenuItem(
                  value: 'task',
                  child: ListTile(
                      leading: const Icon(Icons.flag),
                      title: Text('Task for today (${DateFormat('d MMM').format(DateTime.now())})'))),
            const PopupMenuItem(value: 'about', child: ListTile(leading: Icon(Icons.info_outline), title: Text('About / help'))),
            const PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('Sign out'))),
          ],
        ),
      ]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: me.isStudent ? StudentHome(me: me) : StaffHome(me: me),
        ),
      ),
    );
  }
}
