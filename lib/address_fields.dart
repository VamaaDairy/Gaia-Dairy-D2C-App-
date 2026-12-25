import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'api.dart';
import 'form_parts.dart';
import 'models.dart';
import 'screens/address_picker_screen.dart';
import 'store/core.dart';
import 'store/map.dart';
import 'theme.dart';

/// Where an address's pin came from. One found from the typed text follows the text; a match the customer chose (or a
/// saved pin) holds until the street changes; one they set (current location, or the map) until the street names
/// another place.
enum PinFrom { typed, chosen, phone, map, saved }

/// An address being filled in, at sign-up or under Saved addresses: the text, and the pin that goes with it.
class AddressDraft extends ChangeNotifier {
  AddressDraft({SavedAddress? was})
      : house = TextEditingController(text: was?.houseNo),
        // an address from before has only one line of text: it starts in the street field
        street = TextEditingController(text: was == null ? '' : _cut(was.street.isNotEmpty ? was.street : was.address)),
        landmark = TextEditingController(text: was?.landmark),
        pincode = TextEditingController(text: was?.pincode) {
    if (was?.lat != null && was?.lng != null) {
      spot = PickedLocation(lat: was!.lat!, lng: was.lng!, address: was.address);
      from = PinFrom.saved;
    }
    _street = street.text;
    _pincode = pincode.text;
  }

  final TextEditingController house, street, landmark, pincode;
  PickedLocation? spot;
  PinFrom? from;

  /// Looking the typed address up on the map.
  bool finding = false;

  /// The typed address was looked up and nothing matched.
  bool notFound = false;

  /// The customer said the pin is right (see [unsure]).
  bool _confirmed = false;

  String _street = '', _pincode = '';
  String _placedStreet = ''; // the street when the pin was set
  String? _autoStreet, _autoPincode; // what we filled in ourselves, so it may be replaced
  int _ask = 0;
  bool _gone = false;

  static String _cut(String s, [int n = 120]) => s.length <= n ? s : s.substring(0, n);

  /// The first thing still missing, or null. The house number is always needed, however the place was chosen.
  String? get problem {
    if (street.text.trim().length < 3) return 'Use your current location, or enter your street, society or colony.';
    if (!isRaipurPincode(pincode.text)) return 'Enter a Raipur pincode (4920xx). We deliver only in Raipur.';
    if (house.text.trim().isEmpty) return 'Enter your flat or house number.';
    return null;
  }

  /// The street is written like the pin's own address. True too when either names no place, so nothing says otherwise.
  bool get _streetFitsPin {
    final at = spot!.address;
    if (streetOf(at).isEmpty || !namesPlace(street.text)) return true;
    return streetMatch(PlaceSuggestion(title: '', address: at, lat: spot!.lat, lng: spot!.lng), street.text) > 0;
  }

  /// The pin may not be the customer's door, so they are asked before it is used: it was only guessed from the typed
  /// text, or it is the phone's location while the street names another place.
  bool get unsure => spot != null && !_confirmed && (from == PinFrom.typed || (from == PinFrom.phone && !_streetFitsPin));

  void confirm() {
    _confirmed = true;
    notifyListeners();
  }

  /// The street or pincode was typed: a pin that came from the old text no longer holds.
  /// True when something really changed (a moved cursor is not a change).
  bool typed() {
    if (street.text == _street && pincode.text == _pincode) return false;
    final newStreet = street.text != _street;
    _street = street.text;
    _pincode = pincode.text;
    if (newStreet) _confirmed = false;
    if (from == PinFrom.typed || (newStreet && (from == PinFrom.chosen || from == PinFrom.saved))) {
      spot = null;
      from = null;
    }
    _ask++; // an answer still on its way is for the old text
    finding = false;
    notFound = false;
    notifyListeners();
    return true;
  }

  /// Puts the pin at [p] and fills in the street and pincode it knows, never over what the customer typed.
  void place(PickedLocation p, PinFrom by, {bool replaceStreet = false}) {
    spot = p;
    from = by;
    _confirmed = false;
    _ask++;
    finding = false;
    notFound = false;
    final s = _cut(streetOf(p.address)), pin = p.pincode ?? pincodeIn(p.address);
    if (s.length >= 3 && (replaceStreet || street.text.trim().isEmpty || street.text == _autoStreet)) street.text = _autoStreet = s;
    if (pin != null && isRaipurPincode(pin) && (pincode.text.trim().isEmpty || pincode.text == _autoPincode)) pincode.text = _autoPincode = pin;
    _street = _placedStreet = street.text;
    _pincode = pincode.text;
    notifyListeners();
  }

