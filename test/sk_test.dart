import 'package:flutter_test/flutter_test.dart';
import 'package:speakit_tracker/sk.dart';

DayLog log(String uid, String date, {bool done = true, int minutes = 20}) => DayLog(
      uid: uid,
      name: uid,
      regNo: uid,
      classId: 'c1',
      dept: 'ECE',
      date: date,
      done: done,
      minutes: minutes,
      at: DateTime(2027, 1, 1),
    );

void main() {
  test('dates and keys', () {
    expect(dateKey(DateTime(2027, 1, 5, 18)), '2027-01-05');
    expect(idKey(DateTime(2027, 1, 5)), '20270105');
    expect(daysBetween(DateTime(2027, 1, 30), DateTime(2027, 2, 2)).map(dateKey),
        ['2027-01-30', '2027-01-31', '2027-02-01', '2027-02-02']);
    expect(log('u1', '2027-01-05').id, 'u1_20270105');
    expect(log('u1', '2027-01-05').toMap()['dayMs'], DateTime(2027, 1, 5).millisecondsSinceEpoch);
  });

  test('register numbers', () {
    expect(normalizeRegNo(' 7115 23106001 '), '711523106001');
    expect(normalizeRegNo('kit/ece/12'), 'KIT-ECE-12');
  });

  test('roles', () {
    expect(roleName('staff'), 'Staff / Mentor');
    const hod = SkUser(uid: 'h', email: '', name: 'H', role: 'hod', dept: 'ECE');
    expect(hod.canManageClasses, isTrue);
    expect(hod.seesAll, isFalse);
    const p = SkUser(uid: 'p', email: '', name: 'P', role: 'principal');
    expect(p.seesAll, isTrue);
    expect(p.canManageClasses, isFalse);
    expect(SkUser.fromMap('x', {'role': 'staff', 'classIds': ['c1']}).classIds, ['c1']);
  });

  test('streak counts days done in a row', () {
    final today = DateTime(2027, 1, 10, 9);
    final logs = [log('u', '2027-01-09'), log('u', '2027-01-08'), log('u', '2027-01-07', done: false), log('u', '2027-01-06')];
    expect(streakOf(logs, today), 2); // today not yet updated: counts from yesterday
    expect(streakOf([...logs, log('u', '2027-01-10')], today), 3);
    expect(streakOf(const [], today), 0);
  });

  test('class summary over a period', () {
    const a = SkUser(uid: 'a', email: '', name: 'A', role: 'student', regNo: '002');
    const b = SkUser(uid: 'b', email: '', name: 'B', role: 'student', regNo: '001');
    final days = daysBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 4));
    final logs = [
      log('a', '2027-01-01', minutes: 15),
      log('a', '2027-01-02', minutes: 25),
      log('a', '2027-01-03', done: false, minutes: 0),
      log('a', '2026-12-31'), // outside the period
      log('b', '2027-01-04', minutes: 30),
    ];
    final s = summarise([a, b], logs, days);
    expect(s.map((x) => x.student.regNo), ['001', '002']); // sorted by register number
    final sa = s[1];
    expect(sa.updated, 3);
    expect(sa.completed, 2);
    expect(sa.minutes, 40);
    expect(sa.percent, 50);
    expect(s[0].completed, 1);
  });
}
