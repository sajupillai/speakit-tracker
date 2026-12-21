import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../reminder.dart';
import '../sk.dart';
import 'ui.dart';

/// Student: today's task, today's update (or yesterday's, if missed), streak
/// and the last 30 days.
class StudentHome extends StatefulWidget {
  final SkUser me;
  const StudentHome({super.key, required this.me});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  late final Stream<List<DayLog>> _logs = SkDb.instance.myLogsStream();
  DateTime _day = dayOnly(DateTime.now()); // today or yesterday
  late Stream<String> _task = SkDb.instance.taskStream(_day);

  final _minutes = TextEditingController();
  final _score = TextEditingController();
  final _note = TextEditingController();
  bool _done = true;
  String _loadedFor = '';
  bool _saving = false;

  static final _nice = DateFormat('EEE, d MMM');

  /// Puts the saved update (if any) into the form, after this frame.
  void _fill(DayLog? l) {
    final key = '${dateKey(_day)}|${l?.at.millisecondsSinceEpoch ?? 0}';
    if (key == _loadedFor) return;
    _loadedFor = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _done = l?.done ?? true;
        _minutes.text = l == null || l.minutes == 0 ? '' : '${l.minutes}';
        _score.text = l?.score ?? '';
        _note.text = l?.note ?? '';
      });
    });
  }

  void _pickDay(DateTime d) {
    setState(() {
      _day = d;
      _task = SkDb.instance.taskStream(d);
      _loadedFor = '';
    });
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final mins = int.tryParse(_minutes.text.trim()) ?? 0;
    if (_done && mins <= 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Enter how many minutes you practised.')));
      return;
    }
    setState(() => _saving = true);
    final me = widget.me;
    try {
      await SkDb.instance.saveLog(DayLog(
        uid: me.uid,
        name: me.name,
        regNo: me.regNo,
        classId: me.classId,
        dept: me.dept,
        date: dateKey(_day),
        done: _done,
        minutes: mins,
        score: _score.text.trim(),
        note: _note.text.trim(),
        at: DateTime.now(),
      ));
      messenger.showSnackBar(SnackBar(content: Text('Saved for ${_nice.format(_day)}. Well done!')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final today = dayOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    return StreamBuilder<List<DayLog>>(
      stream: _logs,
      builder: (context, snap) {
        final logs = snap.data ?? const <DayLog>[];
        final byDate = {for (final l in logs) l.date: l};
        if (snap.hasData) DailyReminder.instance.sync(byDate.keys.toSet());
        _fill(byDate[dateKey(_day)]);
        final last30 = daysBetween(today.subtract(const Duration(days: 29)), today);
        final done30 = last30.where((d) => byDate[dateKey(d)]?.done ?? false).length;
        final mins30 = last30.fold<int>(0, (s, d) => s + (byDate[dateKey(d)]?.minutes ?? 0));
        final streak = streakOf(logs, today);
        final saved = byDate[dateKey(_day)];
        return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          Banner2(
            icon: Icons.record_voice_over,
            text: 'Hi ${me.name.split(' ').first}! ${me.className} • ${me.regNo}',
            figures: [
              ('$streak', streak == 1 ? 'day streak' : 'days streak', kBrand2),
              ('$done30/30', 'days done', kDone),
              ('$mins30', 'minutes (30 days)', kBrand),
            ],
          ),
          StreamBuilder<String>(
            stream: _task,
            builder: (context, t) => (t.data ?? '').isEmpty
                ? const SizedBox.shrink()
                : Card(
                    color: kBrand2.withValues(alpha: 0.10),
                    child: ListTile(
                      leading: const Icon(Icons.flag, color: kBrand2),
                      title: Text('Task for ${_nice.format(_day)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(t.data!),
                    ),
                  ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.edit_calendar, color: kBrand),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Update progress', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                  if (saved != null) const Icon(Icons.cloud_done, color: kDone),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  ChoiceChip(label: Text('Today (${DateFormat('d MMM').format(today)})'), selected: _day == today, onSelected: (_) => _pickDay(today)),
                  ChoiceChip(
                      label: Text('Yesterday${byDate.containsKey(dateKey(yesterday)) ? '' : ' • missed'}'),
                      selected: _day == yesterday,
                      onSelected: (_) => _pickDay(yesterday)),
                ]),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _done,
                  onChanged: (v) => setState(() => _done = v),
                  title: Text(_done ? 'I completed today\'s SpeakIt practice' : 'Not completed'),
                  subtitle: Text(_done ? 'Great! Add the minutes below.' : 'Say why in the note (e.g. sick, no internet).'),
                ),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _minutes,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Minutes practised', prefixIcon: Icon(Icons.timer_outlined)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _score,
                      decoration: const InputDecoration(labelText: 'Level / score', prefixIcon: Icon(Icons.emoji_events_outlined)),
                    ),
                  ),
                ]),
                TextField(
                  controller: _note,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Note (what you practised)', prefixIcon: Icon(Icons.notes)),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: kBrand),
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check),
                  label: Text(saved == null ? 'Save' : 'Update'),
                ),
                if (saved != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Saved at ${DateFormat('d MMM, h:mm a').format(saved.at)}',
                        style: const TextStyle(fontSize: 12)),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Last 30 days', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _MonthStrip(days: last30, byDate: byDate),
          const SizedBox(height: 8),
          for (final d in last30.reversed)
            if (byDate[dateKey(d)] != null || d != today)
              _HistoryTile(day: d, log: byDate[dateKey(d)]),
        ]);
      },
    );
  }
}

class _MonthStrip extends StatelessWidget {
  final List<DateTime> days;
  final Map<String, DayLog> byDate;
  const _MonthStrip({required this.days, required this.byDate});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 5, runSpacing: 5, children: [
        for (final d in days)
          () {
            final l = byDate[dateKey(d)];
            final c = l == null ? Colors.grey.shade300 : (l.done ? kDone : kPartial);
            return Tooltip(
              message: '${DateFormat('d MMM').format(d)}: ${l == null ? 'no update' : (l.done ? '${l.minutes} min' : 'not completed')}',
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
                child: Text('${d.day}', style: TextStyle(fontSize: 11, color: l == null ? Colors.black54 : Colors.white)),
              ),
            );
          }(),
      ]);
}

class _HistoryTile extends StatelessWidget {
  final DateTime day;
  final DayLog? log;
  const _HistoryTile({required this.day, required this.log});

  @override
  Widget build(BuildContext context) {
    final l = log;
    final c = l == null ? kMissed : (l.done ? kDone : kPartial);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: c.withValues(alpha: 0.15),
        child: Icon(l == null ? Icons.close : (l.done ? Icons.check : Icons.remove), color: c, size: 20),
      ),
      title: Text(DateFormat('EEE, d MMM').format(day)),
      subtitle: Text(l == null
          ? 'No update'
          : [
              l.done ? 'Completed' : 'Not completed',
              if (l.minutes > 0) '${l.minutes} min',
              if (l.score.isNotEmpty) 'Score ${l.score}',
              if (l.note.isNotEmpty) l.note,
            ].join(' • ')),
    );
  }
}
