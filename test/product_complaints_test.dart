import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gaia_shop/complaints.dart';
import 'package:gaia_shop/theme.dart';

/// Records what the form sends instead of calling the server.
class FakeBackend implements ComplaintBackend {
  Map<String, dynamic>? sent;

  @override
  Future<ComplaintsPage> list() async => const ComplaintsPage(complaints: []);

  @override
  Future<Complaint?> raise({
    required String orderRef,
    required String kind,
    String? issue,
    required String description,
    required List<ComplaintPick> lines,
    required List<String> photos,
  }) async {
    sent = {'orderId': orderRef, ...complaintBody(kind: kind, issue: issue, description: description, lines: lines, photos: photos)};
    return null;
  }
}

const _lines = [
  ComplaintOrderLine(sku: '1014', name: 'Dahi Pouch 1 Kg', qty: 12, price: 72),
  ComplaintOrderLine(sku: '1011', name: 'Dahi Cup 200 g', qty: 24, price: 21),
];

Future<FakeBackend> _open(WidgetTester t) async {
  t.view.physicalSize = const Size(1080, 7200);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final b = FakeBackend();
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: RaiseComplaintScreen(backend: b, orderRef: '41', orderLabel: 'Order #41', lines: _lines),
  ));
  return b;
}

void main() {
  testWidgets('asks what the complaint is about first', (t) async {
    await _open(t);
    expect(find.text('What is it about?'), findsOneWidget);
    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Something else'), findsOneWidget);
    expect(find.text('Which products?'), findsNothing);
    await t.tap(find.text('Submit complaint'));
    await t.pump();
    expect(find.text('Tell us what the complaint is about.'), findsOneWidget);
  });

  testWidgets('each ticked product gets its own quantity and issue, and the claim adds up', (t) async {
    final b = await _open(t);
    await t.tap(find.text('Products'));
    await t.pump();
    expect(find.text('Which products?'), findsOneWidget);
    // tick both products: each starts at its full quantity
    await t.tap(find.text('Dahi Pouch 1 Kg'));
    await t.tap(find.text('Dahi Cup 200 g'));
    await t.pump();
    expect(find.text('Leakage / damaged'), findsNWidgets(2));
    // the pouch: 2 of 12, leaking; the cups: 3 of 24, short
    for (var i = 0; i < 10; i++) {
      await t.tap(find.byTooltip('One less').first);
      await t.pump();
    }
    await t.pump();
    for (var i = 0; i < 21; i++) {
      await t.tap(find.byTooltip('One less').last);
      await t.pump();
    }
    await t.pump();
    expect(find.text('₹207'), findsOneWidget); // 2 × 72 + 3 × 21
    await t.tap(find.text('Leakage / damaged').first);
    await t.tap(find.text('Short quantity').last);
    await t.enterText(find.byType(TextField), 'Two pouches leaking, three cups short');
    await t.tap(find.text('Submit complaint'));
    await t.pumpAndSettle();
    expect(b.sent?['kind'], 'product');
    expect(b.sent?['lines'], [
      {'sku': '1014', 'qty': 2, 'issue': 'Leakage / damaged'},
      {'sku': '1011', 'qty': 3, 'issue': 'Short quantity'},
    ]);
  });

  testWidgets('a ticked product needs its issue', (t) async {
    await _open(t);
    await t.tap(find.text('Products'));
    await t.pump();
    await t.tap(find.text('Dahi Cup 200 g'));
    await t.enterText(find.byType(TextField), 'Something was wrong');
    await t.tap(find.text('Submit complaint'));
    await t.pump();
    expect(find.text('Pick what was wrong with Dahi Cup 200 g.'), findsOneWidget);
  });

  testWidgets('a service complaint picks one issue and sends no products', (t) async {
    final b = await _open(t);
    await t.tap(find.text('Something else'));
    await t.pump();
    expect(find.text('Which products?'), findsNothing);
    await t.tap(find.text('Late delivery'));
    await t.enterText(find.byType(TextField), 'Came at 2 pm instead of 7 am');
    await t.tap(find.text('Submit complaint'));
    await t.pumpAndSettle();
    expect(b.sent?['kind'], 'service');
    expect(b.sent?['issue'], 'Late delivery');
    expect(b.sent?['lines'], isEmpty);
  });

  testWidgets('a complaint shows each product with its issue, and the sales return once issued', (t) async {
    final c = Complaint.fromJson({
      'complaintNo': 'CMP-26-00014', 'orderRef': '41', 'customer': 'Shree Agencies', 'createdAt': '2026-12-01T10:00:00Z',
      'category': 'Several product issues', 'description': 'Leaking and short', 'claimValue': 207, 'photos': 1,
      'status': 'Sales return issued', 'detail': 'Sales return SR/3590 for ₹205.', 'closed': false, 'rejected': false,
      'steps': ['Received', 'Being checked', 'Decision', 'Sales return issued', 'Resolved'], 'step': 3, 'kind': 'product',
      'lines': [
        {'sku': '1014', 'name': 'Dahi Pouch 1 Kg', 'qty': 2, 'issue': 'Leakage / damaged', 'rate': 72, 'value': 144},
        {'sku': '1011', 'name': 'Dahi Cup 200 g', 'qty': 3, 'issue': 'Short quantity', 'rate': 21, 'value': 63},
      ],
      'salesReturn': {'number': 'SR/3590', 'value': 205, 'date': '2026-12-02'},
    });
    t.view.physicalSize = const Size(1080, 7200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: ComplaintDetailScreen(complaint: c)));
    expect(find.text('Sales return'), findsOneWidget);
    expect(find.text('SR/3590'), findsOneWidget);
    expect(find.textContaining('Dahi Pouch 1 Kg · 2 · Leakage / damaged · ₹144'), findsOneWidget);
    expect(find.textContaining('Dahi Cup 200 g · 3 · Short quantity · ₹63'), findsOneWidget);
    expect(find.textContaining('Credit note'), findsNothing);
  });

  test('an older server: items without issues, and a creditNote, still read', () {
    final c = Complaint.fromJson({
      'complaintNo': 'C1', 'category': 'Damaged / leaking pack', 'status': 'Credited', 'steps': [], 'step': 3,
      'items': [{'sku': '1', 'name': 'Dahi', 'qty': 2, 'value': 50}],
      'creditNote': {'number': 'CN-9', 'value': 50},
    });
    expect(c.items.single.issue, isNull);
    expect(complaintLineText(c.items.single, c.category), 'Dahi · 2 · Damaged / leaking pack · ₹50');
    expect(c.salesReturn?['number'], 'CN-9');
    expect(c.kind, 'product');
  });
}