  /// Finds the typed address on the map when there is no pin yet, or when the street was changed to another place than
  /// the pin's. True when there is a pin; it may still have to be confirmed ([unsure]).
  Future<bool> find(Api api) async {
    if ((from == PinFrom.phone || from == PinFrom.map) && street.text != _placedStreet && !_confirmed && !_streetFitsPin) {
      spot = null;
      from = null;
    }
    if (spot != null) return true;
    if (street.text.trim().length < 3) return false;
    final ask = ++_ask;
    finding = true;
    notFound = false;
    notifyListeners();
    final p = await autoSpot(api, street: street.text, landmark: landmark.text, pincode: pincode.text);
    if (_gone || ask != _ask) return spot != null;
    finding = false;
    notFound = p == null;
    if (p != null) {
      spot = p;
      from = PinFrom.typed;
      _confirmed = false;
    }
    notifyListeners();
    return p != null;
  }

  Map<String, dynamic> toJson() => {
        'houseNo': house.text.trim(),
        'street': street.text.trim(),
        'landmark': landmark.text.trim(),
        'pincode': pincode.text.trim(),
        'lat': spot?.lat,
        'lng': spot?.lng,
      };

  static const askPlace = 'Check the pin on the map: tap “Yes, this is right”, or move the pin to your door.';
  static const noMatch = 'We could not find this address. Pick one from the list, use your current location, or locate it on the map.';

  @override
  void dispose() {
    _gone = true;
    for (final c in [house, street, landmark, pincode]) {
      c.dispose();
    }
    super.dispose();
  }
}

/// The street part of a map address: "MiG 51, Shankar Nagar, Raipur, Chhattisgarh, 492004, India" -> "MiG 51, Shankar Nagar".
String streetOf(String address) {
  if (address.startsWith('Pinned location')) return ''; // only its coordinates are known
  final seen = <String>{};
  return address
      .split(',')
      .map((e) => e.replaceAll(RegExp(r'\b[1-9]\d{5}\b'), '').trim())
      .where((e) => e.isNotEmpty && !const {'raipur', 'chhattisgarh', 'india', 'your current location'}.contains(e.toLowerCase()) && seen.add(e.toLowerCase()))
      .join(', ');
}

/// The address form: the current location first, else the typed address (found on the map while typing), and the map
/// itself last. Any one of them sets the place; the house number is asked for every time.
class AddressFields extends ConsumerStatefulWidget {
  const AddressFields({super.key, required this.draft, required this.onProblem, this.enabled = true});
  final AddressDraft draft;

  /// What went wrong, to show with the form's button; null clears it.
  final ValueChanged<String?> onProblem;
  final bool enabled;

  @override
  ConsumerState<AddressFields> createState() => _AddressFieldsState();
}

class _AddressFieldsState extends ConsumerState<AddressFields> {
  static const _raipur = GeoPoint(21.2514, 81.6296);

  final _streetFocus = FocusNode();
  Timer? _wait;
  List<PlaceSuggestion> _matches = [];
  bool _locating = false;

  AddressDraft get _d => widget.draft;

