import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../csv.dart';
import '../sk.dart';
import 'classes_screen.dart';
import 'ui.dart';

/// Mentor / HOD / admin: one class, one day. Who updated, who completed, who
/// did not update (defaulters). Share the defaulter list, download reports.
class StaffHome extends StatefulWidget {
  final SkUser me;
  const StaffHome({super.key, required this.me});

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  late final Stream<List<SkClass>> _classesStream = SkDb.instance.classesStream();
  SkClass? _class;
  DateTime _day = dayOnly(DateTime.now());
  Future<List<SkUser>>? _students;
  String _studentsFor = '';
  String _show = 'missing'; // missing | done | notdone | all
  Stream<List<DayLog>>? _dayStream;
  String _dayKey = '';

  Stream<List<DayLog>> _dayLogs(SkClass c) {
    final k = '${c.id}|${dateKey(_day)}';
    if (k != _dayKey || _dayStream == null) {
      _dayKey = k;
      _dayStream = SkDb.instance.classDayStream(c.id, _day);
    }
    return _dayStream!;
  }

  static final _nice = DateFormat('EEE, d MMM yyyy');

  void _pickClass(SkClass c) {
    setState(() {
      _class = c;
      _studentsFor = '';
    });
  }

  Future<List<SkUser>> _studentsOf(SkClass c) {
    if (_studentsFor != c.id || _students == null) {
      _studentsFor = c.id;
      _students = SkDb.instance.studentsOf(c.id);
    }
    return _students!;
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2025),
      lastDate: dayOnly(DateTime.now()),
    );
    if (d != null) setState(() => _day = dayOnly(d));
  }

  void _shareDefaulters(SkClass c, List<SkUser> missing) {
    final lines = [
      'SpeakIt – not updated on ${_nice.format(_day)}',
      c.label,
      '',
      for (var i = 0; i < missing.length; i++) '${i + 1}. ${missing[i].regNo} ${missing[i].name}',
      '',
      'Please update your progress in SpeakIt Tracker today.',
    ];
    shareText(lines.join('\n'));
  }

  /// Excel report for a period: one row per student, one column per day.
  Future<void> _report(SkClass c, List<SkUser> students) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: dayOnly(DateTime.now()),
      initialDateRange: DateTimeRange(start: _day.subtract(const Duration(days: 6)), end: _day),
      helpText: 'Report period',
    );
    if (range == null || !mounted) return;
    final days = daysBetween(range.start, range.end);
    if (days.length > 62) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose up to 2 months at a time.')));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Preparing the report…')));
    try {
      final logs = await SkDb.instance.classLogs(c.id, days);
      final rows = summarise(students, logs, days);
      final dd = DateFormat('dd.MM');
      final tag = '${DateFormat('ddMMMyy').format(range.start)}-${DateFormat('ddMMMyy').format(range.end)}';
      await exportCsv('SpeakIt_${c.name}_$tag.csv', [
        ['SpeakIt progress', c.label, '${_nice.format(range.start)} to ${_nice.format(range.end)}'],
        [],
        ['S.No', 'Register No.', 'Name', 'Days updated', 'Days completed', 'Completion %', 'Total minutes',
            for (final d in days) dd.format(d)],
        for (var i = 0; i < rows.length; i++)
          [
            i + 1,
            rows[i].student.regNo,
            rows[i].student.name,
            rows[i].updated,
            rows[i].completed,
            rows[i].percent.toStringAsFixed(0),
            rows[i].minutes,
            for (final d in days)
              () {
                final l = rows[i].byDate[dateKey(d)];
                return l == null ? 'X' : (l.done ? '${l.minutes}' : 'NC');
              }(),
          ],
        [],
        ['Key: number = minutes practised (completed); NC = updated but not completed; X = no update'],
      ]);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not make the report: $e')));
    }
  }

  void _openStudent(SkUser s) => Navigator.push(context, MaterialPageRoute(builder: (_) => StudentDetail(student: s)));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SkClass>>(
      stream: _classesStream,
      builder: (context, cs) {
        if (cs.hasError) return Center(child: Text('Could not load classes: ${cs.error}'));
        if (!cs.hasData) return const Center(child: CircularProgressIndicator());
        final classes = cs.data!;
        if (classes.isEmpty) {
          return ListView(padding: const EdgeInsets.all(16), children: [
            Banner2(
              icon: Icons.class_,
              text: widget.me.canManageClasses
                  ? 'No classes yet. Add your classes and choose a mentor for each. Students then pick their class when they sign up.'
                  : 'No class is assigned to you yet. Ask your HOD or the admin to make you the mentor of a class.',
            ),
            if (widget.me.canManageClasses)
              FilledButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ClassesScreen(me: widget.me))),
                icon: const Icon(Icons.add),
                label: const Text('Add classes'),
              ),
          ]);
        }
        final cls = classes.firstWhere((c) => c.id == _class?.id, orElse: () => classes.first);
        return FutureBuilder<List<SkUser>>(
          future: _studentsOf(cls),
          builder: (context, ss) => StreamBuilder<List<DayLog>>(
            stream: _dayLogs(cls),
            builder: (context, ls) {
              final students = ss.data ?? const <SkUser>[];
              final logs = {for (final l in ls.data ?? const <DayLog>[]) l.uid: l};
              final missing = [for (final s in students) if (!logs.containsKey(s.uid)) s];
              final done = [for (final s in students) if (logs[s.uid]?.done ?? false) s];
              final notDone = [for (final s in students) if (logs.containsKey(s.uid) && !logs[s.uid]!.done) s];
              final shown = switch (_show) {
                'missing' => missing,
                'done' => done,
                'notdone' => notDone,
                _ => students,
              };
              final pct = students.isEmpty ? 0.0 : done.length * 100 / students.length;
              return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
                Banner2(
                  icon: Icons.groups,
                  text: '${cls.label} • ${_nice.format(_day)}'
                      '${cls.mentorNames.isEmpty ? '' : '\nMentor: ${cls.mentorNames.join(', ')}'}',
                  figures: [
                    ('${students.length}', 'students', kBrand),
                    ('${done.length}', 'completed', kDone),
                    ('${missing.length}', 'not updated', kMissed),
                    (percentText(pct), 'done', kBrand2),
                  ],
                ),
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: cls.id,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Class', isDense: true),
                      items: [for (final c in classes) DropdownMenuItem(value: c.id, child: Text(c.label))],
                      onChanged: (v) => _pickClass(classes.firstWhere((c) => c.id == v)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: Text(DateFormat('d MMM').format(_day)),
                  ),
                ]),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final (id, label) in [
                      ('missing', 'Not updated (${missing.length})'),
                      ('done', 'Completed (${done.length})'),
                      ('notdone', 'Not completed (${notDone.length})'),
                      ('all', 'All (${students.length})'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(label: Text(label), selected: _show == id, onSelected: (_) => setState(() => _show = id)),
                      ),
                  ]),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  if (missing.isNotEmpty)
                    FilledButton.tonalIcon(
                      onPressed: () => _shareDefaulters(cls, missing),
                      icon: const Icon(Icons.share, size: 18),
                      label: const Text('Share not-updated list'),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: students.isEmpty ? null : () => _report(cls, students),
                    icon: Icon(kIsWeb ? Icons.download : Icons.table_view, size: 18),
                    label: const Text('Excel report'),
                  ),
                ]),
                const SizedBox(height: 8),
                if (ss.connectionState != ConnectionState.done)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                if (ss.hasError) Text('Could not load students: ${ss.error}'),
                if (ss.connectionState == ConnectionState.done && students.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No students in this class yet. Students choose this class when they create their account.'),
                  ),
                for (final s in shown)
                  () {
                    final l = logs[s.uid];
                    final c = l == null ? kMissed : (l.done ? kDone : kPartial);
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      child: ListTile(
                        onTap: () => _openStudent(s),
                        leading: CircleAvatar(
                          backgroundColor: c.withValues(alpha: 0.15),
                          child: Icon(l == null ? Icons.close : (l.done ? Icons.check : Icons.remove), color: c),
                        ),
                        title: Text(s.name),
                        subtitle: Text([
                          s.regNo,
                          if (l == null) 'No update',
                          if (l != null && l.done) '${l.minutes} min',
                          if (l != null && !l.done) 'Not completed',
                          if (l != null && l.score.isNotEmpty) 'Score ${l.score}',
                          if (l != null && l.note.isNotEmpty) l.note,
                        ].join(' • '), maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: l == null ? null : Text(DateFormat('h:mm a').format(l.at), style: const TextStyle(fontSize: 12)),
                      ),
                    );
                  }(),
              ]);
            },
          ),
        );
      },
    );
  }
}

