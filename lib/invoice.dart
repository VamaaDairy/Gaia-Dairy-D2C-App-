import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';
import 'theme.dart';

/// The seller's details printed on every invoice.
class GaiaCompany {
  static const name = 'Vamaa Dairy Private Limited';
  static const address = '2, House of Gaia, Shoppers Paradise,\nBehind City Centre Mall, Pandri,\nRaipur, Chhattisgarh - 492004';
  static const gstin = '22AAECV2750M1Z9';
  static const email = 'customercare@vamaadairy.com';
  static const phone = '+91 77149 02400';
}

/// One product on the invoice: the same product at a different price gets its own line.
class InvoiceLine {
  InvoiceLine({required this.name, required this.unitPrice});
  final String name;
  final double unitPrice;
  int qty = 0;
  double amount = 0;
}

/// A customer's orders from [from] to [to], worked out into a bill.
///
/// Every order is listed, but only delivered ones are charged: an order that was cancelled, refunded or
/// has not arrived yet appears with its status and adds nothing to the totals.
class Invoice {
  Invoice({required this.from, required this.to, required this.customer, required List<Order> orders, DateTime? issuedOn})
      : orders = [...orders]..sort((a, b) => dayOf(a).compareTo(dayOf(b))),
        issuedOn = issuedOn ?? DateTime.now();

  final DateTime from;
  final DateTime to;
  final DateTime issuedOn;
  final Customer customer;
  final List<Order> orders;

  static DateTime dayOf(Order o) => o.billDay ?? o.createdAt;
  static bool isBilled(Order o) => o.status == 'delivered' && o.paymentStatus != 'refunded';

  List<Order> get billed => orders.where(isBilled).toList();

  /// Same dates and same customer give the same number, whenever it is downloaded.
  String get number {
    String d(DateTime x) => '${(x.year % 100).toString().padLeft(2, '0')}${_two(x.month)}${_two(x.day)}';
    final p = customer.phone.replaceAll(RegExp(r'\D'), '');
    return 'GD-${p.length > 4 ? p.substring(p.length - 4) : p}-${d(from)}-${d(to)}';
  }

  List<InvoiceLine> get lines {
    final byItem = <String, InvoiceLine>{};
    for (final o in billed) {
      for (final i in o.items) {
        final l = byItem.putIfAbsent('${i.sku}|${i.unitPrice}', () => InvoiceLine(name: i.name, unitPrice: i.unitPrice));
        l.qty += i.qty;
        l.amount += i.lineTotal;
      }
    }
    return byItem.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  double _sum(Iterable<Order> list, double Function(Order) of) => list.fold(0.0, (s, o) => s + of(o));
  double get subtotal => _sum(billed, (o) => o.subtotal);
  double get deliveryFee => _sum(billed, (o) => o.deliveryFee);
  double get total => _sum(billed, (o) => o.total);
  double get paid => _sum(billed.where((o) => o.paymentStatus == 'paid'), (o) => o.total);
  double get due => total - paid;
}

String _two(int n) => n.toString().padLeft(2, '0');

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "4 Nov 2026"
String invoiceDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Always two decimals: ₹1,234.50
String invoiceMoney(double n) {
  final s = rupees((n * 100).round() / 100);
  return s.contains('.') ? s : '$s.00';
}

String _paymentLabel(Order o) {
  final how = switch (o.paymentMethod) { 'online' => 'Online', 'autopay' => 'UPI Autopay', _ => 'Cash' };
  return switch (o.paymentStatus) { 'paid' => '$how - paid', 'refunded' => '$how - refunded', _ => '$how - unpaid' };
}

/// The logo and typeface inside the PDF, read from the app's own assets.
class InvoiceAssets {
  InvoiceAssets({required this.logo, required this.regular, required this.medium, required this.bold});
  final Uint8List logo;
  final ByteData regular;
  final ByteData medium;
  final ByteData bold;

