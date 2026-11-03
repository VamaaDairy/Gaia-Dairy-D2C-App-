/// Experiment: the gaiadairy.com look. Product photos and category icons come from the website and ship inside
/// the app (assets/site); a product is matched to its photos by name, and a category to its icon.
/// Image paths carry an `asset:` prefix so [ProductImage] knows to load them from the app instead of the network.
library;

/// Every photo of each website product, front first.
const _gallery = <String, List<String>>{
  'cow-ghee': ['assets/site/p/cow-ghee_0.png', 'assets/site/p/cow-ghee_1.jpg', 'assets/site/p/cow-ghee_2.png', 'assets/site/p/cow-ghee_3.png', 'assets/site/p/cow-ghee_4.png'],
  'cow-ghee-ceka-pack': ['assets/site/p/cow-ghee-ceka-pack_0.png'],
  'cow-milk-500ml': ['assets/site/p/cow-milk-500ml_0.png', 'assets/site/p/cow-milk-500ml_1.png'],
  'desi-ghee-ceka-pack': ['assets/site/p/desi-ghee-ceka-pack_0.png', 'assets/site/p/desi-ghee-ceka-pack_1.png', 'assets/site/p/desi-ghee-ceka-pack_2.png', 'assets/site/p/desi-ghee-ceka-pack_3.png', 'assets/site/p/desi-ghee-ceka-pack_4.png'],
  'esl-120-ml': ['assets/site/p/esl-120-ml_0.png', 'assets/site/p/esl-120-ml_1.png'],
  'gaia-dahi-cup': ['assets/site/p/gaia-dahi-cup_0.png'],
  'gaia-dahi-pouch': ['assets/site/p/gaia-dahi-pouch_0.png'],
  'gaia-doodh-toned-fat-3-0': ['assets/site/p/gaia-doodh-toned-fat-3-0_0.png'],
  'gaia-kadhi-dahi-pouch': ['assets/site/p/gaia-kadhi-dahi-pouch_0.png'],
  'gaia-malai-paneer': ['assets/site/p/gaia-malai-paneer_0.png'],
  'gaia-mango-lassi-glass-180-ml': ['assets/site/p/gaia-mango-lassi-glass-180-ml_0.png'],
  'gaia-masala-chaas-pouch-200-ml': ['assets/site/p/gaia-masala-chaas-pouch-200-ml_0.png'],
  'gaia-milk-peda': ['assets/site/p/gaia-milk-peda_0.png'],
  'gaia-premium-desi-ghee-jar': ['assets/site/p/gaia-premium-desi-ghee-jar_0.png', 'assets/site/p/gaia-premium-desi-ghee-jar_1.png', 'assets/site/p/gaia-premium-desi-ghee-jar_2.png', 'assets/site/p/gaia-premium-desi-ghee-jar_3.png', 'assets/site/p/gaia-premium-desi-ghee-jar_4.png'],
  'gaia-shahi-rabdi': ['assets/site/p/gaia-shahi-rabdi_0.png'],
  'gaia-strawberry-lassi': ['assets/site/p/gaia-strawberry-lassi_0.png'],
  'kesar-peda': ['assets/site/p/kesar-peda_0.png'],
  'lite-milk': ['assets/site/p/lite-milk_0.png', 'assets/site/p/lite-milk_1.png'],
  'mishti-doi': ['assets/site/p/mishti-doi_0.png'],
  'premium-milk': ['assets/site/p/premium-milk_0.png', 'assets/site/p/premium-milk_1.png'],
  'premium-milk-copy': ['assets/site/p/premium-milk-copy_0.png', 'assets/site/p/premium-milk-copy_1.png'],
  'shrikhand': ['assets/site/p/shrikhand_0.png'],
};

