import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../form_parts.dart';
import '../models.dart';
import '../store/addresses.dart';
import '../store/subscriptions.dart';
import '../theme.dart';
import 'addresses_screen.dart';

/// Where a subscription is delivered: shown before paying for a new one, and again when the customer changes it.
/// [onDone] does the saving; the sheet stays open with its message when that fails.
/// All of a customer's subscriptions come in one delivery, so they share the address and the instructions.
Future<bool> showDeliveryDetails(
  BuildContext context, {
  required String button,
  required Future<void> Function(SavedAddress to, String notes) onDone,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Brand.page,
      builder: (_) => _DeliverySheet(button: button, onDone: onDone),
    ) ==
    true;

class _DeliverySheet extends ConsumerStatefulWidget {
  const _DeliverySheet({required this.button, required this.onDone});
  final String button;
  final Future<void> Function(SavedAddress to, String notes) onDone;

  @override
  ConsumerState<_DeliverySheet> createState() => _DeliverySheetState();
}

class _DeliverySheetState extends ConsumerState<_DeliverySheet> {
  late final _notes = TextEditingController(text: ref.read(subscriptionsProvider).calendar?.deliverNotes);
  int? _picked;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(addressesProvider.notifier).load());
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  /// The one chosen here, else where the subscriptions go now, else the main address.
  SavedAddress? _to(AddressBook book) {
    final now = ref.read(subscriptionsProvider).calendar?.deliverTo;
    for (final a in book.list ?? const <SavedAddress>[]) {
      if (_picked == null && now != null && a.address == now) return a;
    }
    return book.byId(_picked) ?? book.main;
  }

  Future<void> _change(AddressBook book) async {
    final a = (book.list ?? const []).isEmpty ? await openAddressForm(context) : await chooseAddress(context, selected: _to(book)?.id);
    if (a != null && mounted) {
      setState(() {
        _picked = a.id;
        _error = null;
      });
    }
  }

  Future<void> _go() async {
    var to = _to(ref.read(addressesProvider));
    // a missing address, or one without its house number or pin, is filled in first
    if (to == null || !to.complete) {
      to = await openAddressForm(context, to);
      if (to != null && mounted) setState(() => _picked = to!.id);
      return; // the customer sees the finished address before going on
    }
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDone(to, _notes.text.trim());
      if (mounted) nav.pop(true);
      return;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Something went wrong. Please try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(addressesProvider);
    final to = _to(book);
    final waiting = book.list == null && book.error == null;
    final hasOthers = ref.watch(subscriptionsProvider.select((s) => s.hasAny));
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Deliver to', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (waiting)
            const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Center(child: CircularProgressIndicator()))
          else if (to != null)
            AddressLines(to)
          else
            const Text('No address saved yet.', style: TextStyle(color: Brand.muted)),
          if (!waiting)
            TextButton(
              onPressed: _busy ? null : () => _change(book),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
              child: Text(to == null ? 'Add the address we deliver to' : 'Deliver to a different address', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          if (hasOthers)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text('All your subscriptions come together, to this address.', style: TextStyle(color: Brand.muted, fontSize: 13, height: 1.35)),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLength: 200,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Delivery instructions (optional)', hintText: 'e.g. leave in the bag at the gate', counterText: ''),
          ),
          const SizedBox(height: 18),
          FormProblem(_error ?? (book.list == null ? book.error : null)),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy || waiting ? null : _go,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(to == null ? 'Add address' : !to.complete ? 'Complete the address' : widget.button),
            ),
          ),
        ]),
      ),
    );
  }
}
