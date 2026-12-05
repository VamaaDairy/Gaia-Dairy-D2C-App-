import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'milk_loader.dart';
import 'theme.dart';

/// Complaints about an order: raise one, see every complaint and follow each one to the end - received, being checked,
/// the decision, the refund or sales return, resolved. First the customer says what it is about: products (each product
/// ticked with its own quantity and issue, so the sales return can be made from those lines) or the service (late
/// delivery, billing ...). The same screens are used by the Gaia app, Gaia Distributors and Gaia Salesforce; each app
/// passes a [ComplaintBackend] that talks to its own API (/api/shop|distributor|salesforce/complaints).

/// What can be wrong with a product, and with the service. The server checks these exact strings.
const productIssues = [
  'Leakage / damaged', 'Quality (sour, taste, smell)', 'Short quantity', 'Wrong item', 'Expired / short shelf life', 'Packaging defect',
];
const serviceIssues = ['Late delivery', 'Billing / price', 'Delivery staff', 'Other'];

/// One line of an order the complaint can be about; [price] is what was paid per piece, when the app knows it.
class ComplaintOrderLine {
  const ComplaintOrderLine({required this.sku, required this.name, required this.qty, this.price});
  final String sku;
  final String name;
  final num qty;
  final num? price;
}

/// A product on a complaint: how many, what was wrong, and its value at the order's price.
class ComplaintLine {
  const ComplaintLine({required this.sku, required this.name, required this.qty, required this.value, this.issue, this.rate});
  final String sku;
  final String name;
  final num qty;
  final num value;
  final String? issue;
  final num? rate;
  factory ComplaintLine.fromJson(Map<String, dynamic> j) => ComplaintLine(
        sku: '${j['sku'] ?? ''}',
        name: '${j['name'] ?? ''}',
        qty: (j['qty'] as num?) ?? 0,
        value: (j['value'] as num?) ?? 0,
        issue: j['issue'] as String?,
        rate: j['rate'] as num?,
      );
}

/// The older name for a complaint's product (earlier servers send only `items`).
typedef ComplaintItem = ComplaintLine;

class Complaint {
  const Complaint({
    required this.complaintNo,
    required this.orderRef,
    required this.customer,
    required this.createdAt,
    required this.category,
    required this.description,
    required this.items,
    required this.claimValue,
    required this.photos,
    required this.status,
    required this.detail,
    required this.closed,
    required this.rejected,
    required this.steps,
    required this.step,
    this.kind = 'product',
    this.issue,
    this.party,
    this.raisedBy,
    this.refund,
    this.salesReturn,
  });

  final String complaintNo;
  final String orderRef;
  final String customer;
  final DateTime createdAt;
  final String category;
  final String description;

  /// the products, each with its quantity and issue
  final List<ComplaintLine> items;
  final num claimValue;
  final int photos;
  final String status;
  final String? detail;
  final bool closed;
  final bool rejected;
  final List<String> steps;
  final int step;

  /// 'product' or 'service'
  final String kind;

  /// what a service complaint is about
  final String? issue;

  /// the party it is about, and who raised it ('party' or 'officer') - on a sales officer's list
  final String? party;
  final String? raisedBy;
  final Map<String, dynamic>? refund;

  /// {number, value, date} once the sales return is issued
  final Map<String, dynamic>? salesReturn;

  bool get isService => kind == 'service';

  /// The heading in a list: the service issue, the one product issue, or "Product issues".
  String get headline {
    if (isService) return issue ?? category;
    final issues = {for (final l in items) l.issue ?? category};
    return issues.length == 1 ? issues.first : 'Product issues';
  }

