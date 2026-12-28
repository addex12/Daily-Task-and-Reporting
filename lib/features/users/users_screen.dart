import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audit_service.dart';
import '../../core/enums/user_role.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});
  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  String _search = '';
  String _roleFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];

    final filtered = users.where((u) {
      if (_roleFilter != 'all' && u.role.code != _roleFilter) return false;
      if (_search.isNotEmpty) {
        final hay = '${u.name} ${u.email} ${u.role.code} ${u.department ?? ''} ${u.jobTitle ?? ''}'.toLowerCase();
        if (!hay.contains(_search.toLowerCase())) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Users')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => const _CreateUserSheet(),
        ),
        icon: const Icon(Icons.person_add),
        label: const Text('Add user'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search users...'),
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('All'),
                    selected: _roleFilter == 'all',
                    onSelected: (_) => setState(() => _roleFilter = 'all'),
                  ),
                ),
                for (final r in UserRole.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(r.shortTitle),
                      selected: _roleFilter == r.code,
                      onSelected: (_) => setState(() => _roleFilter = r.code),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('No users match this filter.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final u = filtered[i];
                      final campusName = campuses.where((c) => c.id == u.campusId).map((c) => c.name).firstOrNull ?? u.campusId;
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Text(u.initials)),
                          title: Text(u.displayName),
                          subtitle: Text('${u.email}\n${u.role.displayTitle} • $campusName'),
                          isThreeLine: true,
                          onTap: () => showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => EditUserSheet(user: u),
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'reset') {
                                await FirebaseAuth.instance.sendPasswordResetEmail(email: u.email);
                                await AuditService.log(action: 'update', resource: 'users', resourceId: u.id, targetName: u.displayName, description: 'Sent password reset email to ${u.email}');
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password reset email sent')));
                                }
                              } else if (action == 'toggle') {
                                await FirebaseFirestore.instance.collection('users').doc(u.id).update({'active': !u.active});
                                await AuditService.log(action: 'update', resource: 'users', resourceId: u.id, targetName: u.displayName, description: '${!u.active ? 'Activated' : 'Deactivated'} user');
                              } else if (action == 'delete') {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    title: const Text('Delete profile?'),
                                    content: Text('Delete Firestore profile for ${u.displayName}?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await FirebaseFirestore.instance.collection('users').doc(u.id).delete();
                                  await AuditService.log(action: 'delete', resource: 'users', resourceId: u.id, targetName: u.displayName, description: 'Deleted user profile');
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'reset', child: Text('Send password reset')),
                              PopupMenuItem(value: 'toggle', child: Text(u.active ? 'Deactivate' : 'Activate')),
                              const PopupMenuItem(value: 'delete', child: Text('Delete profile')),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class EditUserSheet extends ConsumerStatefulWidget {
  const EditUserSheet({super.key, required this.user});
  final AppUser user;

  @override
  ConsumerState<EditUserSheet> createState() => _EditUserSheetState();
}

class _EditUserSheetState extends ConsumerState<EditUserSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _department;
  late final TextEditingController _jobTitle;
  late final TextEditingController _employeeId;
  late final TextEditingController _skills;
  late final TextEditingController _bio;
  late String _role;
  late String _campusId;
  late bool _active;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    _name = TextEditingController(text: u.name);
    _phone = TextEditingController(text: u.phone);
    _department = TextEditingController(text: u.department ?? '');
    _jobTitle = TextEditingController(text: u.jobTitle ?? '');
    _employeeId = TextEditingController(text: u.employeeId ?? '');
    _skills = TextEditingController(text: u.skills.join(', '));
    _bio = TextEditingController(text: u.bio ?? '');
    _role = u.role.code;
    _campusId = u.campusId;
    _active = u.active;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _department.dispose();
    _jobTitle.dispose();
    _employeeId.dispose();
    _skills.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final current = ref.read(appUserProvider).value;
    final isSuper = current?.role.isSuperAdmin ?? false;
    setState(() => _saving = true);
    try {
      final skillsList = _skills.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      final updates = <String, dynamic>{
        'name': _name.text.trim(),
        'fullName': _name.text.trim(),
        'phone': _phone.text.trim(),
        'department': _department.text.trim(),
        'jobTitle': _jobTitle.text.trim(),
        'employeeId': _employeeId.text.trim(),
        'skills': skillsList,
        'bio': _bio.text.trim(),
        'campusId': _campusId,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (isSuper) {
        updates['role'] = _role;
        updates['active'] = _active;
      }
      await FirebaseFirestore.instance.collection('users').doc(widget.user.id).set(updates, SetOptions(merge: true));
      final authUser = FirebaseAuth.instance.currentUser;
      if (authUser != null && authUser.uid == widget.user.id) {
        try {
          await authUser.updateDisplayName(_name.text.trim());
        } catch (_) {}
      }
      await AuditService.log(action: 'update', resource: 'users', resourceId: widget.user.id, targetName: _name.text.trim(), description: 'Updated user profile: ${_name.text.trim()}');
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final current = ref.watch(appUserProvider).value;
    final isSuper = current?.role.isSuperAdmin ?? false;

    return Padding(
      padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.viewInsetsOf(context).bottom + 16),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Edit user profile', style: Theme.of(context).textTheme.titleLarge),
              Text(widget.user.email, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
              const SizedBox(height: 8),
              TextFormField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 8),
              TextFormField(controller: _jobTitle, decoration: const InputDecoration(labelText: 'Job title')),
              const SizedBox(height: 8),
              TextFormField(controller: _department, decoration: const InputDecoration(labelText: 'Department')),
              const SizedBox(height: 8),
              TextFormField(controller: _employeeId, decoration: const InputDecoration(labelText: 'Employee / Intern ID')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('campus-$_campusId'),
                initialValue: _campusId.isEmpty ? null : _campusId,
                decoration: const InputDecoration(labelText: 'Campus'),
                items: campuses.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                onChanged: (v) => setState(() => _campusId = v ?? _campusId),
              ),
              if (isSuper) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: ValueKey('role-$_role'),
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: UserRole.values.map((r) => DropdownMenuItem(value: r.code, child: Text(r.displayTitle))).toList(),
                  onChanged: (v) => setState(() => _role = v ?? _role),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Account active'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ],
              const SizedBox(height: 8),
              TextFormField(controller: _skills, decoration: const InputDecoration(labelText: 'Skills / Specialties (comma separated)')),
              const SizedBox(height: 8),
              TextFormField(controller: _bio, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'Bio / Notes')),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateUserSheet extends ConsumerStatefulWidget {
  const _CreateUserSheet();
  @override
  ConsumerState<_CreateUserSheet> createState() => _CreateUserSheetState();
}

class _CreateUserSheetState extends ConsumerState<_CreateUserSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _department = TextEditingController();
  final _jobTitle = TextEditingController();
  String _role = UserRole.user.code;
  String _campusId = '';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    _department.dispose();
    _jobTitle.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || !_email.text.contains('@') || _password.text.length < 6 || _campusId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Name, valid email, password (min 6) and campus required')));
      return;
    }
    setState(() => _saving = true);
    FirebaseApp? secondary;
    try {
      secondary = await Firebase.initializeApp(
        name: 'user_creator_${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final credential = await FirebaseAuth.instanceFor(app: secondary).createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      try {
        await credential.user?.sendEmailVerification();
      } catch (_) {}
      final uid = credential.user!.uid;
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'name': _name.text.trim(),
        'fullName': _name.text.trim(),
        'email': _email.text.trim(),
        'role': _role,
        'campusId': _campusId,
        'phone': _phone.text.trim(),
        'department': _department.text.trim(),
        'jobTitle': _jobTitle.text.trim(),
        'employeeId': '',
        'skills': <String>[],
        'bio': '',
        'active': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await AuditService.log(
        action: 'create',
        resource: 'users',
        resourceId: uid,
        targetName: _name.text.trim(),
        description: 'Created user account: ${_email.text.trim()}',
        details: {'role': _role, 'campusId': _campusId},
      );
      await secondary.delete();
      secondary = null;
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (secondary != null) await secondary.delete();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create user: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    if (_campusId.isEmpty && campuses.isNotEmpty) _campusId = campuses.first.id;
    final current = ref.watch(appUserProvider).value;
    final isSuper = current?.role.isSuperAdmin ?? false;

    return Padding(
      padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Create user', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
            const SizedBox(height: 8),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 8),
            TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
            const SizedBox(height: 8),
            TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 8),
            TextField(controller: _jobTitle, decoration: const InputDecoration(labelText: 'Job title')),
            const SizedBox(height: 8),
            TextField(controller: _department, decoration: const InputDecoration(labelText: 'Department')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('role-$_role'),
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: UserRole.values.map((r) => DropdownMenuItem(value: r.code, child: Text(r.displayTitle))).toList(),
              onChanged: (v) {
                if (!isSuper && (v == UserRole.superAdmin.code)) return;
                setState(() => _role = v ?? _role);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('campus-$_campusId'),
              initialValue: _campusId.isEmpty ? null : _campusId,
              decoration: const InputDecoration(labelText: 'Campus'),
              items: campuses.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
              onChanged: (v) => setState(() => _campusId = v ?? ''),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _create,
              child: _saving ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Create account'),
            ),
          ],
        ),
      ),
    );
  }
}
