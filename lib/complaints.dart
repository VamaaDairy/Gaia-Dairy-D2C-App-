import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'theme.dart';
import 'milk_loader.dart';

/// Complaints about an order: raise one (what went wrong, which items, a note and up to 3 photos), see every
/// complaint and follow each one to the end - received, being checked, the decision, the refund or credit note,
/// resolved. The same screens are used by the Gaia app, Gaia Distributors and Gaia Salesforce; each app passes a
/// [ComplaintBackend] that talks to its own API (/api/shop|distributor|salesforce/complaints).

/// One line of an order the complaint can be about.
class ComplaintOrderLine {
  const ComplaintOrderLine({required this.sku, required this.name, required this.qty});
  final String sku;
  final String name;
  final num qty;
}

class ComplaintItem {
  const ComplaintItem({required this.sku, required this.name, required this.qty, required this.value});
  final String sku;
  final String name;
  final num qty;
  final num value;
  factory ComplaintItem.fromJson(Map<String, dynamic> j) =>
      ComplaintItem(sku: '${j['sku'] ?? ''}', name: '${j['name'] ?? ''}', qty: (j['qty'] as num?) ?? 0, value: (j['value'] as num?) ?? 0);
}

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
    this.refund,
    this.creditNote,
  });

  final String complaintNo;
  final String orderRef;
  final String customer;
  final DateTime createdAt;
  final String category;
  final String description;
  final List<ComplaintItem> items;
  final num claimValue;
  final int photos;
  final String status;
  final String? detail;
  final bool closed;
  final bool rejected;
  final List<String> steps;
  final int step;
  final Map<String, dynamic>? refund;
  final Map<String, dynamic>? creditNote;

  factory Complaint.fromJson(Map<String, dynamic> j) => Complaint(
        complaintNo: '${j['complaintNo']}',
        orderRef: '${j['orderRef'] ?? ''}',
        customer: '${j['customer'] ?? ''}',
        createdAt: DateTime.tryParse('${j['createdAt']}')?.toLocal() ?? DateTime.now(),
        category: '${j['category'] ?? ''}',
        description: '${j['description'] ?? ''}',
        items: [for (final e in (j['items'] as List?) ?? const []) ComplaintItem.fromJson(e as Map<String, dynamic>)],
        claimValue: (j['claimValue'] as num?) ?? 0,
        photos: (j['photos'] as num?)?.toInt() ?? 0,
        status: '${j['status'] ?? ''}',
        detail: j['detail'] as String?,
        closed: j['closed'] == true,
        rejected: j['rejected'] == true,
        steps: [for (final s in (j['steps'] as List?) ?? const []) '$s'],
        step: (j['step'] as num?)?.toInt() ?? 0,
        refund: j['refund'] as Map<String, dynamic>?,
        creditNote: j['creditNote'] as Map<String, dynamic>?,
      );
}

class ComplaintsPage {
  const ComplaintsPage({required this.categories, required this.complaints});
  final List<String> categories;
  final List<Complaint> complaints;
  factory ComplaintsPage.fromJson(Map<String, dynamic> j) => ComplaintsPage(
        categories: [for (final c in (j['categories'] as List?) ?? const []) '$c'],
        complaints: [for (final e in (j['complaints'] as List?) ?? const []) Complaint.fromJson(e as Map<String, dynamic>)],
      );
}

/// What a complaint needs from the app it runs in.
abstract class ComplaintBackend {
  Future<ComplaintsPage> list();

  /// [orderRef] is the D2C order number or the distributor order id, as the app's API expects it.
  Future<Complaint?> raise({
    required String orderRef,
    required String category,
    required String description,
    required List<({String sku, num qty})> lines,
    required List<String> photos,
  });
}

