import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api.dart';
import '../models.dart';
import 'account.dart';
import 'core.dart';

/// The customer's saved addresses, the main one first. Null until loaded.
class AddressBook {
  const AddressBook({this.list, this.error});
  final List<SavedAddress>? list;
  final String? error;

  SavedAddress? get main {
    for (final a in list ?? const <SavedAddress>[]) {
      if (a.isMain) return a;
    }
    return null;
  }

  SavedAddress? byId(int? id) {
    for (final a in list ?? const <SavedAddress>[]) {
      if (a.id == id) return a;
    }
    return null;
  }
}

final addressesProvider = NotifierProvider<AddressStore, AddressBook>(AddressStore.new);

class AddressStore extends Notifier<AddressBook> {
  Api get _api => ref.read(apiProvider);

  String get _token {
    final t = ref.read(vaultProvider).read(TokenVault.customer);
    if (t == null) throw ApiException('Please sign in again.');
    return t;
  }

  @override
  AddressBook build() {
    // a different customer (or none): forget the last one's addresses
    ref.watch(accountProvider.select((a) => a.signedIn));
    return const AddressBook();
  }

  Future<void> _set(List<SavedAddress> l) async {
    state = AddressBook(list: l);
    final m = state.main;
    if (m != null) await ref.read(accountProvider.notifier).mainAddress(m);
  }

  Future<void> load() async {
    try {
      await _set(await _api.addresses(_token));
    } on ApiException catch (e) {
      state = AddressBook(list: state.list, error: e.message);
    } catch (_) {
      state = AddressBook(list: state.list, error: 'Could not load your addresses.');
    }
  }

  /// Saves a new address, or changes [id]. Throws [ApiException] with the reason (e.g. outside Raipur).
  Future<SavedAddress> save(Map<String, dynamic> body, {int? id}) async {
    final r = await _api.saveAddress(_token, body, id: id);
    await _set(r.all);
    return r.saved;
  }

  Future<void> remove(int id) async => _set(await _api.removeAddress(_token, id));
}