  factory Complaint.fromJson(Map<String, dynamic> j) {
    // newer servers send `lines` (with each product's issue); older ones only `items`
    final raw = (j['lines'] as List?) ?? (j['items'] as List?) ?? const [];
    final sr = (j['salesReturn'] ?? j['creditNote']) as Map<String, dynamic>?;
    return Complaint(
      complaintNo: '${j['complaintNo']}',
      orderRef: '${j['orderRef'] ?? ''}',
      customer: '${j['customer'] ?? ''}',
      createdAt: DateTime.tryParse('${j['createdAt']}')?.toLocal() ?? DateTime.now(),
      category: '${j['category'] ?? ''}',
      description: '${j['description'] ?? ''}',
      items: [for (final e in raw) ComplaintLine.fromJson(e as Map<String, dynamic>)],
      claimValue: (j['claimValue'] as num?) ?? 0,
      photos: (j['photos'] as num?)?.toInt() ?? 0,
      status: '${j['status'] ?? ''}',
      detail: j['detail'] as String?,
      closed: j['closed'] == true,
      rejected: j['rejected'] == true,
      steps: [for (final s in (j['steps'] as List?) ?? const []) '$s'],
      step: (j['step'] as num?)?.toInt() ?? 0,
      kind: j['kind'] == 'service' ? 'service' : 'product',
      issue: j['issue'] as String?,
      party: j['party'] as String?,
      raisedBy: j['raisedBy'] as String?,
      refund: j['refund'] as Map<String, dynamic>?,
      salesReturn: sr,
    );
  }
}

class ComplaintsPage {
  const ComplaintsPage({required this.complaints, this.productIssues = const [], this.serviceIssues = const []});
  final List<Complaint> complaints;
  final List<String> productIssues;
  final List<String> serviceIssues;
  factory ComplaintsPage.fromJson(Map<String, dynamic> j) => ComplaintsPage(
        complaints: [for (final e in (j['complaints'] as List?) ?? const []) Complaint.fromJson(e as Map<String, dynamic>)],
        productIssues: [for (final c in (j['productIssues'] as List?) ?? const []) '$c'],
        serviceIssues: [for (final c in (j['serviceIssues'] as List?) ?? const []) '$c'],
      );
}

/// A product picked on a complaint: how many and what was wrong with it.
typedef ComplaintPick = ({String sku, num qty, String issue});

/// What a complaint needs from the app it runs in.
abstract class ComplaintBackend {
  Future<ComplaintsPage> list();

  /// [orderRef] is the D2C order number or the distributor order id, as the app's API expects it. A product complaint
  /// sends [lines] (each with its issue); a service complaint sends its [issue] and no lines.
  Future<Complaint?> raise({
    required String orderRef,
    required String kind,
    String? issue,
    required String description,
    required List<ComplaintPick> lines,
    required List<String> photos,
  });
}

/// The JSON body every app's complaint API takes (the order reference is added by the app).
Map<String, dynamic> complaintBody({required String kind, String? issue, required String description, required List<ComplaintPick> lines, required List<String> photos}) => {
      'kind': kind,
      if (kind == 'service') 'issue': issue,
      'description': description,
      'lines': [for (final l in lines) {'sku': l.sku, 'qty': l.qty, 'issue': l.issue}],
      'photos': photos,
    };

