import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../form_parts.dart';
import '../store/account.dart';
import '../theme.dart';
import '../ui.dart';
import 'addresses_screen.dart';

/// Who you are: first and last name, number (fixed), date of birth and anniversary. Addresses have their own screen.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final TextEditingController _first;
  late final TextEditingController _last;
  DateTime? _dob, _anniversary;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = ref.read(accountProvider).customer;
    // an account from before has only a full name: the last word is taken as the last name
    final parts = c.name.trim().split(RegExp(r'\s+'));
    final split = c.firstName.isEmpty && parts.length > 1;
    _first = TextEditingController(text: c.firstName.isNotEmpty ? c.firstName : (split ? parts.sublist(0, parts.length - 1).join(' ') : c.name));
    _last = TextEditingController(text: c.firstName.isNotEmpty ? c.lastName : (split ? parts.last : ''));
    _dob = c.dob;
    _anniversary = c.anniversary;
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_first.text.trim().length < 2) return setState(() => _error = 'Please enter your first name.');
    if (_last.text.trim().isEmpty) return setState(() => _error = 'Please enter your last name.');
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(accountProvider.notifier).updateProfile(firstName: _first.text.trim(), lastName: _last.text.trim(), dob: _dob, anniversary: _anniversary);
      messenger.showSnackBar(const SnackBar(content: Text('Profile saved')));
      nav.pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Please try again.';
    }
    if (mounted) setState(() => _saving = false);
  }

  Widget _name(TextEditingController c, String label, String hint) => TextField(
        controller: c,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: [hint],
        onChanged: (_) => _error == null ? null : setState(() => _error = null),
        decoration: InputDecoration(labelText: label, counterText: ''),
      );

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(accountProvider.select((a) => a.customer));
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _name(_first, 'First name', AutofillHints.givenName)),
          const SizedBox(width: 10),
          Expanded(child: _name(_last, 'Last name', AutofillHints.familyName)),
        ]),
        const SizedBox(height: 12),
        // the number is the sign-in, so it is shown but not edited here
        TextFormField(
          initialValue: '+91 ${c.phone}',
          enabled: false,
          decoration: const InputDecoration(labelText: 'Mobile number', prefixIcon: Icon(Icons.phone_outlined), helperText: 'This is your sign-in number'),
        ),
        const SizedBox(height: 12),
        OptionalDateField(label: 'Date of birth', icon: Icons.cake_outlined, value: _dob, enabled: !_saving, onChanged: (d) => setState(() => _dob = d)),
        const SizedBox(height: 12),
        OptionalDateField(
            label: 'Marriage anniversary', icon: Icons.favorite_outline, value: _anniversary, yearsBack: 5, enabled: !_saving, onChanged: (d) => setState(() => _anniversary = d)),
        const SizedBox(height: 24),
        InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AddressesScreen())),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Delivery address', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(c.address.isEmpty ? 'Add the address we deliver to' : c.address, style: const TextStyle(color: Brand.muted, fontSize: 14, height: 1.4)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Brand.muted),
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: StickyBar(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FormProblem(_error),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Save changes'),
            ),
          ),
        ]),
      ),
    );
  }
}
