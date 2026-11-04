/// The gaiadairy.com look: the website's decorative pictures that ship inside the app (assets/site). Product
/// photos and category icons are NOT here: they come from the Dashboard (Product Master) with the catalogue.
/// Image paths carry an `asset:` prefix so [ProductImage] knows to load them from the app instead of the network.
library;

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

