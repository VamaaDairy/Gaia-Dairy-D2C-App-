import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/api.dart';
import 'package:gaia_shop/invoice.dart';
import 'package:gaia_shop/models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _json(String no, String day, String status, String payStatus, {String method = 'cod', int qty = 2, num price = 30, num fee = 0}) => {
      'orderNo': no, 'accessKey': no.padRight(32, 'a'), 'status': status, 'statusLabel': status[0].toUpperCase() + status.substring(1),
      'paymentMethod': method, 'paymentStatus': payStatus, 'createdAt': '${day}T04:00:00Z', 'billDay': day,
      'name': 'Asha', 'phone': '9876543210', 'address': 'Raipur',
      'subtotal': qty * price, 'deliveryFee': fee, 'total': qty * price + fee,
      'items': [{'sku': 'MILK', 'name': 'Cow Milk 500 ml', 'qty': qty, 'unitPrice': price, 'lineTotal': qty * price}],
    };

Order _o(String no, String day, String status, String payStatus, {String method = 'cod', int qty = 2, num price = 30, num fee = 0}) =>
    Order.fromJson(_json(no, day, status, payStatus, method: method, qty: qty, price: price, fee: fee));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const who = Customer(name: 'Asha', phone: '9876543210', address: 'Raipur', pincode: '492001');

  Invoice sample(List<Order> orders) => Invoice(from: DateTime(2026, 10), to: DateTime(2026, 10, 31), customer: who, orders: orders, issuedOn: DateTime(2026, 11, 4));

  test('charges only delivered orders, and keeps the rest listed', () {
    final inv = sample([
      _o('GS-3', '2026-10-03', 'delivered', 'pending', method: 'autopay'),
      _o('GS-1', '2026-10-01', 'delivered', 'paid', fee: 10),
      _o('GS-2', '2026-10-02', 'cancelled', 'pending'),
      _o('GS-4', '2026-10-04', 'delivered', 'refunded'),
      _o('GS-5', '2026-10-05', 'placed', 'paid', method: 'online'),
    ]);
    expect(inv.orders.map((o) => o.orderNo), ['GS-1', 'GS-2', 'GS-3', 'GS-4', 'GS-5']);
    expect(inv.billed.map((o) => o.orderNo), ['GS-1', 'GS-3']);
    expect(inv.subtotal, 120);
    expect(inv.deliveryFee, 10);
    expect(inv.total, 130);
    expect(inv.paid, 70);
    expect(inv.due, 60);
  });

  test('a changed price gets its own item line', () {
    final inv = sample([
      _o('GS-1', '2026-10-01', 'delivered', 'paid'),
      _o('GS-2', '2026-10-02', 'delivered', 'paid', qty: 3),
      _o('GS-3', '2026-10-03', 'delivered', 'paid', price: 32),
    ]);
    expect(inv.lines.map((l) => (l.unitPrice, l.qty, l.amount)), [(30.0, 5, 150.0), (32.0, 2, 64.0)]);
  });

  test('money always shows two decimals; the number stays the same for the same dates', () {
    expect(invoiceMoney(1234), '₹1,234.00');
    expect(invoiceMoney(30.5), '₹30.50');
    expect(sample([]).number, 'GD-3210-261001-261031');
  });

  test('refuses a server that ignores the dates, rather than make a short bill', () async {
    final old = Api(client: MockClient((_) async => http.Response(jsonEncode({'orders': []}), 200)), base: 'http://test');
    expect(old.customerOrdersBetween('t', DateTime(2026, 10), DateTime(2026, 10, 31)), throwsA(isA<ApiException>()));

    late Uri asked;
    final api = Api(client: MockClient((r) async {
      asked = r.url;
      return http.Response(jsonEncode({'from': '2026-10-01', 'to': '2026-10-31', 'orders': [_json('GS-1', '2026-10-01', 'delivered', 'paid')]}), 200);
    }), base: 'http://test');
    final orders = await api.customerOrdersBetween('t', DateTime(2026, 10), DateTime(2026, 10, 31));
    expect(asked.queryParameters, {'from': '2026-10-01', 'to': '2026-10-31'});
    expect(orders.single.billDay, DateTime(2026, 10));
  });

  test('one order: its own invoice and number, and the amount in words', () {
    final inv = Invoice.forOrder(_o('GS-000042', '2026-10-01', 'delivered', 'paid', fee: 10));
    expect(inv.isSingle, true);
    expect(inv.number, 'INV-GS-000042');
    expect(inv.customer.name, 'Asha');
    expect(amountInWords(inv.total), 'Rupees Seventy Only');
    expect(amountInWords(125430.5), 'Rupees One Lakh Twenty Five Thousand Four Hundred Thirty and Fifty Paise Only');
    expect(amountInWords(0), 'Rupees Zero Only');
  });

  test('builds the PDF: one order, and a long date range', () async {
    final assets = await InvoiceAssets.load();
    final one = await buildInvoicePdf(Invoice.forOrder(Order.fromJson({
      ..._json('GS-000042', '2026-10-29', 'delivered', 'paid', method: 'online', fee: 20),
      'deliveredAt': '2026-10-29T03:30:00Z',
      'name': 'Rajendra Magarde', 'address': 'House No C 34, Vedanta City, Phase 1, Kandul Road, Raipur', 'pincode': '492001',
      'subtotal': 390, 'total': 410,
      'items': [
        {'sku': 'MILK', 'name': 'Gaia Cow Milk 500 ml', 'qty': 8, 'unitPrice': 30, 'lineTotal': 240},
        {'sku': 'DAHI', 'name': 'Gaia Dahi Cup 200 g', 'qty': 3, 'unitPrice': 30, 'lineTotal': 90},
        {'sku': 'LASSI', 'name': 'Gaia Lassi Glass', 'qty': 2, 'unitPrice': 30, 'lineTotal': 60},
      ],
    }), issuedOn: DateTime(2026, 11, 4)), assets);
    expect(String.fromCharCodes(one.take(4)), '%PDF');

    final orders = [
      for (var d = 1; d <= 60; d++)
        _o('GS-${1000 + d}', '2026-${(9 + (d - 1) ~/ 30).toString().padLeft(2, '0')}-${(((d - 1) % 30) + 1).toString().padLeft(2, '0')}',
            d % 9 == 0 ? 'cancelled' : 'delivered', d % 2 == 0 ? 'paid' : 'pending', method: d % 2 == 0 ? 'online' : 'autopay', fee: d % 5 == 0 ? 10 : 0),
    ];
    final many = await buildInvoicePdf(sample(orders), assets);
    expect(String.fromCharCodes(many.take(4)), '%PDF');

    final out = Platform.environment['INVOICE_SAMPLE'];
    if (out != null) {
      File('$out-single.pdf').writeAsBytesSync(one);
      File('$out-range.pdf').writeAsBytesSync(many);
    }
  });
}
