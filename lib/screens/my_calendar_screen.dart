import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import '../milk_loader.dart';
import '../store/account.dart';
import '../store/catalog.dart';
import '../store/subscriptions.dart';
import '../subscription_widgets.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets.dart';
import '../store/autopay.dart';
import '../store/wallet.dart';
import 'autopay_screen.dart';
import 'delivery_details_sheet.dart';
import 'subscribe_screen.dart';
import 'subscription_passbook.dart';

void _toast(BuildContext context, String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

/// Runs a subscription change and says what went wrong, if anything.
Future<bool> _try(BuildContext context, Future<void> Function() run) async {
  try {
    await run();
    return true;
  } on ApiException catch (e) {
    if (context.mounted) _toast(context, e.message);
  } catch (_) {
    if (context.mounted) _toast(context, 'Something went wrong. Please try again.');
  }
  return false;
}

/// Pick a product to subscribe to.
Future<void> pickProductToSubscribe(BuildContext context, WidgetRef ref) async {
  // out of stock products cannot be subscribed to
  final products = ref.read(catalogProvider).products.where((p) => p.available).toList();
  final p = await showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (c, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const Text('Subscribe to', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Choose a product - then how often and from which day.', style: TextStyle(color: Brand.muted)),
          const SizedBox(height: 12),
          for (final p in products)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ProductImage(url: p.image, size: 48, radius: 10, fit: BoxFit.contain, outlined: true),
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(rupees(p.price)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(c, p),
            ),
        ],
      ),
    ),
  );
  if (p != null && context.mounted) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SubscribeScreen(product: p)));
}

/// Vacation: no deliveries between two dates.
Future<void> setVacation(BuildContext context, WidgetRef ref) async {
  final first = firstEditableLocal();
  final range = await showDateRangePicker(
    context: context,
    firstDate: first,
    lastDate: first.add(const Duration(days: 120)),
    helpText: 'Vacation - no deliveries',
    saveText: 'Set vacation',
  );
  if (range == null || !context.mounted) return;
  late int days;
  final ok = await _try(context, () async => days = await ref.read(subscriptionsProvider.notifier).vacation(range.start, range.end));
  if (ok && context.mounted) _toast(context, 'Vacation set: no deliveries on $days day${days == 1 ? '' : 's'}.');
}

/// One day: what comes, change a quantity, skip it, or bring it back.
Future<void> showDaySheet(BuildContext context, DateTime day) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DaySheet(day: day),
    );

class _DaySheet extends ConsumerStatefulWidget {
  const _DaySheet({required this.day});
  final DateTime day;