String complaintRupees(num v) {
  final whole = v == v.roundToDouble();
  final s = whole ? v.round().toString() : v.toStringAsFixed(2);
  final parts = s.split('.');
  var n = parts[0];
  // Indian grouping: 12,34,567
  if (n.length > 3) {
    final last = n.substring(n.length - 3);
    var rest = n.substring(0, n.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    n = '${groups.join(',')},$last';
  }
  return '₹$n${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String _date(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

String _qty(num q) => q == q.roundToDouble() ? q.round().toString() : q.toString();

/// "Dahi Cup · 3 · Short quantity · ₹63"
String complaintLineText(ComplaintLine l, [String? fallbackIssue]) =>
    [l.name, _qty(l.qty), if ((l.issue ?? fallbackIssue) != null) l.issue ?? fallbackIssue!, if (l.value > 0) complaintRupees(l.value)].join(' · ');

Color _tone(Complaint c) => c.rejected ? Brand.danger : (c.closed || c.step >= 3 ? Brand.veg : Brand.warn);

// ------------------------------------------------------------------ raise

/// The form: what it is about (products or the service); for products, each product ticked with how many and what was
/// wrong; for the service, what went wrong. Then a description and photos.
class RaiseComplaintScreen extends StatefulWidget {
  const RaiseComplaintScreen({
    super.key,
    required this.backend,
    required this.orderRef,
    required this.orderLabel,
    required this.lines,
    this.forCustomer,
  });

  final ComplaintBackend backend;
  final String orderRef;
  final String orderLabel;
  final List<ComplaintOrderLine> lines;

  /// Set when someone raises it on a customer's behalf (a sales officer for their party).
  final String? forCustomer;

  @override
  State<RaiseComplaintScreen> createState() => _RaiseComplaintScreenState();
}

class _RaiseComplaintScreenState extends State<RaiseComplaintScreen> {
  /// 'product' or 'service'; null until picked
  String? _kind;
  String? _serviceIssue;
  final _note = TextEditingController();
  final Map<String, num> _qty = {};
  final Map<String, String> _issue = {};
  final List<String> _photos = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.lines.length == 1) _qty[widget.lines.first.sku] = widget.lines.first.qty;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// What the ticked products come to at the order's prices (null when the app has no prices).
  num? get _claim {
    if (widget.lines.every((l) => l.price == null)) return null;
    num total = 0;
    for (final l in widget.lines) {
      final q = _qty[l.sku] ?? 0;
      if (q > 0) total += q * (l.price ?? 0);
    }
    return (total * 100).round() / 100;
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 70);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 1900000) {
        setState(() => _error = 'That photo is too large. Try another one.');
        return;
      }
      setState(() {
        _photos.add(base64Encode(bytes));
        _error = null;
      });
    } catch (_) {
      setState(() => _error = 'Could not open the ${source == ImageSource.camera ? 'camera' : 'photos'}. Check the app\'s permissions.');
    }
  }

  void _pickSource() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () {
            Navigator.pop(ctx);
            _addPhoto(ImageSource.camera);
          }),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () {
            Navigator.pop(ctx);
            _addPhoto(ImageSource.gallery);
          }),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  /// What is still missing, or null when it can be sent.
  String? get _problem {
    if (_kind == null) return 'Tell us what the complaint is about.';
    if (_kind == 'service') {
      if (_serviceIssue == null) return 'Pick what went wrong.';
    } else {
      final picked = [for (final l in widget.lines) if ((_qty[l.sku] ?? 0) > 0) l];
      if (picked.isEmpty) return 'Tick the products with the problem.';
      final noIssue = picked.where((l) => _issue[l.sku] == null).toList();
      if (noIssue.isNotEmpty) return 'Pick what was wrong with ${noIssue.first.name}.';
    }
    if (_note.text.trim().length < 5) return 'Tell us a little about the problem.';
    return null;
  }

  Future<void> _send() async {
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = _kind == 'service';
      final c = await widget.backend.raise(
        orderRef: widget.orderRef,
        kind: _kind!,
        issue: service ? _serviceIssue : null,
        description: _note.text.trim(),
        lines: service ? const [] : [for (final l in widget.lines) if ((_qty[l.sku] ?? 0) > 0) (sku: l.sku, qty: _qty[l.sku]!, issue: _issue[l.sku]!)],
        photos: _photos,
      );
      if (!mounted) return;
      if (c != null) {
        Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => ComplaintDetailScreen(complaint: c, justRaised: true)));
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _chip(String label, bool on, VoidCallback? tap) => ChoiceChip(
        label: Text(label),
        selected: on,
        onSelected: tap == null ? null : (_) => tap(),
        selectedColor: Brand.accentTint,
        labelStyle: TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: Brand.ink),
        side: BorderSide(color: on ? Brand.accent : Brand.line),
        showCheckmark: false,
      );

  @override
  Widget build(BuildContext context) {
    Widget head(String t, [String? sub]) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Brand.ink)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: const TextStyle(fontSize: 13, color: Brand.muted))),
          ]),
        );
    final claim = _kind == 'product' ? _claim : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Report a problem', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              widget.forCustomer != null ? '${widget.orderLabel} · for ${widget.forCustomer}' : widget.orderLabel,
              style: const TextStyle(fontSize: 13.5, color: Brand.muted, fontWeight: FontWeight.w600),
            ),
          ),
          head('What is it about?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(child: _KindCard(icon: Icons.inventory_2_outlined, title: 'Products', sub: 'Damaged, short, wrong, quality', on: _kind == 'product',
                  onTap: _busy ? null : () => setState(() { _kind = 'product'; _error = null; }))),
              const SizedBox(width: 10),
              Expanded(child: _KindCard(icon: Icons.local_shipping_outlined, title: 'Something else', sub: 'Delivery, billing, staff', on: _kind == 'service',
                  onTap: _busy ? null : () => setState(() { _kind = 'service'; _error = null; }))),
            ]),
          ),
          if (_kind == 'product') ...[
            head('Which products?', 'Tick each product with a problem, how many, and what was wrong'),
            for (final l in widget.lines)
              _LinePick(
                line: l,
                qty: _qty[l.sku] ?? 0,
                issue: _issue[l.sku],
                onQty: _busy ? null : (q) => setState(() => _qty[l.sku] = q),
                onIssue: _busy ? null : (i) => setState(() => _issue[l.sku] = i),
              ),
            if (claim != null && claim > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(children: [
                  const Text('Claim', style: TextStyle(fontWeight: FontWeight.w700, color: Brand.muted)),
                  const Spacer(),
                  Text(complaintRupees(claim), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Brand.ink)),
                ]),
              ),
          ],
          if (_kind == 'service') ...[
            head('What went wrong?'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in serviceIssues) _chip(c, _serviceIssue == c, _busy ? null : () => setState(() => _serviceIssue = c)),
              ]),
            ),
          ],
          if (_kind != null) ...[
            head('Tell us more'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _note,
                enabled: !_busy,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: _kind == 'service' ? 'What happened? e.g. the order came at 2 pm instead of 7 am' : 'What happened? e.g. 2 packets were leaking when they arrived'),
              ),
            ),
            head('Photos', 'Up to 3 - they help us sort it out faster'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(spacing: 10, runSpacing: 10, children: [
                for (var i = 0; i < _photos.length; i++)
                  Stack(clipBehavior: Clip.none, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(base64Decode(_photos[i]), width: 84, height: 84, fit: BoxFit.cover),
                    ),
                    Positioned(
                      right: -6,
                      top: -6,
                      child: InkWell(
                        onTap: _busy ? null : () => setState(() => _photos.removeAt(i)),
                        child: const CircleAvatar(radius: 11, backgroundColor: Brand.ink, child: Icon(Icons.close, size: 14, color: Colors.white)),
                      ),
                    ),
                  ]),
                if (_photos.length < 3)
                  InkWell(
                    onTap: _busy ? null : _pickSource,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(border: Border.all(color: Brand.line, width: 1.5), borderRadius: BorderRadius.circular(10)),
                      child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.add_a_photo_outlined, color: Brand.muted),
                        SizedBox(height: 4),
                        Text('Add', style: TextStyle(fontSize: 12, color: Brand.muted, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: Text(_error!, style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600))),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: _busy ? null : _send,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Submit complaint'),
          ),
        ),
      ),
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({required this.icon, required this.title, required this.sub, required this.on, required this.onTap});
  final IconData icon;
  final String title, sub;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: on ? Brand.accentTint : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? Brand.accent : Brand.line, width: on ? 1.6 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: on ? Brand.accent : Brand.muted),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.ink)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 12, color: Brand.muted)),
          ]),
        ),
      );
}

