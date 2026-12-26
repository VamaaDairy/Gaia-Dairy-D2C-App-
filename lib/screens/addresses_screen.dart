import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../address_fields.dart';
import '../api.dart';
import '../form_parts.dart';
import '../store/core.dart';
import '../milk_loader.dart';
import '../models.dart';
import '../store/addresses.dart';
import '../subscription_widgets.dart';
import '../theme.dart';
import '../ui.dart';

/// Account > Saved addresses: add, change, remove, and which one is the main one.
class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({super.key});

  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(addressesProvider.notifier).load());
  }

  Future<void> _remove(SavedAddress a) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this address?'),
        content: Text(a.address),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove', style: TextStyle(color: Brand.danger))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(addressesProvider.notifier).remove(a.id);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(addressesProvider);
    final list = book.list;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: ref.read(addressesProvider.notifier).load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (book.error != null) Padding(padding: const EdgeInsets.only(top: 8), child: FormProblem(book.error)),
            if (list == null && book.error == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: MilkLoader())),
            if (list != null && list.isEmpty)
              const EmptyState(icon: Icons.location_on_outlined, title: 'No address yet', message: 'Add the address we deliver to.'),
            for (final (i, a) in (list ?? const <SavedAddress>[]).indexed) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AddressLines(a),
                  Wrap(spacing: 4, children: [
                    TextButton(onPressed: () => openAddressForm(context, a), style: _tight, child: const Text('Change')),
                    // the main one stays; another has to be made the main one first
                    if (!a.isMain) TextButton(onPressed: () => _remove(a), style: _tight, child: const Text('Remove', style: TextStyle(color: Brand.danger))),
                  ]),
                ]),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: StickyBar(
        child: FilledButton.icon(onPressed: () => openAddressForm(context), icon: const Icon(Icons.add_rounded), label: const Text('Add a new address')),
      ),
    );
  }

  static final _tight = TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 40));
}

/// An address as it is shown everywhere: its name, the address and the pincode.
class AddressLines extends StatelessWidget {
  const AddressLines(this.a, {super.key});
  final SavedAddress a;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
          if (a.isMain) const Text('  ·  Main address', style: TextStyle(fontSize: 13, color: Brand.muted, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 3),
        Text([a.address, if (a.pincode.isNotEmpty && !a.address.contains(a.pincode)) a.pincode].join(' - '), style: const TextStyle(fontSize: 14, height: 1.4)),
        if (!a.complete)
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Text('Some details are missing. Please complete this address.', style: TextStyle(fontSize: 12.5, color: Brand.warn, fontWeight: FontWeight.w600)),
          ),
      ]);
}

/// Adds an address, or changes [a]. Returns it once saved.
Future<SavedAddress?> openAddressForm(BuildContext context, [SavedAddress? a]) =>
    Navigator.of(context).push<SavedAddress>(MaterialPageRoute(builder: (_) => AddressFormScreen(address: a)));

/// "Deliver to a different address": the saved ones, or a new one. Null when closed without choosing.
Future<SavedAddress?> chooseAddress(BuildContext context, {int? selected}) => showModalBottomSheet<SavedAddress>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Brand.page,
      builder: (_) => _ChooseSheet(selected: selected),
    );

class _ChooseSheet extends ConsumerStatefulWidget {
  const _ChooseSheet({this.selected});
  final int? selected;

  @override
  ConsumerState<_ChooseSheet> createState() => _ChooseSheetState();
}

class _ChooseSheetState extends ConsumerState<_ChooseSheet> {
  @override
  void initState() {
    super.initState();
    if (ref.read(addressesProvider).list == null) WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(addressesProvider.notifier).load());
  }

  Future<void> _pick(SavedAddress? a) async {
    final nav = Navigator.of(context);
    // an address without its house number or pin is completed first
    final done = a != null && a.complete ? a : await openAddressForm(context, a);
    if (done != null && mounted) nav.pop(done);
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(addressesProvider);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Deliver to', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          if (book.error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: FormProblem(book.error)),
          if (book.list == null && book.error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          for (final a in book.list ?? const <SavedAddress>[])
            InkWell(
              onTap: () => _pick(a),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(a.id == widget.selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      size: 22, color: a.id == widget.selected ? Brand.accent : Brand.faint),
                  const SizedBox(width: 14),
                  Expanded(child: AddressLines(a)),
                ]),
              ),
            ),
          InkWell(
            onTap: () => _pick(null),
            child: const Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Row(children: [
                Icon(Icons.add_rounded, size: 22, color: Brand.accent),
                SizedBox(width: 14),
                Text('Add a new address', style: TextStyle(color: Brand.accent, fontSize: 15, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Add or change an address (see [AddressFields]).
class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({super.key, this.address});
  final SavedAddress? address;

  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen> {
  static const _labels = ['Home', 'Work', 'Other'];

  late final SavedAddress? _was = widget.address;
  late final _draft = AddressDraft(was: _was);
  late String _label = _was == null ? 'Home' : (_labels.contains(_was.label) ? _was.label : 'Other');
  bool _main = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final miss = _draft.problem;
    if (miss != null) return setState(() => _error = miss);
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final found = await _draft.find(ref.read(apiProvider));
    if (!mounted) return;
    if (!found || _draft.unsure) {
      return setState(() {
        _busy = false;
        _error = found ? AddressDraft.askPlace : AddressDraft.noMatch;
      });
    }
    try {
      final a = await ref.read(addressesProvider.notifier).save({
        // an address named something else before keeps that name
        'label': _label == 'Other' && _was != null && !_labels.contains(_was.label) ? _was.label : _label,
        ..._draft.toJson(),
        'makeDefault': _main,
      }, id: _was?.id);
      nav.pop(a);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save. Please try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final others = (ref.watch(addressesProvider).list ?? const []).isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(_was == null ? 'Add address' : 'Change address')),
      body: FormPage(
        // in the page, not a bottom bar: the keyboard would cover that
        bottom: StickyBar(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FormProblem(_error),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Save address'),
              ),
            ),
          ]),
        ),
        children: [
          Wrap(spacing: 8, children: [for (final l in _labels) PillChoice(label: l, selected: _label == l, onTap: () => setState(() => _label = l))]),
          const SizedBox(height: 18),
          AddressFields(draft: _draft, enabled: !_busy, onProblem: (m) => _error == m ? null : setState(() => _error = m)),
          if (others && !(_was?.isMain ?? false)) ...[
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _main,
              activeTrackColor: Brand.accent,
              onChanged: (v) => setState(() => _main = v),
              title: const Text('Make this my main address', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ],
        ],
      ),
    );
  }
}