  @override
  ConsumerState<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends ConsumerState<_DaySheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    await _try(context, f);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final subs = ref.watch(subscriptionsProvider);
    final d = subs.on(widget.day);
    final store = ref.read(subscriptionsProvider.notifier);
    final items = d?.items ?? const <SubItem>[];
    final kind = d?.kind ?? DayKind.none;
    final editable = d?.editable ?? false;
    final hasPlan = items.any((i) => i.planQty > 0);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(niceDate(widget.day), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: DayColors.of(kind).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Text(
                switch (kind) { DayKind.vacation => 'Vacation', DayKind.delivered => 'Delivered', DayKind.upcoming => d?.state == 'ordered' ? 'On its way' : 'Upcoming', DayKind.none => 'No delivery' },
                style: TextStyle(color: DayColors.of(kind), fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ),
          ]),
          if (d?.orderNo != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Order ${d!.orderNo}', style: const TextStyle(color: Brand.muted))),
          const SizedBox(height: 14),
          if (items.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Nothing is scheduled for this day.', style: TextStyle(color: Brand.muted))),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                ProductImage(url: i.image, size: 46, radius: 10, fit: BoxFit.contain, outlined: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.name, style: TextStyle(fontWeight: FontWeight.w700, decoration: i.qty == 0 ? TextDecoration.lineThrough : null)),
                    Text(i.qty == 0 ? 'Skipped' : (i.changed ? 'Changed from ${i.planQty}' : 'As planned'),
                        style: TextStyle(fontSize: 12.5, color: i.qty == 0 ? DayColors.vacation : Brand.muted)),
                  ]),
                ),
                if (editable)
                  QtyStepper(value: i.qty, min: 0, onChanged: _busy ? (_) {} : (v) => _run(() => store.setDay(i.subscriptionId, widget.day, v == i.planQty ? null : v)))
                else
                  Text('× ${i.qty}', style: const TextStyle(fontWeight: FontWeight.w900)),
              ]),
            ),
          const SizedBox(height: 14),
          if (!editable)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(12)),
              child: Text(
                d?.state == 'ordered' ? 'This day is already on its way, so it can no longer be changed.' : 'Changes close at 9 PM the evening before.',
                style: const TextStyle(color: Brand.muted),
              ),
            )
          else if (hasPlan || kind == DayKind.vacation)
            SizedBox(
              width: double.infinity,
              child: kind == DayKind.vacation
                  ? FilledButton.icon(
                      onPressed: _busy ? null : () => _run(() => store.skipDay(widget.day, false)),
                      style: FilledButton.styleFrom(backgroundColor: DayColors.delivered),
                      icon: const Icon(Icons.replay),
                      label: const Text('Deliver on this day'),
                    )
                  : OutlinedButton.icon(
                      onPressed: _busy ? null : () => _run(() => store.skipDay(widget.day, true)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: DayColors.vacation,
                        minimumSize: const Size.fromHeight(50),
                        side: const BorderSide(color: DayColors.vacation),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.event_busy),
                      label: const Text('Skip this whole day'),
                    ),
            ),
        ],
      ),
    );
  }
}

/// The home strip: a fortnight of day chips with coloured dots, Set Vacation and My Calendar,
/// and what the chosen day holds.
class QuickCalendar extends ConsumerStatefulWidget {
  const QuickCalendar({super.key});

  @override
  ConsumerState<QuickCalendar> createState() => _QuickCalendarState();
}