/// One product of the order: tick it, set how many (up to what was ordered) and pick what was wrong with it.
class _LinePick extends StatelessWidget {
  const _LinePick({required this.line, required this.qty, required this.issue, required this.onQty, required this.onIssue});
  final ComplaintOrderLine line;
  final num qty;
  final String? issue;
  final ValueChanged<num>? onQty;
  final ValueChanged<String>? onIssue;

  @override
  Widget build(BuildContext context) {
    final on = qty > 0;
    final whole = line.qty == line.qty.roundToDouble();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: on ? Brand.accent : Brand.line, width: on ? 1.4 : 1),
      ),
      child: Column(children: [
        InkWell(
          onTap: onQty == null ? null : () => onQty!(on ? 0 : line.qty),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
            child: Row(children: [
              Checkbox(value: on, onChanged: onQty == null ? null : (v) => onQty!(v == true ? line.qty : 0)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: Brand.ink)),
                  Text(
                    '${_qty(line.qty)} on the order${line.price != null ? ' · ${complaintRupees(line.price!)} each' : ''}',
                    style: const TextStyle(fontSize: 12.5, color: Brand.muted),
                  ),
                ]),
              ),
              if (on && whole && line.qty > 1)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'One less',
                    onPressed: onQty == null || qty <= 1 ? null : () => onQty!(qty - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(_qty(qty), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'One more',
                    onPressed: onQty == null || qty >= line.qty ? null : () => onQty!(qty + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ]),
            ]),
          ),
        ),
        if (on)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final i in productIssues)
                  ChoiceChip(
                    label: Text(i, style: const TextStyle(fontSize: 12.5)),
                    selected: issue == i,
                    onSelected: onIssue == null ? null : (_) => onIssue!(i),
                    selectedColor: Brand.accentTint,
                    labelStyle: TextStyle(fontWeight: issue == i ? FontWeight.w700 : FontWeight.w500, color: Brand.ink),
                    side: BorderSide(color: issue == i ? Brand.accent : Brand.line),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}

