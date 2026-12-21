import 'package:flutter/material.dart';

import '../sk.dart';
import 'ui.dart';

/// Admin / HOD: classes and their mentors.
class ClassesScreen extends StatefulWidget {
  final SkUser me;
  const ClassesScreen({super.key, required this.me});

  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  late final Stream<List<SkClass>> _stream = SkDb.instance.classesStream();

  Future<void> _edit([SkClass? c]) async {
    final name = TextEditingController(text: c?.name ?? '');
    final hod = widget.me.isHod;
    if (hod && widget.me.dept.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Your department is not set. Ask the admin to set it in Users and roles.')));
      return;
    }
    final depts = hod ? [widget.me.dept] : await SkDb.instance.departments();
    if (!mounted) return;
    String? dept = c?.dept ?? (hod ? widget.me.dept : null);
    if (dept != null && !depts.contains(dept)) depts.add(dept);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(c == null ? 'Add class' : 'Edit class'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Class name', hintText: 'e.g. II ECE A'),
            ),
            DropdownButtonFormField<String>(
              initialValue: dept,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Department'),
              items: [for (final d in depts) DropdownMenuItem(value: d, child: Text(d))],
              onChanged: hod ? null : (v) => setD(() => dept = v),
            ),
            if (depts.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No departments yet. Add them in Users and roles → Departments.', style: TextStyle(fontSize: 12)),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty || (dept ?? '').trim().isEmpty) return;
    try {
      await SkDb.instance.saveClass(id: c?.id, name: name.text, dept: dept!);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Future<void> _mentors(SkClass c) async {
    final messenger = ScaffoldMessenger.of(context);
    List<(String, String, String)> staff;
    try {
      staff = await SkDb.instance.staffList();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not load staff: $e')));
      return;
    }
    if (!mounted) return;
    final chosen = {...c.mentorUids};
    var filter = c.dept;
    final search = TextEditingController(text: filter);
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final f = filter.trim().toLowerCase();
          final list = [
            for (final s in staff)
              if (f.isEmpty || s.$2.toLowerCase().contains(f) || s.$3.toLowerCase().contains(f) || chosen.contains(s.$1)) s
          ];
          return AlertDialog(
            title: Text('Mentors of ${c.name}'),
            content: SizedBox(
              width: 420,
              height: 420,
              child: Column(children: [
                TextField(
                  controller: search,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Search name or department'),
                  onChanged: (v) => setD(() => filter = v),
                ),
                Expanded(
                  child: ListView(children: [
                    for (final s in list)
                      CheckboxListTile(
                        dense: true,
                        value: chosen.contains(s.$1),
                        title: Text(s.$2.isEmpty ? '(no name)' : s.$2),
                        subtitle: s.$3.isEmpty ? null : Text(s.$3),
                        onChanged: (v) => setD(() => v == true ? chosen.add(s.$1) : chosen.remove(s.$1)),
                      ),
                  ]),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, chosen), child: const Text('Save')),
            ],
          );
        },
      ),
    );
    if (picked == null) return;
    try {
      await SkDb.instance.setMentors(c, [
        for (final s in staff)
          if (picked.contains(s.$1)) (s.$1, s.$2),
      ]);
      messenger.showSnackBar(const SnackBar(content: Text('Mentors saved. They see this class after signing in again.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Future<void> _delete(SkClass c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${c.name}?'),
        content: const Text('Students already in this class keep their records, but the class is removed from the list.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await SkDb.instance.deleteClass(c);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: brandAppBar('Classes and mentors'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add class'),
      ),
      body: StreamBuilder<List<SkClass>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 90), children: [
            const Banner2(
              icon: Icons.class_,
              text: 'Add each class (e.g. II ECE A) and tick its mentor(s). Students choose their class when they sign up; '
                  'mentors see only their classes.',
            ),
            for (final c in list)
              Card(
                child: ListTile(
                  leading: const CircleAvatar(backgroundColor: kBrand, child: Icon(Icons.class_, color: Colors.white)),
                  title: Text(c.label),
                  subtitle: Text(c.mentorNames.isEmpty ? 'No mentor yet – tap to choose' : 'Mentor: ${c.mentorNames.join(', ')}'),
                  onTap: () => _mentors(c),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) => v == 'edit' ? _edit(c) : (v == 'mentors' ? _mentors(c) : _delete(c)),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'mentors', child: Text('Choose mentors')),
                      PopupMenuItem(value: 'edit', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// Admin / HOD / principal: the task of the day shown to every student.
Future<void> editTaskOfDay(BuildContext context, DateTime day) async {
  final current = await SkDb.instance.taskStream(day).first;
  if (!context.mounted) return;
  final c = TextEditingController(text: current);
  final v = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Task for today'),
      content: TextField(
        controller: c,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'e.g. Complete Unit 3 – Introducing yourself, and record 2 speaking exercises',
          helperText: 'Shown to all students today. Leave empty to remove.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
      ],
    ),
  );
  if (v == null) return;
  await SkDb.instance.setTask(day, v);
}