class _QuickCalendarState extends ConsumerState<QuickCalendar> {
  late DateTime _picked = firstEditableLocal();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(subscriptionsProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(accountProvider.select((a) => a.signedIn));
    final subs = ref.watch(subscriptionsProvider);

    final today = dayOnly(DateTime.now());
    final days = [for (var i = -2; i < 14; i++) DateTime(today.year, today.month, today.day + i)];
    final sel = subs.on(_picked);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          // shrinks rather than cuts off when the phone's text size is large
          const Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Quick Calendar', maxLines: 1, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(width: 8),
          if (signedIn && subs.hasAny) ...[
            _Pill(icon: Icons.beach_access_outlined, label: 'Vacation', dark: false, onTap: () => setVacation(context, ref)),
            const SizedBox(width: 6),
          ],
          _Pill(
            icon: Icons.calendar_month,
            label: 'My calendar',
            dark: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyCalendarScreen())),
          ),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 66,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: days.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final d = days[i];
              final info = subs.on(d);
              final on = sameDay(d, _picked);
              return GestureDetector(
                onTap: () => setState(() => _picked = d),
                child: Container(
                  width: 50,
                  // the chosen day (today to start with) filled in Gaia blue
                  decoration: BoxDecoration(color: on ? Brand.accent : Brand.surface, borderRadius: BorderRadius.circular(12)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${d.day}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: on ? Colors.white : (sameDay(d, today) ? Brand.accent : Brand.ink))),
                    Text(weekdayShort[d.weekday - 1].toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: on ? Colors.white70 : Brand.muted)),
                    const SizedBox(height: 3),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: DayColors.of(info?.kind ?? DayKind.none), shape: BoxShape.circle, border: on ? Border.all(color: Colors.white, width: 1) : null),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        const DayLegend(),
        const SizedBox(height: 10),
        // what the chosen day holds
        // no subscriptions: just the strip and legend, nothing more
        if (!signedIn || !subs.hasAny)
          const SizedBox.shrink()
        else if (sel == null || sel.count == 0)
          Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(color: const Color(0xFFFBE9E9), borderRadius: BorderRadius.circular(24)),
            child: Row(children: [
              Expanded(
                child: Text(
                  sel?.kind == DayKind.vacation ? 'Vacation on ${niceDate(_picked)} - no delivery' : 'No product is scheduled for ${niceDate(_picked)}',
                  style: const TextStyle(fontSize: 13, color: Brand.ink),
                ),
              ),
              if (sel?.editable ?? false)
                FilledButton(
                  onPressed: () => sel?.kind == DayKind.vacation ? showDaySheet(context, _picked) : pickProductToSubscribe(context, ref),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                  child: Text(sel?.kind == DayKind.vacation ? 'BRING BACK' : '+ ADD ITEM', style: const TextStyle(fontSize: 12.5)),
                ),
            ]),
          )
        else
          Material(
            color: Brand.surface,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => showDaySheet(context, _picked),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  for (final i in sel.items.where((i) => i.qty > 0).take(3))
                    Padding(padding: const EdgeInsets.only(right: 6), child: ProductImage(url: i.image, size: 38, radius: 8, fit: BoxFit.contain, outlined: true)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      sel.items.where((i) => i.qty > 0).map((i) => '${i.name} × ${i.qty}').join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(sel.editable ? 'Edit' : 'View', style: const TextStyle(color: Brand.accent, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.dark, required this.onTap});
  final IconData icon;
  final String label;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: dark ? Brand.accent : const Color(0xFF5F6670),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

/// Two views of the same thing. Subscriptions: the next delivery, then each subscription with its money and coming
/// deliveries. Calendar: the month, to skip or change days, and vacations.
class MyCalendarScreen extends ConsumerStatefulWidget {
  const MyCalendarScreen({super.key});

  @override
  ConsumerState<MyCalendarScreen> createState() => _MyCalendarScreenState();
}

class _MyCalendarScreenState extends ConsumerState<MyCalendarScreen> with WidgetsBindingObserver {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _calendar = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // back from the UPI app: what was paid shows at once
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && mounted) _load();
  }

  Future<void> _load() async {
    if (!ref.read(accountProvider).signedIn) return;
    await Future.wait([ref.read(subscriptionsProvider.notifier).load(), ref.read(autopayProvider.notifier).refresh()]);
  }

  void _openPayments() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AutopayScreen()));

  Future<void> _editQty(Subscription s) async {
    var q = s.qty;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(shortName(s.name), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Quantity on every delivery from now on', style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 16),
            Row(children: [
              QtyStepper(value: q, onChanged: (v) => set(() => q = v)),
              const SizedBox(width: 16),
              if (s.price != null) Expanded(child: Text('$q × ${rupees(s.price!)} = ${rupees(q * s.price!)} a delivery', style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
            if (s.started && q != s.qty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('The money you paid stays the same, so it lasts for ${q > s.qty ? 'fewer' : 'more'} deliveries.', style: const TextStyle(fontSize: 13, color: Brand.muted, height: 1.35)),
              ),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
          ]),
        ),
      ),
    );
    if (ok == true && q != s.qty && mounted) await _try(context, () => ref.read(subscriptionsProvider.notifier).setQty(s.id, q));
  }

  Future<void> _changeDelivery() async {
    final store = ref.read(subscriptionsProvider.notifier);
    final ok = await showDeliveryDetails(context, button: 'Save', onDone: (to, notes) => store.setDelivery(addressId: to.id, notes: notes));
    if (ok && mounted) _toast(context, 'Saved. Your next deliveries go there.');
  }

  /// Deliveries start again on the first day that can still be changed.
  Future<void> _endVacation(({DateTime from, DateTime to}) v) async {
    final first = firstEditableLocal(ref.read(subscriptionsProvider).calendar?.cutoffHour ?? 21);
    final from = v.from.isBefore(first) ? first : v.from;
    final ok = await _try(context, () => ref.read(subscriptionsProvider.notifier).vacation(from, v.to, skip: false));
    if (ok && mounted) _toast(context, 'Deliveries are back from ${niceDate(from)}.');
  }

  Future<void> _stop(Subscription s) async {
    // (autopay is one approval for all the subscriptions on it)
    final last = !s.byWallet && !ref.read(subscriptionsProvider).subscriptions.any((x) => x.id != s.id && !x.byWallet);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stop this subscription?'),
        content: Text([
          '${shortName(s.name)} stops now.',
          if (s.started) 'The money left goes to your Gaia wallet. A delivery already with our delivery partner still comes.',
          if (last && (ref.read(autopayProvider).info?.active ?? false)) 'UPI Autopay is cancelled too, you need not do it in your UPI app.',
        ].join(' ')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Stop', style: TextStyle(color: DayColors.vacation))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    ({double refunded, bool autopayStopped})? r;
    if (!await _try(context, () async => r = await ref.read(subscriptionsProvider.notifier).cancel(s.id)) || !mounted) return;
    _toast(context, ['Stopped.', if (r!.refunded > 0) '${rupees(r!.refunded)} is in your Gaia wallet.', if (r!.autopayStopped) 'Autopay is cancelled.'].join(' '));
    ref.read(walletProvider.notifier).refresh();
    ref.read(autopayProvider.notifier).refresh();
  }

  /// Opens the UPI app for this subscription; while its autopay is on, a failed payment is sent to the bank again.
  Future<void> _pay(Subscription s) async {
    final autopay = ref.read(autopayProvider.notifier);
    if (ref.read(autopayProvider).info?.active ?? false) {
      if (await _try(context, autopay.retry) && mounted) {
        _toast(context, 'Sent again. It goes to your bank tonight.');
        await _load();
      }
    } else {
      await _try(context, () => autopay.pay(s.id));
    }
  }

  Widget _band() => Container(height: 8, color: Brand.surface);

  List<Widget> _subscriptions(SubState state) {
    final subs = state.subscriptions;
    if (subs.isEmpty) {
      if (state.loading) return const [SizedBox(height: 160), Center(child: MilkLoader())];
      return [
        const SizedBox(height: 60),
        if (state.error != null)
          EmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load', message: state.error, action: 'Try again', onAction: _load)
        else
          EmptyState(
            icon: Icons.local_drink_outlined,
            title: 'No subscription yet',
            message: 'Subscribe to milk, curd or paneer and it comes every morning on the days you choose.',
            action: 'Start a subscription',
            onAction: () => pickProductToSubscribe(context, ref),
          ),
      ];
    }
    final autopay = ref.watch(autopayProvider).info;
    final several = {for (final s in subs) s.address}.length > 1;
    return [
      NextDelivery(subs: subs, day: state.on, onOpen: (d) => showDaySheet(context, d)),
      for (final (i, s) in subs.indexed) ...[
        if (i > 0) _band(),
        SubscriptionPassbook(
          key: ValueKey(s.id),
          sub: s,
          autopay: autopay,
          open: subs.length == 1,
          showAddress: several,
          onDay: (d) => showDaySheet(context, d),
          onQty: () => _editQty(s),
          onStop: () => _stop(s),
          onResume: () => _try(context, () => ref.read(subscriptionsProvider.notifier).pause(s.id, false)),
          onPay: () => _pay(s),
          onPayments: _openPayments,
        ),
      ],
      _band(),
      if (state.calendar?.deliverTo case final to?)
        _DetailLine(
          title: 'Delivered to',
          text: [to, if (state.calendar!.deliverNotes.isNotEmpty) 'Instructions: ${state.calendar!.deliverNotes}'].join('\n'),
          action: 'Change',
          onTap: _changeDelivery,
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: OutlinedButton.icon(onPressed: () => pickProductToSubscribe(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Add a subscription')),
      ),
    ];
  }

  List<Widget> _monthView(SubState subs) {
    final today = dayOnly(DateTime.now());
    final vacations = [for (final v in subs.calendar?.vacations ?? const <({DateTime from, DateTime to})>[]) if (!v.to.isBefore(firstEditableLocal(subs.calendar!.cutoffHour))) v];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
        child: MonthTitle(month: _month, canGoBack: _month.isAfter(SubscriptionStore.windowStart), onChange: (m) => setState(() => _month = m)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: MonthGrid(
          month: _month,
          cell: (d) {
            final info = subs.on(d);
            final kind = info?.kind ?? DayKind.none;
            final isToday = sameDay(d, today), past = d.isBefore(today);
            return InkWell(
              customBorder: const CircleBorder(),
              onTap: () => showDaySheet(context, d),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: isToday ? const BoxDecoration(color: Brand.ink, shape: BoxShape.circle) : null,
                  child: Text(
                    '${d.day}',
                    style: TextStyle(fontSize: 15, fontWeight: isToday ? FontWeight.w800 : FontWeight.w600, color: isToday ? Colors.white : (past ? Brand.faint : Brand.ink)),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: kind == DayKind.none ? Colors.transparent : DayColors.of(kind).withValues(alpha: past ? 0.5 : 1), shape: BoxShape.circle),
                ),
              ]),
            );
          },
        ),
      ),
      const Padding(padding: EdgeInsets.fromLTRB(20, 14, 20, 0), child: DayLegend()),
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Text('Tap a day to skip it or change the quantity. Changes close at 9 PM the evening before.', style: TextStyle(fontSize: 13, color: Brand.muted, height: 1.4)),
      ),
      if (subs.hasAny) ...[
        _band(),
        const SizedBox(height: 8),
        for (final v in vacations)
          _DetailLine(
            title: sameDay(v.from, v.to) ? 'No delivery' : 'On vacation',
            text: sameDay(v.from, v.to) ? 'On ${niceDate(v.from)}' : '${niceDate(v.from)} to ${niceDate(v.to)}',
            action: sameDay(v.from, v.to) ? 'Bring back' : 'End',
            onTap: () => _endVacation(v),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: OutlinedButton.icon(onPressed: () => setVacation(context, ref), icon: const Icon(Icons.beach_access_outlined), label: const Text('Going away? Set a vacation')),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final subs = ref.watch(subscriptionsProvider);
    return Scaffold(
      backgroundColor: Brand.page,
      appBar: AppBar(
        backgroundColor: Brand.page,
        surfaceTintColor: Colors.transparent,
        titleSpacing: Navigator.of(context).canPop() ? 0 : 20,
        title: const Text('My subscriptions', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Row(children: [
            _ViewTab(label: 'Subscriptions', on: !_calendar, onTap: () => setState(() => _calendar = false)),
            _ViewTab(label: 'Calendar', on: _calendar, onTap: () => setState(() => _calendar = true)),
          ]),
        ),
      ),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: _load,
        child: ListView(
          key: ValueKey(_calendar),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: _calendar ? _monthView(subs) : _subscriptions(subs),
        ),
      ),
    );
  }
}

class _ViewTab extends StatelessWidget {
  const _ViewTab({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? Brand.accent : Brand.line, width: on ? 2.5 : 1))),
            child: Text(label, style: TextStyle(fontSize: 15, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? Brand.ink : Brand.muted)),
          ),
        ),
      );
}

/// A line of the subscription details with what can be done about it on the right.
class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.title, required this.text, required this.action, required this.onTap});
  final String title;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(fontSize: 13.5, color: Brand.muted, height: 1.4)),
            ]),
          ),
          TextButton(onPressed: onTap, child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}