/// The website product a catalogue product is, by the words in its name (first match wins).
String? _handleFor(String name, String category) {
  final t = '$name $category'.toLowerCase();
  bool has(String w) => t.contains(w);
  // packs the website has no photo of keep their own: buckets, the ghee tin, the rabdi tray, the shrikhand
  // box of six, lychee dahi, and chaas in a glass (the website only has the pouch)
  if (has('bucket') || has(' tin') || has('tray') || has('lychee') || (has('shrikhand') && has('box')) || (has('chaas') && has('glass'))) return null;
  if (has('kadhi')) return 'gaia-kadhi-dahi-pouch';
  if (has('mishti')) return 'mishti-doi';
  if (has('shrikhand')) return 'shrikhand';
  if (has('peda')) return has('kesar') ? 'kesar-peda' : 'gaia-milk-peda';
  if (has('rabdi') || has('rabri')) return 'gaia-shahi-rabdi';
  if (has('mango')) return 'gaia-mango-lassi-glass-180-ml';
  if (has('lassi')) return 'gaia-strawberry-lassi';
  if (has('chaas') || has('chhach') || has('butter milk') || has('buttermilk')) return 'gaia-masala-chaas-pouch-200-ml';
  if (has('paneer') || has('panner')) return 'gaia-malai-paneer';
  if (has('dahi') || has('curd')) return has('cup') ? 'gaia-dahi-cup' : 'gaia-dahi-pouch';
  if (has('ghee')) {
    if (has('ceka')) return has('cow') ? 'cow-ghee-ceka-pack' : 'desi-ghee-ceka-pack';
    if (has('cow')) return 'cow-ghee';
    return 'gaia-premium-desi-ghee-jar';
  }
  if (has('gold')) return 'premium-milk-copy';
  if (has('lite')) return 'lite-milk';
  if (has('max') || has('esl')) return 'esl-120-ml';
  if (has('uht') || has('premium')) return 'premium-milk';
  if (has('cow')) return 'cow-milk-500ml';
  if (has('milk') || has('doodh')) return 'gaia-doodh-toned-fat-3-0';
  return null;
}

/// The website's photos for this product (front first), as `asset:` paths; null (keep the catalogue's own
/// photo) when the website has no photo of this exact pack.
List<String>? sitePhotos(String name, String category) {
  final h = _handleFor(name, category);
  return h == null ? null : [for (final p in _gallery[h] ?? const <String>[]) 'asset:$p'];
}

/// The website's lifestyle videos' stills ("The Purity You Can See"), by the product they show.
const siteLooks = <({String asset, String match})>[
  (asset: 'assets/site/look/cow_ghee.jpg', match: 'cow ghee'),
  (asset: 'assets/site/look/dahi.jpg', match: 'dahi'),
  (asset: 'assets/site/look/ghee_jar.jpg', match: 'ghee'),
  (asset: 'assets/site/look/chaas.jpg', match: 'chaas'),
];

/// "Why Families Choose Gaia", as on the website.
const siteWhy = <({String icon, String title, String text})>[
  (icon: 'assets/site/why/1.svg', title: 'Sourced Fresh Daily', text: 'Milk reaches our plant within hours of milking'),
  (icon: 'assets/site/why/2.png', title: '32 Quality Checks', text: 'Every batch tested for purity and safety'),
  (icon: 'assets/site/why/3.svg', title: 'Free Home Delivery', text: 'In Raipur on orders above the free-delivery amount'),
  (icon: 'assets/site/why/4.svg', title: '100% Natural', text: 'No preservatives. No adulteration.'),
];

/// The trust band's badges (white line art on navy): 32 quality checks, FSSAI, local family farms, ISO.
const siteTrust = ['assets/site/deco/trust_1.png', 'assets/site/deco/trust_2.png', 'assets/site/deco/trust_3.png', 'assets/site/deco/trust_4.png'];

/// The website's illustrated icon for a category, as an `asset:` path; null when none match.
String? siteCategoryIcon(String name) {
  final t = name.toLowerCase();
  if (t.contains('ghee')) return 'asset:assets/site/cat/ghee.png';
  if (t.contains('paneer')) return 'asset:assets/site/cat/paneer.svg';
  if (t.contains('dahi') || t.contains('curd')) return 'asset:assets/site/cat/dahi.svg';
  if (t.contains('chaas') || t.contains('butter')) return 'asset:assets/site/cat/chaas.svg';
  if (t.contains('lassi') || t.contains('beverage') || t.contains('drink')) return 'asset:assets/site/cat/lassi.svg';
  if (t.contains('dessert') || t.contains('sweet') || t.contains('peda') || t.contains('mithai')) return 'asset:assets/site/cat/dessert.svg';
  if (t.contains('milk') || t.contains('uht') || t.contains('doodh')) return 'asset:assets/site/cat/milk.svg';
  return null;
}
