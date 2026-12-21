import 'package:flutter/material.dart';

import '../sk.dart';
import 'ui.dart';

/// Admin: departments, and the role and department of every staff member.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late final Stream<List<String>> _depts = SkDb.instance.departmentsStream();
  late final Stream<List<SkUser>> _staff = SkDb.instance.staffStream();

  Future<void> _addDept() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add department'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'e.g. ECE'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    if (v != null && v.isNotEmpty) await SkDb.instance.addDepartment(v);
  }

  Future<void> _editUser(SkUser u, List<String> depts) async {
    var role = u.role;
    String? dept = u.dept.isEmpty ? null : u.dept;
    final list = [...depts, if (dept != null && !depts.contains(dept)) dept];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(u.name),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u.email, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: [for (final r in kStaffRoles) DropdownMenuItem(value: r, child: Text(roleName(r)))],
              onChanged: (v) => setD(() => role = v ?? role),
            ),
            DropdownButtonFormField<String>(
              initialValue: dept,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Department'),
              items: [for (final d in list) DropdownMenuItem(value: d, child: Text(d))],
              onChanged: (v) => setD(() => dept = v),
            ),
            const SizedBox(height: 8),
            const Text('Staff / Mentor: sees the classes given to them.\nHOD: the whole department.\n'
                'Principal: everything. Admin: everything, and manages users.',
                style: TextStyle(fontSize: 12)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (u.uid == SkDb.instance.me?.uid && role != 'admin') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You cannot remove your own admin role.')));
      }
      return;
    }
    if (role == 'hod' && (dept ?? '').isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose the department for an HOD.')));
      }
      return;
    }
    try {
      await SkDb.instance.setRoleAndDept(u, role: role, dept: dept ?? '');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Saved. The change shows after they sign in again.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: brandAppBar('Users and roles'),
      body: StreamBuilder<List<String>>(
        stream: _depts,
        builder: (context, ds) {
          final depts = ds.data ?? const <String>[];
          return StreamBuilder<List<SkUser>>(
            stream: _staff,
            builder: (context, ss) {
              if (ss.hasError) return Center(child: Text('Could not load: ${ss.error}'));
              final staff = ss.data ?? const <SkUser>[];
              return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
                const Banner2(
                  icon: Icons.manage_accounts,
                  text: 'Add your departments, then give each staff member a role and department. '
                      'Students do not appear here; they join a class when they sign up.',
                ),
                Row(children: [
                  const Expanded(child: Text('Departments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  TextButton.icon(onPressed: _addDept, icon: const Icon(Icons.add), label: const Text('Add')),
                ]),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  if (depts.isEmpty) const Text('None yet.'),
                  for (final d in depts)
                    InputChip(
                      label: Text(d),
                      onDeleted: () => SkDb.instance.removeDepartment(d),
                    ),
                ]),
                const SizedBox(height: 16),
                Text('Staff (${staff.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                if (!ss.hasData) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                for (final u in staff)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kBrand.withValues(alpha: 0.12),
                        child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase(), style: const TextStyle(color: kBrand)),
                      ),
                      title: Text(u.name),
                      subtitle: Text([
                        u.roleLabel,
                        if (u.dept.isNotEmpty) u.dept,
                        if (u.role == 'staff') '${u.classIds.length} class${u.classIds.length == 1 ? '' : 'es'}',
                        u.email,
                      ].join(' • ')),
                      trailing: const Icon(Icons.edit),
                      onTap: () => _editUser(u, depts),
                    ),
                  ),
              ]);
            },
          );
        },
      ),
    );
  }
}
