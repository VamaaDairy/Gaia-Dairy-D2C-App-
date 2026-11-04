import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../api.dart';
import '../invoice.dart';
import '../store/account.dart';
import '../theme.dart';
import '../ui.dart';

/// Account > Invoices: pick any dates (up to a year) and get every order in them as one PDF invoice.
class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen({super.key});

  @override
  ConsumerState<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends ConsumerState<InvoiceScreen> {
  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  late DateTimeRange _range = _thisMonth();
  bool _busy = false;
  String? _message;

  static DateTimeRange _thisMonth() => DateTimeRange(start: DateTime(_today.year, _today.month), end: _today);
  static DateTimeRange _lastMonth() => DateTimeRange(start: DateTime(_today.year, _today.month - 1), end: DateTime(_today.year, _today.month, 0));
  static DateTimeRange _lastThree() => DateTimeRange(start: DateTime(_today.year, _today.month - 3), end: DateTime(_today.year, _today.month, 0));

  void _set(DateTimeRange r) => setState(() {
        _range = r;
        _message = null;
      });

  Future<void> _pick() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: _today,
      initialDateRange: _range,
      helpText: 'Choose invoice dates',
      saveText: 'Done',
    );
    if (r == null || !mounted) return;
    if (r.end.difference(r.start).inDays >= 366) {
      setState(() => _message = 'Please choose up to one year at a time.');
      return;
    }
    _set(r);
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final account = ref.read(accountProvider);
      final orders = await ref.read(accountProvider.notifier).ordersBetween(_range.start, _range.end);
      if (!mounted) return;
      if (orders.isEmpty) {
        setState(() => _message = 'You have no orders in these dates.');
        return;
      }
      final inv = Invoice(from: _range.start, to: _range.end, customer: account.customer, orders: orders);
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => InvoicePreviewScreen(invoice: inv)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not make the invoice. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quick = [('This month', _thisMonth()), ('Last month', _lastMonth()), ('Last 3 months', _lastThree())];
    return Scaffold(
      appBar: AppBar(title: const Text('Invoices')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const Text('Choose the dates and get every order in them as one PDF invoice.', style: TextStyle(color: Brand.muted, fontSize: 14.5, height: 1.4)),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final (label, r) in quick)
              ChoiceChip(
                label: Text(label),
                selected: r == _range,
                showCheckmark: false,
                side: BorderSide(color: r == _range ? Brand.accent : Brand.line, width: r == _range ? 1.6 : 1),
                labelStyle: TextStyle(fontWeight: FontWeight.w700, color: r == _range ? Brand.accent : Brand.muted),
                onSelected: (_) => _set(r),
              ),
          ]),
          const SizedBox(height: 12),
          AppCard(
            onTap: _pick,
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Icon(Icons.date_range_rounded, color: Brand.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Custom dates', style: TextStyle(fontSize: 13, color: Brand.muted, fontWeight: FontWeight.w600)),
                  Text('${invoiceDate(_range.start)} to ${invoiceDate(_range.end)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Brand.faint),
            ]),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(_message!, style: const TextStyle(color: Brand.danger, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _create,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.request_quote_outlined, size: 20),
            label: Text(_busy ? 'Making your invoice' : 'Create invoice'),
          ),
        ],
      ),
    );
  }
}

/// The finished invoice, with print and share (save as PDF, WhatsApp, email).
class InvoicePreviewScreen extends StatelessWidget {
  InvoicePreviewScreen({super.key, required this.invoice}) : _pdf = InvoiceAssets.load().then((a) => buildInvoicePdf(invoice, a));
  final Invoice invoice;
  final Future<Uint8List> _pdf;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Invoice')),
        body: PdfPreview(
          build: (_) => _pdf,
          pdfFileName: 'Gaia-${invoice.number}.pdf',
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          loadingWidget: const Center(child: CircularProgressIndicator(color: Brand.accent)),
          onError: (_, __) => const Center(child: Text('Could not make the invoice. Please try again.')),
        ),
      );
}