  static Future<InvoiceAssets> load() async {
    final logo = await rootBundle.load('assets/images/gaia-logo.png');
    return InvoiceAssets(
      logo: logo.buffer.asUint8List(logo.offsetInBytes, logo.lengthInBytes),
      regular: await rootBundle.load('assets/fonts/site/BalooBhai2-400.ttf'),
      medium: await rootBundle.load('assets/fonts/site/BalooBhai2-500.ttf'),
      bold: await rootBundle.load('assets/fonts/site/BalooBhai2-700.ttf'),
    );
  }
}

const _navy = PdfColor.fromInt(0xFF2F3992);
const _green = PdfColor.fromInt(0xFF1E8E3E);
const _ink = PdfColor.fromInt(0xFF2C3C4D);
const _muted = PdfColor.fromInt(0xFF6B7280);
const _rule = PdfColor.fromInt(0xFFDDDFEC);
const _tint = PdfColor.fromInt(0xFFF1F2F9);

/// The invoice as A4 PDF bytes; long order lists run on to further pages.
Future<Uint8List> buildInvoicePdf(Invoice inv, InvoiceAssets assets) async {
  final doc = pw.Document(title: 'Gaia invoice ${inv.number}', author: GaiaCompany.name);
  final medium = pw.Font.ttf(assets.medium), bold = pw.Font.ttf(assets.bold);
  final logo = pw.MemoryImage(assets.logo);

  pw.TextStyle st(double size, {PdfColor color = _ink, pw.Font? font}) => pw.TextStyle(fontSize: size, color: color, font: font, lineSpacing: 1);

  pw.Widget label(String t) => pw.Text(t.toUpperCase(), style: st(7.5, color: _muted, font: bold).copyWith(letterSpacing: 0.6));

  pw.Widget heading(String t) => pw.Padding(padding: const pw.EdgeInsets.only(top: 18, bottom: 6), child: pw.Text(t, style: st(12, color: _navy, font: bold)));

  pw.Widget totalRow(String l, String v, {bool strong = false, PdfColor? color}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(l, style: st(strong ? 10.5 : 9.5, color: strong ? _navy : _muted, font: strong ? bold : medium)),
          pw.Text(v, style: st(strong ? 10.5 : 9.5, color: color ?? (strong ? _navy : _ink), font: strong ? bold : medium)),
        ]),
      );

  // what the customer owes, at a glance
  pw.Widget figure(String l, String v, PdfColor color) => pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          label(l),
          pw.SizedBox(height: 2),
          pw.Text(v, style: st(13, color: color, font: bold)),
        ]),
      );

  pw.Widget table({required List<String> headers, required Map<int, pw.TableColumnWidth> widths, required Set<int> right, required List<List<String>> rows, Set<int> mutedRows = const {}}) => pw.TableHelper.fromTextArray(
        headers: headers,
        data: rows,
        columnWidths: widths,
        cellAlignments: {for (final c in right) c: pw.Alignment.topRight},
        headerAlignments: {for (final c in right) c: pw.Alignment.centerRight},
        cellAlignment: pw.Alignment.topLeft,
        headerAlignment: pw.Alignment.centerLeft,
        headerStyle: st(8.5, color: PdfColors.white, font: bold),
        headerDecoration: const pw.BoxDecoration(color: _navy),
        headerPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
        cellStyle: st(8.5),
        border: const pw.TableBorder(bottom: pw.BorderSide(color: _rule, width: 0.5), horizontalInside: pw.BorderSide(color: _rule, width: 0.5)),
        textStyleBuilder: (col, data, row) => mutedRows.contains(row - 1) ? st(8.5, color: _muted) : st(8.5),
      );

  final lines = inv.lines;
  final notCharged = <int>{for (final (i, o) in inv.orders.indexed) if (!Invoice.isBilled(o)) i};
  final address = [inv.customer.address, if (inv.customer.pincode.isNotEmpty && !inv.customer.address.contains(inv.customer.pincode)) inv.customer.pincode].where((s) => s.isNotEmpty).join(' - ');

  doc.addPage(pw.MultiPage(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 30, 36, 28),
      theme: pw.ThemeData.withFont(base: pw.Font.ttf(assets.regular), bold: bold),
    ),
    footer: (c) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _rule, width: 0.5))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Prices include GST. This is a computer-generated invoice and needs no signature.', style: st(7.5, color: _muted)),
        pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: st(7.5, color: _muted)),
      ]),
    ),
    build: (c) => [
      // seller and invoice number
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Image(logo, width: 74),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(GaiaCompany.name, style: st(12, color: _navy, font: bold)),
            pw.SizedBox(height: 2),
            pw.Text(GaiaCompany.address, style: st(8.5, color: _muted)),
            pw.SizedBox(height: 2),
            pw.Text('GSTIN: ${GaiaCompany.gstin}', style: st(8.5, font: medium)),
            pw.Text('${GaiaCompany.email}  |  ${GaiaCompany.phone}', style: st(8.5, color: _muted)),
          ]),
        ),
        pw.SizedBox(width: 12),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('INVOICE', style: st(21, color: _navy, font: bold).copyWith(letterSpacing: 1)),
          pw.SizedBox(height: 4),
          pw.Text(inv.number, style: st(9, font: medium)),
          pw.Text('Issued ${invoiceDate(inv.issuedOn)}', style: st(8.5, color: _muted)),
        ]),
      ]),
      pw.SizedBox(height: 12),
      pw.Container(height: 2, color: _navy),
      pw.SizedBox(height: 12),

      // customer and period
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          flex: 3,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            label('Billed to'),
            pw.SizedBox(height: 2),
            pw.Text(inv.customer.name.isEmpty ? 'Gaia customer' : inv.customer.name, style: st(10.5, font: bold)),
            if (address.isNotEmpty) pw.Text(address, style: st(8.5, color: _muted)),
            if (inv.customer.phone.isNotEmpty) pw.Text('+91 ${inv.customer.phone}', style: st(8.5, color: _muted)),
          ]),
        ),
        pw.SizedBox(width: 24),
        pw.Expanded(
          flex: 2,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            label('Billing period'),
            pw.SizedBox(height: 2),
            pw.Text('${invoiceDate(inv.from)} to ${invoiceDate(inv.to)}', style: st(10, font: medium)),
            pw.Text('${inv.billed.length} delivered of ${inv.orders.length} ${inv.orders.length == 1 ? 'order' : 'orders'}', style: st(8.5, color: _muted)),
          ]),
        ),
      ]),
      pw.SizedBox(height: 12),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: pw.BoxDecoration(color: _tint, borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Row(children: [
          figure('Invoice amount', invoiceMoney(inv.total), _navy),
          figure('Paid', invoiceMoney(inv.paid), _green),
          figure('Balance due', invoiceMoney(inv.due), inv.due > 0.004 ? PdfColors.red700 : _green),
        ]),
      ),

      // what was bought
      heading('Items delivered'),
      if (lines.isEmpty)
        pw.Text('Nothing was delivered in these dates.', style: st(9, color: _muted))
      else
        table(
          headers: const ['Item', 'Qty', 'Rate', 'Amount'],
          widths: const {0: pw.FlexColumnWidth(5), 1: pw.FlexColumnWidth(1), 2: pw.FlexColumnWidth(1.5), 3: pw.FlexColumnWidth(1.6)},
          right: const {1, 2, 3},
          rows: [for (final l in lines) [l.name, '${l.qty}', invoiceMoney(l.unitPrice), invoiceMoney(l.amount)]],
        ),
      pw.SizedBox(height: 8),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.SizedBox(
          width: 200,
          child: pw.Column(children: [
            totalRow('Items total', invoiceMoney(inv.subtotal)),
            totalRow('Delivery charges', invoiceMoney(inv.deliveryFee)),
            pw.Divider(color: _rule, thickness: 0.5, height: 6),
            totalRow('Total', invoiceMoney(inv.total), strong: true),
            totalRow('Paid', invoiceMoney(inv.paid), color: _green),
            totalRow('Balance due', invoiceMoney(inv.due), strong: true, color: inv.due > 0.004 ? PdfColors.red700 : _green),
          ]),
        ),
      ),

      // every order, one by one
      heading('Order details'),
      table(
        headers: const ['Date', 'Order no.', 'Items', 'Payment', 'Status', 'Amount'],
        widths: const {0: pw.FlexColumnWidth(1.35), 1: pw.FlexColumnWidth(1.35), 2: pw.FlexColumnWidth(3.3), 3: pw.FlexColumnWidth(2.3), 4: pw.FlexColumnWidth(1.35), 5: pw.FlexColumnWidth(1.25)},
        right: const {5},
        mutedRows: notCharged,
        rows: [
          for (final o in inv.orders)
            [
              invoiceDate(Invoice.dayOf(o)),
              o.orderNo,
              [for (final i in o.items) '${i.name} x ${i.qty}', if (o.deliveryFee > 0) 'Delivery ${invoiceMoney(o.deliveryFee)}'].join('\n'),
              _paymentLabel(o),
              o.statusLabel,
              Invoice.isBilled(o) ? invoiceMoney(o.total) : 'Not charged',
            ],
        ],
      ),
      pw.SizedBox(height: 12),
      pw.Text('Thank you for choosing Gaia.', style: st(9.5, color: _navy, font: medium)),
    ],
  ));
  return doc.save();
}
