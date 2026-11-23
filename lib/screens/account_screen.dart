import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../complaints.dart';
import '../config.dart';
import '../store/account.dart';
import '../store/autopay.dart';
import '../store/complaints.dart';
import '../store/subscriptions.dart';
import '../theme.dart';
import 'autopay_screen.dart';
import 'customer_login_screen.dart';
import 'delivery_spot_photo_screen.dart';
import 'edit_profile_screen.dart';
import 'invoice_screen.dart';
import 'my_calendar_screen.dart';
import 'orders_screen.dart';

/// Who you are (name, number, delivery address - all editable), your orders and
/// subscriptions, the partner logins, and about the app.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  void _go(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _toast(BuildContext context, String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _turnOffBiometric(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Turn off fingerprint sign-in?'),
        content: const Text('Your PIN will be removed from this phone. You can turn it on again the next time you sign in.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Turn off')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(accountProvider.notifier).clearBiometric();
    if (context.mounted) _toast(context, 'Fingerprint sign-in is off.');
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('Your orders and subscriptions stay with your account. Sign in again any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), style: TextButton.styleFrom(foregroundColor: Brand.danger), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok == true) await ref.read(accountProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final acc = ref.watch(accountProvider);
    final subs = ref.watch(subscriptionsProvider.select((s) => s.subscriptions.length));
    final c = acc.customer;
    // UPI Autopay shows once the server offers it (asked once per visit; the store keeps the answer)
    final autopay = ref.watch(autopayProvider);
    if (acc.signedIn && autopay.info == null && !autopay.loading && autopay.error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(autopayProvider.notifier).refresh());
    }
    final showAutopay = acc.signedIn && (autopay.info?.available == true || autopay.info?.active == true);
    final initials = c.name.trim().isEmpty ? '?' : c.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();

    Widget band() => Container(height: 8, color: Brand.surface);
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        );
    Widget gap() => const Padding(padding: EdgeInsets.only(left: 62), child: Divider());

    return Scaffold(
      backgroundColor: Brand.page,
      appBar: AppBar(
        backgroundColor: Brand.page,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        title: const Text('Account', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          // who you are
          if (acc.signedIn)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name.isEmpty ? 'Welcome' : c.name,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.3, height: 1.2)),
                    const SizedBox(height: 4),
                    Text('+91 ${c.phone}', style: const TextStyle(fontSize: 14.5, color: Brand.muted, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () => _go(context, const EditProfileScreen()),
                      child: const Text('Edit profile', style: TextStyle(color: Brand.accent, fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                  ]),
                ),
                const SizedBox(width: 16),
                CircleAvatar(
                  radius: 34,
                  backgroundColor: Brand.accentTint,
                  child: Text(initials, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Brand.accent)),
                ),
              ]),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Welcome to Gaia', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
                const SizedBox(height: 6),
                const Text('Sign in to order, subscribe and track your deliveries on any phone.',
                    style: TextStyle(color: Brand.muted, fontSize: 14.5, height: 1.4)),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => _go(context, const CustomerLoginScreen()),
                  style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
                  child: const Text('Sign in or create account'),
                ),
              ]),
            ),
          // the two numbers that matter
          if (acc.signedIn)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              decoration: BoxDecoration(border: Border.all(color: Brand.line), borderRadius: BorderRadius.circular(14)),
              child: IntrinsicHeight(
                child: Row(children: [
                  Expanded(child: _Count(value: acc.orders.length, label: 'Orders', onTap: () => _go(context, const OrdersScreen()))),
                  const VerticalDivider(width: 1, color: Brand.line),
                  Expanded(child: _Count(value: subs, label: 'Subscriptions', onTap: () => _go(context, const MyCalendarScreen()))),
                ]),
              ),
            ),
          band(),
          heading('Your account'),
          _Row(icon: Icons.receipt_long_outlined, title: 'Your orders', subtitle: 'Track, see past orders, order again', onTap: () => _go(context, const OrdersScreen())),
          gap(),
          _Row(
            icon: Icons.support_agent_outlined,
            title: 'Complaints & refunds',
            subtitle: 'Follow a complaint and its refund',
            onTap: () => _go(context, ComplaintsScreen(backend: ref.read(complaintsProvider), title: 'Complaints & refunds')),
          ),
          gap(),
          _Row(icon: Icons.calendar_month_outlined, title: 'Calendar & subscriptions', subtitle: 'Skip days, vacation', onTap: () => _go(context, const MyCalendarScreen())),
          if (showAutopay)
            _Row(
              icon: Icons.account_balance_outlined,
              title: 'Autopay',
              subtitle: autopay.info!.unpaid > 0 ? '${rupees(autopay.info!.unpaid)} not collected' : (autopay.info!.active ? 'On - your subscription pays itself' : autopay.info!.approving ? 'Your bank is approving it' : 'Off - set it up for subscriptions'),
              onTap: () => _go(context, const AutopayScreen()),
            ),
          if (acc.signedIn) ...[
            gap(),
            _Row(
              icon: Icons.request_quote_outlined,
              title: 'Invoices',
              subtitle: 'Choose any dates and get your bill as a PDF',
              onTap: () => _go(context, const InvoiceScreen()),
            ),
            gap(),
            _Row(
              icon: Icons.location_on_outlined,
              title: 'Delivery address',
              subtitle: c.address.isEmpty ? 'Add the address we deliver to' : c.address,
              onTap: () => _go(context, const EditProfileScreen()),
            ),
            gap(),
            _Row(
              icon: Icons.add_a_photo_outlined,
              title: 'Delivery spot photos',
              subtitle: 'Add a photo of your gate or door (optional)',
              onTap: () => _go(context, const DeliverySpotPhotoScreen()),
            ),
            if (ref.read(accountProvider.notifier).biometricSaved) ...[
              gap(),
              _Row(
                icon: Icons.fingerprint_rounded,
                title: 'Fingerprint / face sign-in',
                subtitle: 'On for this phone. Tap to turn off',
                onTap: () => _turnOffBiometric(context, ref),
              ),
            ],
          ],
          const SizedBox(height: 8),
          band(),
          heading('More'),
          _Row(icon: Icons.description_outlined, title: 'Licences', subtitle: 'Open-source software in this app', onTap: () => showLicensePage(context: context, applicationName: appName)),
          if (acc.signedIn) ...[
            gap(),
            InkWell(
              onTap: () => _signOut(context, ref),
              child: const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Row(children: [
                  Icon(Icons.logout_rounded, size: 22, color: Brand.danger),
                  SizedBox(width: 20),
                  Text('Sign out', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Brand.danger)),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 28),
          const Center(child: Text('Gaia · $tagline', style: TextStyle(color: Brand.faint, fontSize: 12.5, fontWeight: FontWeight.w600))),
          const SizedBox(height: 2),
          const Center(child: Text('Fresh dairy from Vamaa Dairy', style: TextStyle(color: Brand.faint, fontSize: 12))),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.onTap});
  final int value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(children: [
            Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 13, color: Brand.muted, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

/// A plain line: outline icon, title, one line of detail, chevron.
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
          child: Row(children: [
            Icon(icon, size: 22, color: Brand.ink),
            const SizedBox(width: 20),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.muted, fontSize: 13, height: 1.3)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Brand.faint),
          ]),
        ),
      );
}
