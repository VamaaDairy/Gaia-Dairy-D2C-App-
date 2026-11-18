import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../complaints.dart';
import 'account.dart';
import 'core.dart';

/// The Gaia app's side of complaints: the signed-in customer's own, through /api/shop/complaints.
class ShopComplaints implements ComplaintBackend {
  ShopComplaints(this._ref);
  final Ref _ref;

  String get _token {
    final t = _ref.read(accountProvider.notifier).token;
    if (t == null) throw ApiException('Please sign in to report a problem.');
    return t;
  }

  @override
  Future<ComplaintsPage> list() async => ComplaintsPage.fromJson(await _ref.read(apiProvider).complaints(_token));

  @override
  Future<Complaint?> raise({
    required String orderRef,
    required String category,
    required String description,
    required List<({String sku, num qty})> lines,
    required List<String> photos,
  }) async {
    final j = await _ref.read(apiProvider).raiseComplaint(_token, {
      'orderNo': orderRef,
      'category': category,
      'description': description,
      'lines': [for (final l in lines) {'sku': l.sku, 'qty': l.qty}],
      'photos': photos,
    });
    final c = j['complaint'];
    return c is Map<String, dynamic> ? Complaint.fromJson(c) : null;
  }
}

final complaintsProvider = Provider<ComplaintBackend>((ref) => ShopComplaints(ref));
