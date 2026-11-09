import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';
import 'theme.dart';

/// The seller's details printed on every invoice.
class GaiaCompany {
  static const website = 'gaiadairy.com';
  static const instagram = '@gaiadairy_';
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

  /// The invoice for one order; its number follows the order's.
  factory Invoice.forOrder(Order o, {DateTime? issuedOn}) => Invoice(
        from: dayOf(o),
        to: dayOf(o),
        customer: Customer(name: o.name, phone: o.phone, address: o.address, pincode: o.pincode ?? ''),
        orders: [o],
        issuedOn: issuedOn,
      );

  bool get isSingle => orders.length == 1 && from == to;

  static DateTime dayOf(Order o) => o.billDay ?? o.createdAt;
  static bool isBilled(Order o) => o.status == 'delivered' && o.paymentStatus != 'refunded';

  List<Order> get billed => orders.where(isBilled).toList();

  /// Same dates and same customer give the same number, whenever it is downloaded.
  String get number {
    if (isSingle) return 'INV-${orders.single.orderNo}';
    String d(DateTime x) => '${(x.year % 100).toString().padLeft(2, '0')}${_two(x.month)}${_two(x.day)}';
    final p = customer.phone.replaceAll(RegExp(r'\D'), '');
    return 'GD-${p.length > 4 ? p.substring(p.length - 4) : p}-${d(from)}-${d(to)}';
  }