String _message(Object e) {
  final s = '$e';
  // each app's ApiException prints its message; anything else is a connection problem
  final m = RegExp(r'^(?:ApiException: )?(.+)$').firstMatch(s)?.group(1) ?? s;
  return m.startsWith('Exception') || m.isEmpty ? 'Something went wrong. Please try again.' : m;
}

// ------------------------------------------------------------------ list

/// Every complaint, newest first, each with where it stands. Pull down to refresh.
class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key, required this.backend, this.title = 'My complaints', this.showCustomer = false});
  final ComplaintBackend backend;
  final String title;
  final bool showCustomer;

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  ComplaintsPage? _page;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await widget.backend.list();
      if (mounted) {
        setState(() {
          _page = p;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _page?.complaints ?? const <Complaint>[];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: _load,
        child: _page == null && _error == null
            ? const Center(child: MilkLoader())
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (_error != null) Padding(padding: const EdgeInsets.all(20), child: Text(_error!, style: const TextStyle(color: Brand.danger))),
                  if (_page != null && list.isEmpty)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 80, 24, 24),
                      child: Column(children: [
                        Icon(Icons.support_agent_outlined, size: 48, color: Brand.faint),
                        SizedBox(height: 12),
                        Text('No complaints', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.ink)),
                        SizedBox(height: 4),
                        Text('Had a problem with an order? Open the order and tap "Report a problem".', textAlign: TextAlign.center, style: TextStyle(color: Brand.muted)),
                      ]),
                    ),
                  for (final c in list) ...[
                    ComplaintTile(complaint: c, showCustomer: widget.showCustomer, onChanged: _load),
                    const Divider(height: 1, indent: 20),
                  ],
                ],
              ),
      ),
    );
  }
}

/// One complaint in a list: what it is about, the order, its products and its status.
class ComplaintTile extends StatelessWidget {
  const ComplaintTile({super.key, required this.complaint, this.showCustomer = false, this.onChanged});
  final Complaint complaint;
  final bool showCustomer;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    final who = c.party ?? c.customer;
    return InkWell(
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ComplaintDetailScreen(complaint: c)));
        onChanged?.call();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.headline, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.ink)),
              const SizedBox(height: 2),
              Text(
                [
                  if (showCustomer && who.isNotEmpty) who,
                  'Order ${c.orderRef}',
                  _date(c.createdAt),
                  if (c.raisedBy == 'officer') 'raised by you' else if (c.raisedBy == 'party') 'raised by the party',
                ].join(' · '),
                style: const TextStyle(fontSize: 12.5, color: Brand.muted),
              ),
              for (final l in c.items.take(3))
                Text(complaintLineText(l, c.category), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Brand.ink)),
              const SizedBox(height: 6),
              Text(
                c.salesReturn != null ? 'Sales return ${c.salesReturn!['number']} issued' : c.status,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _tone(c)),
              ),
            ]),
          ),
          Text(c.complaintNo, style: const TextStyle(fontSize: 12, color: Brand.muted, fontWeight: FontWeight.w600)),
          const Icon(Icons.chevron_right, color: Brand.faint),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ detail