String _rupees(num v) {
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

Color _tone(Complaint c) => c.rejected ? Brand.danger : (c.closed || c.step >= 3 ? Brand.veg : Brand.warn);

// ------------------------------------------------------------------ raise

/// The form: what went wrong, which items (and how many), a description and photos.
class RaiseComplaintScreen extends StatefulWidget {
  const RaiseComplaintScreen({
    super.key,
    required this.backend,
    required this.orderRef,
    required this.orderLabel,
    required this.lines,
    this.categories = const [],
    this.forCustomer,
  });

  final ComplaintBackend backend;
  final String orderRef;
  final String orderLabel;
  final List<ComplaintOrderLine> lines;
  final List<String> categories;

  /// Set when someone raises it on a customer's behalf (a sales officer for their party).
  final String? forCustomer;

  @override
  State<RaiseComplaintScreen> createState() => _RaiseComplaintScreenState();
}

class _RaiseComplaintScreenState extends State<RaiseComplaintScreen> {
  static const _fallback = [
    'Product quality', 'Damaged / leaking pack', 'Short quantity', 'Wrong item delivered',
    'Expired / short shelf life', 'Late delivery', 'Packaging defect', 'Other',
  ];
  late List<String> _categories = widget.categories.isNotEmpty ? widget.categories : _fallback;
  String? _category;
  final _note = TextEditingController();
  final Map<String, num> _qty = {};
  final List<String> _photos = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.lines.length == 1) _qty[widget.lines.first.sku] = widget.lines.first.qty;
    if (widget.categories.isEmpty) {
      widget.backend.list().then((p) {
        if (mounted && p.categories.isNotEmpty) setState(() => _categories = p.categories);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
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

  Future<void> _send() async {
    final lines = [for (final e in _qty.entries) if (e.value > 0) (sku: e.key, qty: e.value)];
    final problem = _category == null
        ? 'Pick what went wrong.'
        : lines.isEmpty
            ? 'Pick the items the complaint is about.'
            : _note.text.trim().length < 5
                ? 'Tell us a little about the problem.'
                : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final c = await widget.backend.raise(
        orderRef: widget.orderRef,
        category: _category!,
        description: _note.text.trim(),
        lines: lines,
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

  @override
  Widget build(BuildContext context) {
    Widget head(String t, [String? sub]) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Brand.ink)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: const TextStyle(fontSize: 13, color: Brand.muted))),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: Text('Report a problem', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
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
          head('What went wrong?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in _categories)
                ChoiceChip(
                  label: Text(c),
                  selected: _category == c,
                  onSelected: _busy ? null : (_) => setState(() => _category = c),
                  selectedColor: Brand.accentTint,
                  labelStyle: TextStyle(fontWeight: _category == c ? FontWeight.w700 : FontWeight.w500, color: Brand.ink),
                  side: BorderSide(color: _category == c ? Brand.accent : Brand.line),
                  showCheckmark: false,
                ),
            ]),
          ),
          head('Which items?', 'Tick the items with the problem, and how many'),
          for (final l in widget.lines)
            _LinePick(
              line: l,
              qty: _qty[l.sku] ?? 0,
              onChanged: _busy ? null : (q) => setState(() => _qty[l.sku] = q),
            ),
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
              decoration: const InputDecoration(hintText: 'What happened? e.g. 2 packets were leaking when they arrived'),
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

class _LinePick extends StatelessWidget {
  const _LinePick({required this.line, required this.qty, required this.onChanged});
  final ComplaintOrderLine line;
  final num qty;
  final ValueChanged<num>? onChanged;

  @override
  Widget build(BuildContext context) {
    final on = qty > 0;
    final whole = line.qty == line.qty.roundToDouble();
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(on ? 0 : line.qty),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
        child: Row(children: [
          Checkbox(value: on, onChanged: onChanged == null ? null : (v) => onChanged!(v == true ? line.qty : 0)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: Brand.ink)),
              Text('${_qty(line.qty)} on the order', style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
            ]),
          ),
          if (on && whole && line.qty > 1)
            Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onChanged == null || qty <= 1 ? null : () => onChanged!(qty - 1),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(_qty(qty), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onChanged == null || qty >= line.qty ? null : () => onChanged!(qty + 1),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ]),
        ]),
      ),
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

/// One complaint in a list: number, order, what it is about and its status.
class ComplaintTile extends StatelessWidget {
  const ComplaintTile({super.key, required this.complaint, this.showCustomer = false, this.onChanged});
  final Complaint complaint;
  final bool showCustomer;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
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
              Text(c.category, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.ink)),
              const SizedBox(height: 2),
              Text(
                [
                  if (showCustomer && c.customer.isNotEmpty) c.customer,
                  'Order ${c.orderRef}',
                  _date(c.createdAt),
                ].join(' · '),
                style: const TextStyle(fontSize: 12.5, color: Brand.muted),
              ),
              const SizedBox(height: 6),
              Text(c.status, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _tone(c))),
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

/// One complaint followed to the end: the steps, the latest word from us, the refund or credit note, and what was reported.
class ComplaintDetailScreen extends StatelessWidget {
  const ComplaintDetailScreen({super.key, required this.complaint, this.justRaised = false});
  final Complaint complaint;
  final bool justRaised;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    final money = c.refund ?? c.creditNote;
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
              child: Text(c.refund != null ? 'Refund' : 'Credit note', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Brand.ink)),
            ),
            if (c.refund != null) ...[
              row('Amount', _rupees((c.refund!['value'] as num?) ?? 0)),
              if (c.refund!['mode'] != null) row('Paid by', '${c.refund!['mode']}'),
              if (c.refund!['ref'] != null) row('Reference', '${c.refund!['ref']}'),
              if (c.refund!['date'] != null) row('Date', '${c.refund!['date']}'),
            ] else ...[
              row('Number', '${c.creditNote!['number']}'),
              row('Amount', _rupees((c.creditNote!['value'] as num?) ?? 0)),
              if (c.creditNote!['date'] != null) row('Date', '${c.creditNote!['date']}'),
            ],
          ],
          band(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text('What you reported', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Brand.ink)),
          ),
          row('Order', c.orderRef),
          if (c.customer.isNotEmpty) row('Customer', c.customer),
          row('Problem', c.category),
          row('Items', c.items.map((i) => '${i.name} × ${_qty(i.qty)}').join('\n')),
          row('Value', _rupees(c.claimValue)),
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