  List<InvoiceLine> get lines {
    final byItem = <String, InvoiceLine>{};
    for (final o in billed) {
      for (final i in o.items) {
        final l = byItem.putIfAbsent('${i.sku}|${i.unitPrice}|${i.free}', () => InvoiceLine(name: i.free ? '${i.name} (free - offer)' : i.name, unitPrice: i.unitPrice));
        l.qty += i.qty;
        l.amount += i.lineTotal;
      }
    }
    return byItem.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  double _sum(Iterable<Order> list, double Function(Order) of) => list.fold(0.0, (s, o) => s + of(o));
  double get subtotal => _sum(billed, (o) => o.subtotal);
  double get deliveryFee => _sum(billed, (o) => o.deliveryFee);
  double get discount => _sum(billed, (o) => o.discount);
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

/// "Rupees Four Hundred Twenty Only", the Indian way (lakh, crore).
String amountInWords(double n) {
  const ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
  const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
  String below100(int x) => x < 20 ? ones[x] : '${tens[x ~/ 10]} ${ones[x % 10]}'.trim();
  String below1000(int x) => x < 100 ? below100(x) : '${ones[x ~/ 100]} Hundred ${below100(x % 100)}'.trim();
  String words(int x) {
    if (x == 0) return 'Zero';
    return [
      if (x >= 10000000) '${words(x ~/ 10000000)} Crore',
      if (x % 10000000 >= 100000) '${below100(x % 10000000 ~/ 100000)} Lakh',
      if (x % 100000 >= 1000) '${below100(x % 100000 ~/ 1000)} Thousand',
      if (x % 1000 > 0) below1000(x % 1000),
    ].join(' ');
  }

  final paise = (n * 100).round();
  final r = paise ~/ 100, p = paise % 100;
  return 'Rupees ${words(r)}${p > 0 ? ' and ${below100(p)} Paise' : ''} Only';
}

String _paymentLabel(Order o) {
  final how = switch (o.paymentMethod) { 'online' => 'Online', 'autopay' => 'UPI Autopay', _ => 'Cash' };
  return switch (o.paymentStatus) { 'paid' => '$how - paid', 'refunded' => '$how - refunded', _ => '$how - unpaid' };
}

/// The pictures and typefaces inside the PDF, read from the app's own assets. The photos are from gaiadairy.com.
class InvoiceAssets {
  InvoiceAssets._(this._images, this._fonts);
  final Map<String, Uint8List> _images;
  final Map<String, ByteData> _fonts;

  pw.MemoryImage image(String name) => pw.MemoryImage(_images[name]!);
  pw.Font font(String name) => pw.Font.ttf(_fonts[name]!);

  static final Map<String, String> _files = {
    'logo': 'assets/images/gaia-logo.png',
    'logo_cream': 'assets/invoice/logo_cream.png',
    'hero': 'assets/invoice/hero.jpg',
    for (final n in ['milk', 'paneer', 'dahi', 'peda']) 'life_$n': 'assets/invoice/life_$n.jpg',
    for (final i in [1, 2, 3, 4]) 'trust_$i': 'assets/site/deco/trust_$i.png',
  };

  static const _fontFiles = {
    // the bill
    'regular': 'assets/fonts/PlusJakartaSans-Regular.ttf',
    'semibold': 'assets/fonts/PlusJakartaSans-SemiBold.ttf',
    'bold': 'assets/fonts/PlusJakartaSans-Bold.ttf',
    // the brand page, in the website's typefaces
    'brand': 'assets/fonts/site/BalooBhai2-400.ttf',
    'brandBold': 'assets/fonts/site/BalooBhai2-700.ttf',
    'display': 'assets/fonts/site/Kamal-400.ttf',
  };

  static Future<InvoiceAssets> load() async {
    Future<MapEntry<String, ByteData>> read(MapEntry<String, String> e) async => MapEntry(e.key, await rootBundle.load(e.value));
    final images = await Future.wait(_files.entries.map(read));
    final fonts = await Future.wait(_fontFiles.entries.map(read));
    return InvoiceAssets._(
      {for (final e in images) e.key: e.value.buffer.asUint8List(e.value.offsetInBytes, e.value.lengthInBytes)},
      Map.fromEntries(fonts),
    );
  }
}

const _black = PdfColor.fromInt(0xFF111827);
const _grey = PdfColor.fromInt(0xFF4B5563);
const _hairline = PdfColor.fromInt(0xFFE5E7EB);

const _navy = PdfColor.fromInt(0xFF2F3992);
const _green = PdfColor.fromInt(0xFF34A853);
const _muted = PdfColor.fromInt(0xFF6A7085);
const _cream = PdfColor.fromInt(0xFFF7F5E8);
const _periwinkle = PdfColor.fromInt(0xFFC9CDEB);

/// The invoice as A4 PDF bytes: first the formal bill (running on when the list is long), then one page
/// about Gaia with room for the app's store QR codes.
Future<Uint8List> buildInvoicePdf(Invoice inv, InvoiceAssets a) async {
  final doc = pw.Document(title: 'Gaia invoice ${inv.number}', author: GaiaCompany.name);
  doc.addPage(_billPage(inv, a));
  doc.addPage(_brandPage(a));
  return doc.save();
}

/// A plain, open bill: black on white with a few hairlines and plenty of air. No boxes.
pw.MultiPage _billPage(Invoice inv, InvoiceAssets a) {
  final regular = a.font('regular'), semibold = a.font('semibold'), bold = a.font('bold');
  pw.TextStyle st(double size, {PdfColor color = _black, pw.Font? font}) => pw.TextStyle(fontSize: size, color: color, font: font ?? regular, lineSpacing: 2.5);

  pw.Widget heading(String t) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 5), child: pw.Text(t, style: st(8.5, color: _grey)));

