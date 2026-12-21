import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';
import 'models.dart';
import 'screens/address_picker_screen.dart';
import 'store/core.dart';
import 'subscription_widgets.dart';
import 'theme.dart';

/// The phone's current location, named by the map; or why it could not be had.
Future<({PickedLocation? spot, String? problem})> phoneSpot(Api api) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return (spot: null, problem: 'Turn on the phone\'s location (GPS), or locate your home on the map.');
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return (spot: null, problem: 'Allow location for Gaia, or locate your home on the map.');
    }
    final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
    PickedLocation? named;
    try {
      named = await api.reverse(p.latitude, p.longitude);
    } catch (_) {}
    // the pin is where the phone is; the map only gives it a name
    return (spot: PickedLocation(lat: p.latitude, lng: p.longitude, address: named?.address ?? 'Your current location', pincode: named?.pincode), problem: null);
  } catch (_) {
    return (spot: null, problem: 'Could not get your location. Locate your home on the map instead.');
  }
}

/// A pin for an address form saved without one, so the map is never a must: the typed address is looked up on the
/// map and the closest match is used (one with the same pincode first). Null when nothing is found.
Future<PickedLocation?> autoSpot(Api api, {required String house, required String street, required String landmark, required String pincode}) async {
  const raipur = GeoPoint(21.2514, 81.6296);
  final pin = pincode.trim();
  final parts = [house, street, landmark, pin].map((e) => e.trim()).where((e) => e.isNotEmpty);
  // the whole address first, then without the house number and landmark (the map rarely knows those)
  for (final q in ['${parts.join(', ')}, Raipur', '${street.trim()}, $pin, Raipur', '${street.trim()}, Raipur']) {
    try {
      final s = await api.searchPlaces(q, near: raipur);
      if (s.isEmpty) continue;
      final best = s.firstWhere((p) => pin.isNotEmpty && p.address.contains(pin), orElse: () => s.first);
      return PickedLocation(lat: best.lat, lng: best.lng, address: best.address.isNotEmpty ? best.address : best.title, pincode: pin.isEmpty ? null : pin);
    } catch (_) {}
  }
  return null;
}

/// "Your location": the phone's current location, or a pin on the map. Used at sign-up and for saved addresses.
class SpotPicker extends ConsumerStatefulWidget {
  const SpotPicker({super.key, required this.spot, required this.onPicked, required this.onProblem, this.enabled = true});
  final PickedLocation? spot;
  final ValueChanged<PickedLocation> onPicked;

  /// Why the current location could not be used, to show with the form's other messages.
  final ValueChanged<String?> onProblem;
  final bool enabled;

  @override
  ConsumerState<SpotPicker> createState() => _SpotPickerState();
}

class _SpotPickerState extends ConsumerState<SpotPicker> {
  bool _locating = false;

  /// The pin from the phone's GPS, without opening the map.
  Future<void> _current() async {
    setState(() => _locating = true);
    widget.onProblem(null);
    final r = await phoneSpot(ref.read(apiProvider));
    if (!mounted) return;
    setState(() => _locating = false);
    if (r.spot != null) widget.onPicked(r.spot!);
    if (r.problem != null) widget.onProblem(r.problem);
  }

  Future<void> _onMap() async {
    final p = await Navigator.of(context).push<PickedLocation>(MaterialPageRoute(builder: (_) => AddressPickerScreen(initial: widget.spot)));
    if (p != null && mounted) widget.onPicked(p);
  }

  @override
  Widget build(BuildContext context) {
    final spot = widget.spot, off = !widget.enabled || _locating;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Your location', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      const Text('Found from your address when you save. To be exact, locate your home on the map.', style: TextStyle(color: Brand.muted, fontSize: 13.5)),
      const SizedBox(height: 12),
      if (spot != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_circle_rounded, color: Brand.veg, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(spot.address, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35))),
          ]),
        ),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: off ? null : _current,
            icon: _locating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Current location'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(onPressed: off ? null : _onMap, icon: const Icon(Icons.map_outlined, size: 18), label: const Text('Locate on map')),
        ),
      ]),
    ]);
  }
}

/// A past date that may be left empty (date of birth, marriage anniversary).
class OptionalDateField extends StatelessWidget {
  const OptionalDateField({super.key, required this.label, required this.icon, required this.value, required this.onChanged, this.yearsBack = 25, this.enabled = true});
  final String label;
  final IconData icon;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  /// where the calendar opens when nothing is chosen yet
  final int yearsBack;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: value ?? DateTime(now.year - yearsBack, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: label,
    );
    if (d != null) onChanged(d);
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: enabled ? () => _pick(context) : null,
        borderRadius: BorderRadius.circular(Brand.radius),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            labelText: '$label (optional)',
            prefixIcon: Icon(icon),
            suffixIcon: value == null ? null : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded, size: 18), onPressed: enabled ? () => onChanged(null) : null),
          ),
          child: Text(value == null ? '' : '${value!.day} ${monthShort[value!.month - 1]} ${value!.year}'),
        ),
      );
}

/// A form's message in red, above its button; nothing when there is none.
class FormProblem extends StatelessWidget {
  const FormProblem(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFDECEE), borderRadius: BorderRadius.circular(12)),
          child: Text(message!, style: const TextStyle(color: Color(0xFFB3202D), fontWeight: FontWeight.w600)),
        );
}