  @override
  void initState() {
    super.initState();
    _d.addListener(_redraw);
    _streetFocus.addListener(_streetLeft);
    ref.read(mapProvider.notifier).load();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _d.removeListener(_redraw);
    _streetFocus.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  /// Done with the street: whatever was typed is looked up, so its place shows before saving.
  void _streetLeft() {
    if (_streetFocus.hasFocus) return;
    _wait?.cancel();
    if (_matches.isNotEmpty) setState(() => _matches = []);
    _d.find(ref.read(apiProvider));
  }

  void _typedStreet(String _) {
    widget.onProblem(null);
    if (!_d.typed()) return;
    _wait?.cancel();
    final q = _d.street.text.trim();
    if (q.length < 3) return setState(() => _matches = []);
    _wait = Timer(const Duration(milliseconds: 400), () async {
      List<PlaceSuggestion> r = [];
      try {
        r = await ref.read(apiProvider).searchPlaces('$q, Raipur', near: _raipur);
      } catch (_) {}
      // only for the text it was asked for, and only while it is still being typed
      if (mounted && _streetFocus.hasFocus && _d.street.text.trim() == q) setState(() => _matches = r.take(4).toList());
    });
  }

  void _typedPincode(String v) {
    widget.onProblem(null);
    if (!_d.typed() || v.length < 6) return;
    // the number pad has no "done" key on an iPhone: the last digit closes it
    FocusScope.of(context).unfocus();
    _d.find(ref.read(apiProvider));
  }

  Future<void> _choose(PlaceSuggestion s) async {
    final at = PickedLocation(lat: s.lat, lng: s.lng, address: s.address.isEmpty ? s.title : s.address);
    final pin = pincodeIn(at.address);
    if (pin != null && !isRaipurPincode(pin)) return widget.onProblem(_outside(pin));
    _wait?.cancel();
    setState(() => _matches = []);
    _d.place(at, PinFrom.chosen, replaceStreet: true);
    FocusScope.of(context).unfocus();
    if (_d.pincode.text.trim().isNotEmpty) return;
    // the match did not name its pincode: ask the map for it
    try {
      final r = await ref.read(apiProvider).reverse(s.lat, s.lng);
      if (mounted && r?.pincode != null && identical(_d.spot, at)) {
        _d.place(PickedLocation(lat: at.lat, lng: at.lng, address: at.address, pincode: r!.pincode), PinFrom.chosen);
      }
    } catch (_) {}
  }

  static String _outside(String pin) => 'That place is outside Raipur ($pin). We deliver only in Raipur.';

  /// A place the customer set themselves; refused right away when it is outside Raipur.
  void _set(PickedLocation p, PinFrom by) {
    final pin = p.pincode ?? pincodeIn(p.address);
    if (pin != null && !isRaipurPincode(pin)) return widget.onProblem(_outside(pin));
    widget.onProblem(null);
    _d.place(p, by);
  }

  Future<void> _current() async {
    FocusScope.of(context).unfocus();
    setState(() => _locating = true);
    widget.onProblem(null);
    final r = await phoneSpot(ref.read(apiProvider));
    if (!mounted) return;
    setState(() => _locating = false);
    if (r.spot != null) return _set(r.spot!, PinFrom.phone);
    widget.onProblem(r.problem);
  }

  Future<void> _onMap() async {
    FocusScope.of(context).unfocus();
    final p = await Navigator.of(context).push<PickedLocation>(MaterialPageRoute(builder: (_) => AddressPickerScreen(initial: _d.spot)));
    if (p != null && mounted) _set(p, PinFrom.map);
  }

  Widget _field(TextEditingController c, String label, IconData icon,
          {FocusNode? focus, ValueChanged<String>? onChanged, TextInputType? type, int? max, String? helper, List<String> hints = const [], TextInputAction action = TextInputAction.next}) =>
      TextField(
        controller: c,
        focusNode: focus,
        enabled: widget.enabled,
        keyboardType: type,
        maxLength: max,
        autofillHints: hints,
        textCapitalization: type == null ? TextCapitalization.words : TextCapitalization.none,
        textInputAction: action,
        scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
        onChanged: onChanged ?? (_) => widget.onProblem(null),
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), helperText: helper, helperMaxLines: 2, counterText: ''),
      );

  @override
  Widget build(BuildContext context) {
    final off = !widget.enabled || _locating;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        onPressed: off ? null : _current,
        icon: _locating
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
            : const Icon(Icons.my_location_rounded, size: 20),
        label: Text(_locating ? 'Finding you…' : 'Use my current location'),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Expanded(child: Divider()),
          Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('or type your address', style: TextStyle(color: Brand.muted, fontSize: 13.5))),
          Expanded(child: Divider()),
        ]),
      ),
      _field(_d.street, 'Street, society or colony', Icons.signpost_outlined,
          focus: _streetFocus, onChanged: _typedStreet, max: 120, hints: const [AutofillHints.streetAddressLine2]),
      for (final s in _matches)
        InkWell(
          onTap: () => _choose(s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Row(children: [
              const Icon(Icons.place_outlined, size: 20, color: Brand.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  Text(s.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        ),
      const SizedBox(height: 12),
      _field(_d.pincode, 'Pincode', Icons.pin_drop_outlined,
          onChanged: _typedPincode, type: TextInputType.number, max: 6, helper: 'We deliver only in Raipur, Chhattisgarh.', hints: const [AutofillHints.postalCode]),
      _Found(
        draft: _d,
        onAdjust: off ? null : _onMap,
        onRight: off
            ? null
            : () {
                widget.onProblem(null);
                _d.confirm();
              },
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: off ? null : _onMap,
          icon: const Icon(Icons.map_outlined, size: 18),
          label: Text(_d.spot == null ? 'Locate on the map instead' : 'Move the pin on the map'),
        ),
      ),
      const SizedBox(height: 10),
      _field(_d.house, 'Flat / house no.', Icons.home_outlined,
          max: 60, helper: 'Always needed, so we reach the right door.', hints: const [AutofillHints.streetAddressLine1]),
      const SizedBox(height: 12),
      _field(_d.landmark, 'Landmark (optional)', Icons.place_outlined, max: 80, action: TextInputAction.done),
    ]);
  }
}