  pw.Widget pair(String l, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 72, child: pw.Text(l, style: st(9, color: _grey))),
          pw.Expanded(child: pw.Text(v, style: st(9, font: semibold))),
        ]),
      );

  pw.Widget total(String l, String v, {bool strong = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(l, style: st(strong ? 11 : 9.5, color: strong ? _black : _grey, font: strong ? bold : regular)),
          pw.Text(v, style: st(strong ? 11 : 9.5, font: strong ? bold : regular)),
        ]),
      );

  pw.Widget table(List<String> headers, Map<int, pw.TableColumnWidth> widths, Set<int> right, List<List<String>> rows) => pw.TableHelper.fromTextArray(
        headers: headers,
        data: rows,
        columnWidths: widths,
        cellAlignments: {for (final c in right) c: pw.Alignment.topRight},
        headerAlignments: {for (final c in right) c: pw.Alignment.centerRight},
        cellAlignment: pw.Alignment.topLeft,
        headerAlignment: pw.Alignment.centerLeft,
        headerStyle: st(8.5, color: _grey),
        headerPadding: const pw.EdgeInsets.fromLTRB(0, 0, 8, 8),
        cellPadding: const pw.EdgeInsets.fromLTRB(0, 9, 8, 9),
        cellStyle: st(9.5),
        headerDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _black, width: 0.8))),
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _hairline, width: 0.5), bottom: pw.BorderSide(color: _hairline, width: 0.5)),
      );

  final lines = inv.lines;
  final single = inv.isSingle ? inv.orders.single : null;
  final c = inv.customer;
  final address = [c.address, if (c.pincode.isNotEmpty && !c.address.contains(c.pincode)) c.pincode].where((s) => s.isNotEmpty).join(' - ');

  return pw.MultiPage(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(50, 46, 50, 34),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    ),
    footer: (ctx) => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Expanded(
        child: pw.Text('All prices include GST. Computer-generated invoice; no signature required.\nQuestions? ${GaiaCompany.email}', style: st(8, color: _grey)),
      ),
      pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: st(8, color: _grey)),
    ]),
    build: (ctx) => [
      // seller on the left, the word on the right
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Image(a.image('logo'), width: 64),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(GaiaCompany.name, style: st(11, font: bold)),
            pw.SizedBox(height: 3),
            pw.Text(GaiaCompany.address, style: st(8.5, color: _grey)),
            pw.Text('GSTIN ${GaiaCompany.gstin}', style: st(8.5, color: _grey)),
            pw.Text('${GaiaCompany.phone}  ·  ${GaiaCompany.email}', style: st(8.5, color: _grey)),
          ]),
        ),
        pw.Text('Invoice', style: st(26, font: bold)),
      ]),
      pw.SizedBox(height: 44),

      // who it is for, and the invoice's facts
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            heading(single == null ? 'Billed to' : 'Billed and delivered to'),
            pw.Text(c.name.isEmpty ? 'Customer' : c.name, style: st(11, font: semibold)),
            pw.SizedBox(height: 2),
            if (address.isNotEmpty) pw.Text(address, style: st(9, color: _grey)),
            if (c.phone.isNotEmpty) pw.Text('+91 ${c.phone}', style: st(9, color: _grey)),
          ]),
        ),
        pw.SizedBox(width: 40),
        pw.SizedBox(
          width: 200,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pair('Invoice no.', inv.number),
            pair('Invoice date', invoiceDate(inv.issuedOn)),
            if (single != null) ...[
              pair('Order date', invoiceDate(Invoice.dayOf(single))),
              if (single.deliveredAt != null) pair('Delivered on', invoiceDate(single.deliveredAt!)),
              pair('Payment', _paymentLabel(single)),
            ] else ...[
              pair('Period', '${invoiceDate(inv.from)} to ${invoiceDate(inv.to)}'),
              pair('Orders', '${inv.billed.length} delivered of ${inv.orders.length}'),
            ],
          ]),
        ),
      ]),
      pw.SizedBox(height: 40),

      // what was delivered
      if (lines.isEmpty)
        pw.Text('Nothing was delivered in these dates.', style: st(9.5, color: _grey))
      else
        table(
          const ['Item', 'Qty', 'Rate', 'Amount'],
          const {0: pw.FlexColumnWidth(5), 1: pw.FlexColumnWidth(0.8), 2: pw.FlexColumnWidth(1.4), 3: pw.FlexColumnWidth(1.5)},
          const {1, 2, 3},
          [for (final l in lines) [l.name, '${l.qty}', invoiceMoney(l.unitPrice), invoiceMoney(l.amount)]],
        ),
      pw.SizedBox(height: 14),

      // totals on the right, the same in words on the left
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3, right: 40),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              heading('Amount in words'),
              pw.Text(amountInWords(inv.total), style: st(9.5)),
            ]),
          ),
        ),
        pw.SizedBox(
          width: 200,
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(right: 8),
            child: pw.Column(children: [
              total('Items total', invoiceMoney(inv.subtotal)),
              if (inv.discount > 0) total('Offer discount', invoiceMoney(-inv.discount)),
              total('Delivery', invoiceMoney(inv.deliveryFee)),
              total('Total', invoiceMoney(inv.total), strong: true),
              total('Paid', invoiceMoney(inv.paid)),
              total('Balance due', invoiceMoney(inv.due)),
            ]),
          ),
        ),
      ]),

      // a date-range invoice also lists every order
      if (single == null) ...[
        pw.SizedBox(height: 34),
        pw.Text('Order details', style: st(11, font: semibold)),
        pw.SizedBox(height: 10),
        table(
          const ['Date', 'Order no.', 'Items', 'Payment', 'Status', 'Amount'],
          const {0: pw.FlexColumnWidth(1.45), 1: pw.FlexColumnWidth(1.35), 2: pw.FlexColumnWidth(3), 3: pw.FlexColumnWidth(2.2), 4: pw.FlexColumnWidth(1.35), 5: pw.FlexColumnWidth(1.35)},
          const {5},
          [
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
      ],
    ],
  );
}