/// One complaint followed to the end: the steps, the latest word from us, the refund or sales return, and what was reported.
class ComplaintDetailScreen extends StatelessWidget {
  const ComplaintDetailScreen({super.key, required this.complaint, this.justRaised = false});
  final Complaint complaint;
  final bool justRaised;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    final money = c.refund ?? c.salesReturn;
    Widget band() => Container(height: 8, color: Brand.surface);
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(k, style: const TextStyle(color: Brand.muted, fontSize: 14))),
            Expanded(child: Text(v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Brand.ink, height: 1.4))),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: Text('Complaint ${c.complaintNo}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (justRaised)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text('Thanks - we have your complaint.', style: TextStyle(fontWeight: FontWeight.w700, color: Brand.veg)),
                ),
              Text(c.status, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.4, color: _tone(c))),
              if (c.detail != null) ...[
                const SizedBox(height: 4),
                Text(c.detail!, style: const TextStyle(fontSize: 14.5, color: Brand.muted, fontWeight: FontWeight.w500, height: 1.4)),
              ],
              const SizedBox(height: 20),
              _Steps(steps: c.steps, at: c.step, rejected: c.rejected, closed: c.closed),
            ]),
          ),
          if (money != null) ...[
            band(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(c.refund != null ? 'Refund' : 'Sales return', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Brand.ink)),
            ),
            if (c.refund != null) ...[
              row('Amount', complaintRupees((c.refund!['value'] as num?) ?? 0)),
              if (c.refund!['mode'] != null) row('Paid by', '${c.refund!['mode']}'),
              if (c.refund!['ref'] != null) row('Reference', '${c.refund!['ref']}'),
              if (c.refund!['date'] != null) row('Date', '${c.refund!['date']}'),
            ] else ...[
              row('Number', '${c.salesReturn!['number']}'),
              row('Amount', complaintRupees((c.salesReturn!['value'] as num?) ?? 0)),
              if (c.salesReturn!['date'] != null) row('Date', '${c.salesReturn!['date']}'),
            ],
          ],
          band(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text('What was reported', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Brand.ink)),
          ),
          row('Order', c.orderRef),
          if ((c.party ?? c.customer).isNotEmpty) row('Customer', c.party ?? c.customer),
          if (c.isService) row('Problem', c.issue ?? c.category),
          if (!c.isService && c.items.isNotEmpty) row('Products', c.items.map((l) => complaintLineText(l, c.category)).join('\n')),
          if (c.claimValue > 0) row('Value', complaintRupees(c.claimValue)),
          row('Raised on', _date(c.createdAt)),
          if (c.photos > 0) row('Photos', '${c.photos} sent'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(c.description, style: const TextStyle(fontSize: 14, color: Brand.ink, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.steps, required this.at, required this.rejected, required this.closed});
  final List<String> steps;
  final int at;
  final bool rejected;
  final bool closed;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var i = 0; i < steps.length; i++)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: rejected && i == at ? Brand.danger : (i <= at || closed ? Brand.veg : Colors.white),
                border: Border.all(color: rejected && i == at ? Brand.danger : (i <= at || closed ? Brand.veg : Brand.line), width: 2),
              ),
              child: i <= at || closed ? Icon(rejected && i == at ? Icons.close : Icons.check, size: 12, color: Colors.white) : null,
            ),
            if (i < steps.length - 1) Container(width: 2, height: 22, color: i < at || closed ? Brand.veg : Brand.line),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              rejected && i == at ? 'Not accepted' : steps[i],
              style: TextStyle(
                fontSize: 14,
                fontWeight: i == at ? FontWeight.w800 : FontWeight.w500,
                color: i <= at || closed ? Brand.ink : Brand.faint,
              ),
            ),
          ),
        ]),
    ]);
  }
}
