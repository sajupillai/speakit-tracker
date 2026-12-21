import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../sk.dart';
import 'ui.dart';

String authMessage(Object e) {
  if (e is FirebaseAuthException) {
    return switch (e.code) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Email or password is wrong.',
      'email-already-in-use' => 'This email already has an account. Sign in instead.',
      'weak-password' => 'Use at least 6 characters for the password.',
      'invalid-email' => 'Enter a valid email address.',
      'network-request-failed' => 'No internet connection.',
      'too-many-requests' => 'Too many tries. Wait a few minutes.',
      _ => e.message ?? e.code,
    };
  }
  return '$e';
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _newAccount = false;
  bool _busy = false;
  bool _hide = true;
  String? _error;

  Future<void> _go() async {
    if (_email.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_newAccount) {
        await SkDb.instance.signUp(_email.text, _pass.text);
      } else {
        await SkDb.instance.signIn(_email.text, _pass.text);
      }
    } catch (e) {
      if (mounted) setState(() => _error = authMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Type your email first, then tap "Forgot password".');
      return;
    }
    try {
      await SkDb.instance.resetPassword(_email.text);
      messenger.showSnackBar(const SnackBar(content: Text('Password reset link sent. Check your email (and spam).')));
    } catch (e) {
      setState(() => _error = authMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [kBrand, kBrand2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  const AppLogo(size: 76),
                  const SizedBox(height: 12),
                  const Text('SpeakIt Tracker',
                      style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('Practise every day. Update every day.',
                      style: TextStyle(color: Colors.white70), textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: AutofillGroup(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text(_newAccount ? 'Create an account' : 'Sign in',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                          ),
                          TextField(
                            controller: _pass,
                            obscureText: _hide,
                            autofillHints: [_newAccount ? AutofillHints.newPassword : AutofillHints.password],
                            onSubmitted: (_) => _go(),
                            decoration: InputDecoration(
                              labelText: _newAccount ? 'New password (6+ characters)' : 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _hide ? 'Show password' : 'Hide password',
                                icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                                onPressed: () => setState(() => _hide = !_hide),
                              ),
                            ),
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                            ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _busy ? null : _go,
                            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                            child: _busy
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                : Text(_newAccount ? 'Create account' : 'Sign in'),
                          ),
                          const SizedBox(height: 6),
                          if (!_newAccount)
                            TextButton(onPressed: _forgot, child: const Text('Forgot password')),
                          TextButton(
                            onPressed: () => setState(() {
                              _newAccount = !_newAccount;
                              _error = null;
                            }),
                            child: Text(_newAccount ? 'I already have an account' : 'New here? Create an account'),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// After creating an account: student details (register number, class) or
/// staff details (department). The very first account becomes admin.
class StudentSetupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const StudentSetupScreen({super.key, required this.onDone});

  @override
  State<StudentSetupScreen> createState() => _StudentSetupScreenState();
}

class _StudentSetupScreenState extends State<StudentSetupScreen> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _reg = TextEditingController();
  final _phone = TextEditingController();
  late final Future<(List<SkClass>, List<String>, bool)> _data = () async {
    final first = await SkDb.instance.isFirstAccount();
    final classes = first ? <SkClass>[] : await SkDb.instance.allClasses();
    final depts = first ? <String>[] : await SkDb.instance.departments();
    return (classes, depts, first);
  }();
  bool _staff = false;
  SkClass? _class;
  String? _dept;
  bool _busy = false;
  String? _error;

  Future<void> _save(bool first) async {
    final staff = _staff || first;
    if (!_key.currentState!.validate()) return;
    if (!staff && _class == null) {
      setState(() => _error = 'Choose your class.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (staff) {
        await SkDb.instance.registerStaff(name: _name.text, dept: _dept ?? '', phone: _phone.text);
      } else {
        await SkDb.instance.registerStudent(name: _name.text, regNo: _reg.text, cls: _class!, phone: _phone.text);
      }
      widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: brandAppBar('Your details', actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: () => SkDb.instance.signOut(),
          child: const Text('Sign out'),
        ),
      ]),
      body: FutureBuilder<(List<SkClass>, List<String>, bool)>(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final (classes, depts, first) = snap.data!;
          final staff = _staff || first;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _key,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
                  Banner2(
                    icon: first ? Icons.admin_panel_settings : Icons.school,
                    text: first
                        ? 'You are the first person to sign up, so you will be the admin. You can add departments, classes and roles next.'
                        : 'Enter your details once.',
                  ),
                  if (!first)
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, icon: Icon(Icons.school), label: Text('I am a student')),
                        ButtonSegment(value: true, icon: Icon(Icons.badge), label: Text('I am staff')),
                      ],
                      selected: {_staff},
                      onSelectionChanged: (v) => setState(() {
                        _staff = v.first;
                        _error = null;
                      }),
                    ),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Full name'),
                    validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name' : null,
                  ),
                  if (!staff) ...[
                    if (classes.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No classes have been created yet. Ask your mentor or HOD to add your class, then open the app again.'),
                      ),
                    TextFormField(
                      controller: _reg,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Register number', hintText: 'e.g. 711523106001'),
                      validator: (v) => (v == null || normalizeRegNo(v).length < 3) ? 'Enter your register number' : null,
                    ),
                    DropdownButtonFormField<SkClass>(
                      initialValue: _class,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Class'),
                      items: [for (final c in classes) DropdownMenuItem(value: c, child: Text(c.label))],
                      onChanged: (v) => setState(() => _class = v),
                    ),
                  ],
                  if (staff && !first)
                    DropdownButtonFormField<String>(
                      initialValue: _dept,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Department',
                        helperText: depts.isEmpty ? 'No departments yet; the admin can set yours later.' : null,
                      ),
                      items: [for (final d in depts) DropdownMenuItem(value: d, child: Text(d))],
                      onChanged: (v) => setState(() => _dept = v),
                    ),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile number (optional)'),
                  ),
                  if (staff && !first)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Text('The admin or your HOD will give you your classes (or the HOD / Principal role).',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy || (!staff && classes.isEmpty) ? null : () => _save(first),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Save and continue'),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}