/// The last page: the brand in the website's own pictures and words, and the app with room for its store QR codes.
pw.Page _brandPage(InvoiceAssets a) {
  final regular = a.font('brand'), bold = a.font('brandBold'), display = a.font('display');
  pw.TextStyle st(double size, {PdfColor color = _navy, pw.Font? font}) => pw.TextStyle(fontSize: size, color: color, font: font ?? regular, lineSpacing: 0.5);

  pw.Widget photo(String name, String caption) => pw.Column(children: [
        pw.ClipRRect(horizontalRadius: 9, verticalRadius: 9, child: pw.Image(a.image('life_$name'), fit: pw.BoxFit.cover, width: 122, height: 138)),
        pw.SizedBox(height: 3),
        pw.Text(caption, style: st(9.5, font: bold)),
      ]);

  pw.Widget point(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(width: 5, height: 5, margin: const pw.EdgeInsets.only(top: 4.5, right: 7), decoration: const pw.BoxDecoration(color: _green, shape: pw.BoxShape.circle)),
          pw.Expanded(child: pw.Text(t, style: st(10, color: PdfColors.white))),
        ]),
      );

  // Empty on purpose: the store QR codes go here once they are ready.
  pw.Widget qr(String store) => pw.Column(children: [
        pw.Container(
          width: 104,
          height: 104,
          alignment: pw.Alignment.center,
          decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Text('QR code', style: st(8.5, color: _periwinkle)),
        ),
        pw.SizedBox(height: 3),
        pw.Text(store, style: st(9, color: PdfColors.white, font: bold)),
      ]);

  return pw.Page(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      buildBackground: (_) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: _cream)),
    ),
    build: (ctx) => pw.Column(children: [
      pw.Image(a.image('hero'), width: PdfPageFormat.a4.width, height: 335, fit: pw.BoxFit.cover),
      pw.SizedBox(height: 20),
      pw.Text('The Purity You Can See.', style: st(22, font: display)),
      pw.Text("The Taste You'll Never Forget.", style: st(22, font: display)),
      pw.SizedBox(height: 2),
      pw.Text('Sourced fresh daily. 100% natural. No preservatives, no adulteration.', style: st(10, color: _muted)),
      pw.SizedBox(height: 14),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        photo('milk', 'Gold Milk'),
        pw.SizedBox(width: 9),
        photo('paneer', 'Malai Paneer'),
        pw.SizedBox(width: 9),
        photo('dahi', 'Dahi'),
        pw.SizedBox(width: 9),
        photo('peda', 'Milk Peda'),
      ]),
      pw.Spacer(),
      pw.Container(
        color: _navy,
        padding: const pw.EdgeInsets.fromLTRB(36, 14, 36, 18),
        child: pw.Column(children: [
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
            for (final i in [1, 2, 3, 4]) pw.Image(a.image('trust_$i'), height: 60, fit: pw.BoxFit.contain),
          ]),
          pw.SizedBox(height: 16),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Row(children: [
                pw.Image(a.image('logo_cream'), height: 34),
                pw.SizedBox(width: 10),
                pw.Text('Get The Gaia App', style: st(20, color: PdfColors.white, font: display)),
              ]),
              pw.SizedBox(height: 6),
              point('Order fresh dairy in a few taps'),
              point('Track your delivery live, to your door'),
              point('Subscribe to daily milk: skip or pause any day'),
              pw.SizedBox(height: 4),
              pw.Text('${GaiaCompany.website}  |  ${GaiaCompany.instagram}  |  ${GaiaCompany.phone}', style: st(8.5, color: _periwinkle)),
            ]),
          ),
          pw.SizedBox(width: 14),
          qr('Google Play'),
          pw.SizedBox(width: 10),
          qr('App Store'),
          ]),
        ]),
      ),
    ]),
  );
}
