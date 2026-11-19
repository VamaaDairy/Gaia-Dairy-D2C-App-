import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../store/core.dart';
import '../theme.dart';
import '../ui.dart';
import '../milk_loader.dart';

/// Account > Delivery spot photos: the customer's own photos of the gate, door or building (optional), so the delivery
/// partner finds the place. Each one is kept on Gaia's server in the customer's folder.
class DeliverySpotPhotoScreen extends ConsumerStatefulWidget {
  const DeliverySpotPhotoScreen({super.key});

  @override
  ConsumerState<DeliverySpotPhotoScreen> createState() => _DeliverySpotPhotoScreenState();
}

class _DeliverySpotPhotoScreenState extends ConsumerState<DeliverySpotPhotoScreen> {
  List<Map<String, dynamic>>? _photos;
  bool _busy = false;
  String? _error;

  String get _token => ref.read(vaultProvider).read(TokenVault.customer) ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(apiProvider).deliverySpotPhotos(_token);
      if (mounted) setState(() => _photos = p);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load your photos. Pull down to try again.');
    }
  }

  Future<void> _add(ImageSource source) async {
    setState(() => _error = null);
    try {
      final f = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 75);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 3500000) {
        setState(() => _error = 'That photo is too large. Try another one.');
        return;
      }
      setState(() => _busy = true);
      await ref.read(apiProvider).addDeliverySpotPhoto(_token, base64Encode(bytes));
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Photo saved')));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the ${source == ImageSource.camera ? 'camera' : 'photos'}. Check the app\'s permissions.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pick() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () {
            Navigator.pop(ctx);
            _add(ImageSource.camera);
          }),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from photos'), onTap: () {
            Navigator.pop(ctx);
            _add(ImageSource.gallery);
          }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiProvider);
    final photos = _photos;
    return Scaffold(
      appBar: AppBar(title: const Text('Delivery spot photos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _pick,
        icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Icon(Icons.add_a_photo_outlined),
        label: Text(_busy ? 'Saving…' : 'Add photo'),
      ),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
          const Text('Optional. A photo of your gate, door or building helps our delivery partner find you quickly.',
              style: TextStyle(color: Brand.muted, fontSize: 13.5, height: 1.4)),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600))),
          const SizedBox(height: 14),
          if (photos == null && _error == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: MilkLoader()))
          else if (photos != null && photos.isEmpty)
            const EmptyState(icon: Icons.home_outlined, title: 'No photo yet', message: 'Tap Add photo to take one of your gate or door.')
          else if (photos != null)
            for (final p in photos)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Brand.radius),
                  child: Stack(children: [
                    Image.network(api.absoluteUrl(p['url'] as String), headers: api.authHeaders(_token), fit: BoxFit.cover, width: double.infinity, height: 220,
                        errorBuilder: (_, __, ___) => Container(height: 220, color: Brand.surface, alignment: Alignment.center, child: const Icon(Icons.broken_image_outlined, color: Brand.muted))),
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                        child: Text(_when(p['at'] as String?), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ]),
                ),
              ),
        ]),
      ),
    );
  }

  static String _when(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${m[t.month - 1]} ${t.year}';
  }
}
