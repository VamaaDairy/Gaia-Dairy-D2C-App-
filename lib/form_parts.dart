import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';
import 'models.dart';
import 'subscription_widgets.dart';
import 'theme.dart';

/// The phone's current location, named by the map; or why it could not be had.
Future<({PickedLocation? spot, String? problem})> phoneSpot(Api api) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return (spot: null, problem: 'Turn on the phone\'s location (GPS), or type your address.');
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return (spot: null, problem: 'Allow location for Gaia, or type your address.');
    }
    final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
    PickedLocation? named;
    try {
      named = await api.reverse(p.latitude, p.longitude);
    } catch (_) {}
    // the pin is where the phone is; the map only gives it a name
    return (spot: PickedLocation(lat: p.latitude, lng: p.longitude, address: named?.address ?? 'Your current location', pincode: named?.pincode), problem: null);
  } catch (_) {
    return (spot: null, problem: 'Could not get your location. Type your address instead.');
  }
}

/// A Raipur-style pincode inside an address, or null.
String? pincodeIn(String address) => RegExp(r'\b[1-9]\d{5}\b').firstMatch(address)?.group(0);

/// Words in an address that say nothing about which place it is.
const _plainWords = {'vihar', 'park', 'para', 'gali', 'marg', 'main', 'city', 'garden', 'enclave', 'complex', 'apartment', 'apartments', 'residency', 'heights', 'nagar', 'colony', 'road', 'street', 'society', 'lane', 'ward', 'sector', 'phase', 'near', 'opposite', 'behind', 'chowk', 'raipur', 'chhattisgarh', 'india', 'house', 'flat', 'block'};

String _squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// The words of a typed street that name a place.
Iterable<String> _naming(String street) =>
    street.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.length >= 3 && !_plainWords.contains(w) && !RegExp(r'^\d+$').hasMatch(w));

/// Whether [street] names a place at all ("Lane 4" does not).
bool namesPlace(String street) => _naming(street).isNotEmpty;

/// How well [p] is the typed [street]: 0 not at all, 1 a naming word matches, 2 all of them do. It has to share a word that names a place, spaces and capitals aside
/// ("Shankarnagar" is "Shankar Nagar"), so an unknown street is not pinned somewhere else in the city.
int streetMatch(PlaceSuggestion p, String street) {
  final found = _squash('${p.title} ${p.address}');
  final words = _naming(street).toList();
  if (words.isEmpty) return _squash(street).length >= 3 && found.contains(_squash(street)) ? 2 : 0;
  final hits = words.where(found.contains).length;
  return hits == 0 ? 0 : (hits == words.length ? 2 : 1);
}

/// The pin for a typed address, so the map is never a must: it is looked up and the closest match is used. It has to
/// have the street's whole name and no other pincode; one that names the same pincode comes first. Null when there is none.
Future<PickedLocation?> autoSpot(Api api, {required String street, required String landmark, required String pincode}) async {
  const raipur = GeoPoint(21.2514, 81.6296);
  final pin = pincode.trim();
  // with the landmark and pincode first, then without (the map rarely knows a landmark)
  final asks = {
    [street, landmark, pin, 'Raipur'].map((e) => e.trim()).where((e) => e.isNotEmpty).join(', '),
    [street, pin, 'Raipur'].map((e) => e.trim()).where((e) => e.isNotEmpty).join(', '),
    '${street.trim()}, Raipur',
  };
  for (final q in asks) {
    try {
      PlaceSuggestion? best;
      var top = 0;
      for (final p in await api.searchPlaces(q, near: raipur)) {
        final itsPin = pincodeIn(p.address);
        if (streetMatch(p, street) < 2 || (itsPin != null && (pin.isEmpty ? !isRaipurPincode(itsPin) : itsPin != pin))) continue;
        final score = itsPin != null && itsPin == pin ? 2 : 1;
        if (score > top) {
          top = score;
          best = p;
        }
      }
      if (best == null) continue;
      return PickedLocation(lat: best.lat, lng: best.lng, address: best.address.isNotEmpty ? best.address : best.title, pincode: pin.isEmpty ? null : pin);
    } catch (_) {}
  }
  return null;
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