/// What the map made of the address: looking, found (named, with a small map; asked about when it may be wrong), or not found.
class _Found extends StatelessWidget {
  const _Found({required this.draft, required this.onAdjust, required this.onRight});
  final AddressDraft draft;
  final VoidCallback? onAdjust, onRight;

  @override
  Widget build(BuildContext context) {
    final spot = draft.spot;
    if (draft.finding) {
      return const Padding(
        padding: EdgeInsets.only(top: 14),
        child: Row(children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
          SizedBox(width: 10),
          Text('Finding it on the map…', style: TextStyle(color: Brand.muted)),
        ]),
      );
    }
    if (spot == null) {
      return draft.notFound
          ? const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.location_off_outlined, color: Brand.warn, size: 20),
                SizedBox(width: 8),
                Expanded(child: Text(AddressDraft.noMatch, style: TextStyle(color: Brand.warn, fontWeight: FontWeight.w600, height: 1.35))),
              ]),
            )
          : const SizedBox.shrink();
    }
    final unsure = draft.unsure;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(unsure ? Icons.help_rounded : Icons.check_circle_rounded, color: unsure ? Brand.warn : Brand.veg, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                unsure
                    ? 'Is this the right place?'
                    : switch (draft.from) {
                        PinFrom.phone => 'Your current location',
                        PinFrom.map => 'Set on the map',
                        PinFrom.saved => 'Saved location',
                        PinFrom.typed => 'Closest match on the map',
                        _ => 'Found on the map',
                      },
                style: TextStyle(fontWeight: FontWeight.w800, color: unsure ? Brand.warn : Brand.veg),
              ),
              const SizedBox(height: 2),
              Text(spot.address, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35)),
              if (unsure)
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Text('We deliver to the pin. If it is not at your door, move it on the map.', style: TextStyle(color: Brand.muted, fontSize: 13)),
                ),
            ]),
          ),
        ]),
        _MiniMap(spot: spot, onTap: onAdjust),
        if (unsure)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(onPressed: onRight, icon: const Icon(Icons.check_rounded, size: 20), label: const Text('Yes, this is right')),
            ),
          ),
      ]),
    );
  }
}

/// A still map with the pin on it, to check the place at a glance; a tap opens the full map. Nothing while maps are off.
class _MiniMap extends ConsumerStatefulWidget {
  const _MiniMap({required this.spot, required this.onTap});
  final PickedLocation spot;
  final VoidCallback? onTap;

  @override
  ConsumerState<_MiniMap> createState() => _MiniMapState();
}

class _MiniMapState extends ConsumerState<_MiniMap> {
  MapLibreMapController? _map;

  LatLng get _at => LatLng(widget.spot.lat, widget.spot.lng);

  @override
  void didUpdateWidget(_MiniMap old) {
    super.didUpdateWidget(old);
    if (old.spot.lat != widget.spot.lat || old.spot.lng != widget.spot.lng) _map?.moveCamera(CameraUpdate.newLatLngZoom(_at, 15.5));
  }

  @override
  Widget build(BuildContext context) {
    final map = ref.watch(mapProvider);
    if (!map.enabled) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Brand.radius),
          child: SizedBox(
            height: 130,
            child: IgnorePointer(
              child: Stack(alignment: Alignment.center, children: [
                MapLibreMap(
                  styleString: map.styleUrl,
                  initialCameraPosition: CameraPosition(target: _at, zoom: 15.5),
                  compassEnabled: false,
                  scrollGesturesEnabled: false,
                  zoomGesturesEnabled: false,
                  rotateGesturesEnabled: false,
                  tiltGesturesEnabled: false,
                  onMapCreated: (c) => _map = c,
                ),
                // its tip, not its middle, is on the spot
                const Padding(padding: EdgeInsets.only(bottom: 34), child: Icon(Icons.location_on_rounded, size: 38, color: Brand.accent)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A form page: scrolls, its button stays above the keyboard, and a tap or a drag outside the fields closes the keyboard.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.children, required this.bottom});
  final List<Widget> children;
  final Widget bottom;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
          bottom,
        ]),
      );
}
