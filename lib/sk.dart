// SpeakIt Tracker: data and sign-in. A separate app with its own Firebase
// project (not shared with CoordiNet).
//
// Firestore:
//   config/app          firstAdmin (the very first account becomes admin)
//   config/departments  names []
//   users/{uid}         name, email, role, dept, phone, createdMs
//                       students: regNo, classId, className
//                       staff:    classIds []  (classes they mentor)
//   regnos/{regNo}      uid  (one account per register number)
//   classes/{id}        name, dept, mentorUids [], mentorNames []
//   logs/{uid}_{yyyyMMdd}
//                       uid, name, regNo, classId, dept, date (yyyy-MM-dd), dayMs,
//                       done, minutes, score, note, atMs
//   tasks/{yyyyMMdd}    text, by, atMs  (task of the day, optional)

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

const kFirebaseConfigAsset = 'assets/firebase/google-services.json';

Future<FirebaseOptions?> loadFirebaseOptions() async {
  try {
    final json = jsonDecode(await rootBundle.loadString(kFirebaseConfigAsset)) as Map<String, dynamic>;
    final project = json['project_info'] as Map<String, dynamic>;
    final client = (json['client'] as List).cast<Map<String, dynamic>>().first;
    return FirebaseOptions(
      apiKey: (client['api_key'] as List).first['current_key'] as String,
      appId: client['client_info']['mobilesdk_app_id'] as String,
      messagingSenderId: project['project_number'] as String,
      projectId: project['project_id'] as String,
      storageBucket: project['storage_bucket'] as String?,
      authDomain: kIsWeb ? '${project['project_id']}.firebaseapp.com' : null,
    );
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------- Dates

final _dayFmt = DateFormat('yyyy-MM-dd');

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String dateKey(DateTime d) => _dayFmt.format(d); // 2027-01-15
String idKey(DateTime d) => DateFormat('yyyyMMdd').format(d); // 20270115
DateTime parseDateKey(String k) => _dayFmt.parse(k);

/// Days from [from] to [to], both included.
List<DateTime> daysBetween(DateTime from, DateTime to) {
  final out = <DateTime>[];
  for (var d = dayOnly(from); !d.isAfter(dayOnly(to)); d = DateTime(d.year, d.month, d.day + 1)) {
    out.add(d);
  }
  return out;
}

/// Register numbers: upper case, no spaces. Also safe as a document id.
String normalizeRegNo(String s) => s.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '').replaceAll('/', '-');

// ---------------------------------------------------------------- Models

/// Who is signed in.
///   student   - updates their own progress
///   staff     - mentor: sees the classes the admin / HOD gave them
///   hod       - sees and manages every class of their department
///   principal - sees everything, sets the task of the day
///   admin     - sees and manages everything (users, departments, classes)
class SkUser {
  final String uid, email, name, role;
  final String dept, phone;
  final String regNo, classId, className; // students
  final List<String> classIds; // staff (mentor)

  const SkUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.dept = '',
    this.regNo = '',
    this.classId = '',
    this.className = '',
    this.phone = '',
    this.classIds = const [],
  });

  bool get isStudent => role == 'student';
  bool get isStaff => !isStudent;
  bool get isAdmin => role == 'admin';
  bool get seesAll => role == 'admin' || role == 'principal';
  bool get isHod => role == 'hod';
  bool get canManageClasses => isAdmin || isHod;
  bool get canSetTask => isAdmin || isHod || role == 'principal';

  String get roleLabel => roleName(role);

  factory SkUser.fromMap(String uid, Map<String, dynamic> m) => SkUser(
        uid: uid,
        email: (m['email'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        role: (m['role'] as String?) ?? 'student',
        dept: (m['dept'] as String?) ?? '',
        regNo: (m['regNo'] as String?) ?? '',
        classId: (m['classId'] as String?) ?? '',
        className: (m['className'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        classIds: [for (final x in (m['classIds'] as List? ?? const [])) '$x'],
      );
}

const kStaffRoles = ['staff', 'hod', 'principal', 'admin'];

String roleName(String role) => switch (role) {
      'student' => 'Student',
      'staff' => 'Staff / Mentor',
      'hod' => 'HOD',
      'principal' => 'Principal',
      'admin' => 'Admin',
      _ => role,
    };

class SkClass {
  final String id, name, dept;
  final List<String> mentorUids, mentorNames;
  const SkClass({required this.id, required this.name, required this.dept, this.mentorUids = const [], this.mentorNames = const []});

  factory SkClass.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return SkClass(
      id: d.id,
      name: (m['name'] as String?) ?? '',
      dept: (m['dept'] as String?) ?? '',
      mentorUids: [for (final x in (m['mentorUids'] as List? ?? const [])) '$x'],
      mentorNames: [for (final x in (m['mentorNames'] as List? ?? const [])) '$x'],
    );
  }

  String get label => dept.isEmpty || name.toUpperCase().contains(dept.toUpperCase()) ? name : '$name ($dept)';
}

/// One student's update for one day.
class DayLog {
  final String uid, name, regNo, classId, dept, date;
  final bool done;
  final int minutes;
  final String score, note;
  final DateTime at;

  const DayLog({
    required this.uid,
    required this.name,
    required this.regNo,
    required this.classId,
    required this.dept,
    required this.date,
    required this.done,
    this.minutes = 0,
    this.score = '',
    this.note = '',
    required this.at,
  });

  String get id => '${uid}_${date.replaceAll('-', '')}';

  Map<String, Object?> toMap() => {
        'uid': uid,
        'name': name,
        'regNo': regNo,
        'classId': classId,
        'dept': dept,
        'date': date,
        'dayMs': parseDateKey(date).millisecondsSinceEpoch,
        'done': done,
        'minutes': minutes,
        'score': score,
        'note': note,
        'atMs': at.millisecondsSinceEpoch,
      };

  factory DayLog.fromMap(Map<String, dynamic> m) => DayLog(
        uid: (m['uid'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        regNo: (m['regNo'] as String?) ?? '',
        classId: (m['classId'] as String?) ?? '',
        dept: (m['dept'] as String?) ?? '',
        date: (m['date'] as String?) ?? '',
        done: m['done'] == true,
        minutes: (m['minutes'] as num?)?.toInt() ?? 0,
        score: (m['score'] as String?) ?? '',
        note: (m['note'] as String?) ?? '',
        at: DateTime.fromMillisecondsSinceEpoch((m['atMs'] as num?)?.toInt() ?? 0),
      );
}

/// Days in a row (ending today or yesterday) with the task done.
int streakOf(Iterable<DayLog> logs, DateTime today) {
  final done = {for (final l in logs) if (l.done) l.date};
  var d = dayOnly(today);
  if (!done.contains(dateKey(d))) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (done.contains(dateKey(d))) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

/// One row of the class report: a student's totals over a period.
class StudentSummary {
  final SkUser student;
  final Map<String, DayLog> byDate;
  final int days;
  const StudentSummary(this.student, this.byDate, this.days);

  int get updated => byDate.length;
  int get completed => byDate.values.where((l) => l.done).length;
  int get minutes => byDate.values.fold(0, (s, l) => s + l.minutes);
  double get percent => days == 0 ? 0 : completed * 100 / days;
}

List<StudentSummary> summarise(List<SkUser> students, List<DayLog> logs, List<DateTime> days) {
  final keys = {for (final d in days) dateKey(d)};
  final byUid = <String, Map<String, DayLog>>{};
  for (final l in logs) {
    if (!keys.contains(l.date)) continue;
    (byUid[l.uid] ??= {})[l.date] = l;
  }
  final out = [for (final s in students) StudentSummary(s, byUid[s.uid] ?? const {}, days.length)];
  out.sort((a, b) => a.student.regNo.compareTo(b.student.regNo));
  return out;
}

// ---------------------------------------------------------------- Data access

class SkDb {
  SkDb._();
  static final SkDb instance = SkDb._();

  FirebaseFirestore get _fs => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;
  CollectionReference<Map<String, dynamic>> get _users => _fs.collection('users');
  CollectionReference<Map<String, dynamic>> get _classes => _fs.collection('classes');
  CollectionReference<Map<String, dynamic>> get _logs => _fs.collection('logs');
  CollectionReference<Map<String, dynamic>> get _tasks => _fs.collection('tasks');
  DocumentReference<Map<String, dynamic>> get _deptDoc => _fs.collection('config').doc('departments');

  SkUser? me;

  Stream<User?> authChanges() => _auth.authStateChanges();

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signUp(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> resetPassword(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> signOut() async {
    me = null;
    await _auth.signOut();
  }

  /// The signed-in person, or null if a new account still needs its details.
  Future<SkUser?> loadMe() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    final d = await _users.doc(u.uid).get();
    return me = d.exists ? SkUser.fromMap(u.uid, d.data()!) : null;
  }

  /// True when nobody has signed up yet (the first account becomes admin).
  Future<bool> isFirstAccount() async {
    try {
      return !(await _fs.collection('config').doc('app').get()).exists;
    } catch (_) {
      return false;
    }
  }

  /// A new student's details. The register number is locked to this account.
  Future<void> registerStudent({
    required String name,
    required String regNo,
    required SkClass cls,
    required String phone,
  }) async {
    final u = _auth.currentUser!;
    final reg = normalizeRegNo(regNo);
    final regRef = _fs.collection('regnos').doc(reg);
    await _fs.runTransaction((tx) async {
      final taken = await tx.get(regRef);
      if (taken.exists && taken.data()?['uid'] != u.uid) {
        throw 'Register number $reg is already used by another account. Ask your mentor.';
      }
      tx.set(regRef, {'uid': u.uid});
      tx.set(_users.doc(u.uid), {
        'name': name.trim(),
        'email': u.email ?? '',
        'role': 'student',
        'regNo': reg,
        'dept': cls.dept,
        'classId': cls.id,
        'className': cls.name,
        'phone': phone.trim(),
        'createdMs': DateTime.now().millisecondsSinceEpoch,
      });
    });
  }

  /// A new staff account (mentor). The very first account becomes admin.
  Future<void> registerStaff({required String name, required String dept, required String phone}) async {
    final u = _auth.currentUser!;
    final cfg = _fs.collection('config').doc('app');
    await _fs.runTransaction((tx) async {
      final first = !(await tx.get(cfg)).exists;
      tx.set(_users.doc(u.uid), {
        'name': name.trim(),
        'email': u.email ?? '',
        'role': first ? 'admin' : 'staff',
        'dept': dept.trim(),
        'phone': phone.trim(),
        'classIds': <String>[],
        'createdMs': DateTime.now().millisecondsSinceEpoch,
      });
      if (first) tx.set(cfg, {'firstAdmin': u.uid});
    });
  }

  // ---- Departments (admin keeps the list)

  Stream<List<String>> departmentsStream() => _deptDoc.snapshots().map((d) {
        final names = {for (final n in (d.data()?['names'] as List? ?? const [])) '$n'.trim()}
          ..removeWhere((n) => n.isEmpty);
        return names.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      });

  Future<List<String>> departments() => departmentsStream().first;

  Future<void> addDepartment(String name) =>
      _deptDoc.set({'names': FieldValue.arrayUnion([name.trim()])}, SetOptions(merge: true));

  Future<void> removeDepartment(String name) =>
      _deptDoc.set({'names': FieldValue.arrayRemove([name])}, SetOptions(merge: true));

  // ---- Staff and roles (admin)

  Stream<List<SkUser>> staffStream() => _users.where('role', whereIn: kStaffRoles).snapshots().map(
        (s) => [for (final d in s.docs) SkUser.fromMap(d.id, d.data())]
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      );

  Future<void> setRoleAndDept(SkUser u, {required String role, required String dept}) =>
      _users.doc(u.uid).update({'role': role, 'dept': dept});

  /// Staff who can be mentors, by name (HOD: their department).
  Future<List<(String uid, String name, String dept)>> staffList() async {
    Query<Map<String, dynamic>> q = _users;
    if (me?.isHod ?? false) q = q.where('dept', isEqualTo: me!.dept);
    final s = await q.get();
    return [
      for (final d in s.docs)
        if (kStaffRoles.contains(d.data()['role']))
          (d.id, (d.data()['name'] as String?) ?? '', (d.data()['dept'] as String?) ?? ''),
    ]..sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));
  }

  Future<void> updateMyPhoneName(String name, String phone) =>
      _users.doc(me!.uid).update({'name': name.trim(), 'phone': phone.trim()});

  // ---- Classes

  /// Classes this person can see: all (admin, principal, students choosing),
  /// their department (HOD), their own (staff / mentor).
  Stream<List<SkClass>> classesStream() {
    final m = me;
    Query<Map<String, dynamic>> q = _classes;
    if (m != null && m.isHod) q = _classes.where('dept', isEqualTo: m.dept);
    return q.snapshots().map((s) {
      var list = s.docs.map(SkClass.fromDoc).toList();
      if (m != null && m.role == 'staff') list = list.where((c) => m.classIds.contains(c.id)).toList();
      list.sort((a, b) => a.label.compareTo(b.label));
      return list;
    });
  }

  Future<List<SkClass>> allClasses() async {
    final s = await _classes.get();
    return s.docs.map(SkClass.fromDoc).toList()..sort((a, b) => a.label.compareTo(b.label));
  }

  Future<void> saveClass({String? id, required String name, required String dept}) async {
    if (id == null) {
      await _classes.add({'name': name.trim(), 'dept': dept.trim(), 'mentorUids': [], 'mentorNames': []});
    } else {
      await _classes.doc(id).update({'name': name.trim(), 'dept': dept.trim()});
    }
  }

  Future<void> deleteClass(SkClass c) async {
    final b = _fs.batch();
    for (final uid in c.mentorUids) {
      b.update(_users.doc(uid), {'classIds': FieldValue.arrayRemove([c.id])});
    }
    b.delete(_classes.doc(c.id));
    await b.commit();
  }

  Future<void> setMentors(SkClass c, List<(String uid, String name)> mentors) async {
    final b = _fs.batch();
    final newUids = {for (final m in mentors) m.$1};
    for (final uid in c.mentorUids.where((u) => !newUids.contains(u))) {
      b.update(_users.doc(uid), {'classIds': FieldValue.arrayRemove([c.id])});
    }
    for (final uid in newUids) {
      b.update(_users.doc(uid), {'classIds': FieldValue.arrayUnion([c.id])});
    }
    b.update(_classes.doc(c.id), {
      'mentorUids': [for (final m in mentors) m.$1],
      'mentorNames': [for (final m in mentors) m.$2],
    });
    await b.commit();
  }

  // ---- Students

  Query<Map<String, dynamic>> _scopedToClass(Query<Map<String, dynamic>> q, String classId) {
    q = q.where('classId', isEqualTo: classId);
    final m = me;
    // HOD: the rules allow only their department, so say so in the query.
    if (m != null && m.isHod) q = q.where('dept', isEqualTo: m.dept);
    return q;
  }

  Future<List<SkUser>> studentsOf(String classId) async {
    final s = await _scopedToClass(_users, classId).get();
    return [
      for (final d in s.docs)
        if (d.data()['role'] == 'student') SkUser.fromMap(d.id, d.data()),
    ]..sort((a, b) => a.regNo.compareTo(b.regNo));
  }

  // ---- Daily logs

  Future<void> saveLog(DayLog l) =>
      _logs.doc(l.id).set(l.toMap()).timeout(const Duration(seconds: 10), onTimeout: () {});

  Stream<List<DayLog>> myLogsStream() => _logs
      .where('uid', isEqualTo: me!.uid)
      .snapshots()
      .map((s) => [for (final d in s.docs) DayLog.fromMap(d.data())]..sort((a, b) => b.date.compareTo(a.date)));

  Stream<List<DayLog>> classDayStream(String classId, DateTime day) =>
      _scopedToClass(_logs, classId).where('date', isEqualTo: dateKey(day)).snapshots().map(
            (s) => [for (final d in s.docs) DayLog.fromMap(d.data())],
          );

  /// All updates of a class over some days (one small query per day).
  Future<List<DayLog>> classLogs(String classId, List<DateTime> days) async {
    final parts = await Future.wait([
      for (final d in days) _scopedToClass(_logs, classId).where('date', isEqualTo: dateKey(d)).get(),
    ]);
    return [for (final s in parts) for (final d in s.docs) DayLog.fromMap(d.data())];
  }

  /// One student's updates (staff view).
  Future<List<DayLog>> logsOf(SkUser s) async {
    final r = await _scopedToClass(_logs, s.classId).where('uid', isEqualTo: s.uid).get();
    return [for (final d in r.docs) DayLog.fromMap(d.data())]..sort((a, b) => b.date.compareTo(a.date));
  }

  // ---- Task of the day

  Stream<String> taskStream(DateTime day) =>
      _tasks.doc(idKey(day)).snapshots().map((d) => (d.data()?['text'] as String?) ?? '');

  Future<void> setTask(DateTime day, String text) => text.trim().isEmpty
      ? _tasks.doc(idKey(day)).delete()
      : _tasks.doc(idKey(day)).set({'text': text.trim(), 'by': me?.name ?? '', 'atMs': DateTime.now().millisecondsSinceEpoch});
}