/// One student's last 60 days (staff view).
class StudentDetail extends StatelessWidget {
  final SkUser student;
  const StudentDetail({super.key, required this.student});

  @override
  Widget build(BuildContext context) {
    final today = dayOnly(DateTime.now());
    return Scaffold(
      appBar: brandAppBar(student.name),
      body: FutureBuilder<List<DayLog>>(
        future: SkDb.instance.logsOf(student),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final byDate = {for (final l in snap.data!) l.date: l};
          final days = daysBetween(today.subtract(const Duration(days: 59)), today).reversed.toList();
          final last30 = days.take(30);
          final done30 = last30.where((d) => byDate[dateKey(d)]?.done ?? false).length;
          final mins = last30.fold<int>(0, (s, d) => s + (byDate[dateKey(d)]?.minutes ?? 0));
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            Banner2(
              icon: Icons.person,
              text: '${student.regNo} • ${student.className}${student.phone.isEmpty ? '' : '\nPhone: ${student.phone}'}',
              figures: [
                ('${streakOf(snap.data!, today)}', 'day streak', kBrand2),
                ('$done30/30', 'days done', kDone),
                ('$mins', 'minutes (30 days)', kBrand),
              ],
            ),
            for (final d in days)
              () {
                final l = byDate[dateKey(d)];
                final c = l == null ? kMissed : (l.done ? kDone : kPartial);
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(l == null ? Icons.close : (l.done ? Icons.check_circle : Icons.remove_circle), color: c),
                  title: Text(DateFormat('EEE, d MMM').format(d)),
                  subtitle: Text(l == null
                      ? 'No update'
                      : [
                          l.done ? 'Completed' : 'Not completed',
                          if (l.minutes > 0) '${l.minutes} min',
                          if (l.score.isNotEmpty) 'Score ${l.score}',
                          if (l.note.isNotEmpty) l.note,
                        ].join(' • ')),
                );
              }(),
          ]);
        },
      ),
    );
  }
}
