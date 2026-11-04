import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'config.dart';
import 'payments.dart';
import 'push.dart';
import 'screens/home_screen.dart';
import 'store/core.dart';
import 'store/push.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // the app is designed for an upright phone: rotating the phone does not squeeze it into a short, wide screen
  unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
  // the bundled typeface's licence shows in the app's licences page
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Plus Jakarta Sans'], await rootBundle.loadString('assets/fonts/PlusJakartaSans-OFL.txt'));
  });
  runApp(const SplashScreen());
  // notifications come up alongside; the permission prompt must not hold the app up
  unawaited(Push.init());
  // keep the opening screen up for a beat even when startup is instant
  final minSplash = Future<void>.delayed(const Duration(milliseconds: 1500));
  // a startup failure should say what broke instead of leaving the launch logo up
  try {
    final prefs = await SharedPreferences.getInstance();
    final vault = await TokenVault.open(prefs);
    await minSplash;
    runApp(GaiaApp(prefs: prefs, vault: vault));
  } catch (e, st) {
    runApp(MaterialApp(home: Scaffold(body: SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: SingleChildScrollView(child: Text('Gaia could not start.\n\n$e\n\n$st')))))));
  }
}

/// Opening screen: the Gaia logo on the dairy doodle pattern.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Brand.page,
      child: Image(image: AssetImage('assets/images/splash.jpg'), fit: BoxFit.cover),
    );
  }
}

/// Makes every screen fit any device. On a tablet (or a phone turned sideways wider than a phone) the
/// app stays a phone-width column in the middle, so the layouts made for phones keep their proportions;
/// the screen size it reports is that column's, since screens size their cards from it. A very large
/// system font is capped so text grows but layouts don't break.
class FitScreen extends StatelessWidget {
  const FitScreen({super.key, required this.child});
  final Widget child;

  static const maxWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final scaled = mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.25));
    if (mq.size.width <= maxWidth) return MediaQuery(data: scaled, child: child);
    final side = (mq.size.width - maxWidth) / 2;
    EdgeInsets inColumn(EdgeInsets p) =>
        p.copyWith(left: (p.left - side).clamp(0.0, maxWidth), right: (p.right - side).clamp(0.0, maxWidth));
    return ColoredBox(
      // cream all the way to the edges on a tablet too
      color: Brand.page,
      child: Center(
        child: Container(
          width: maxWidth,
          decoration: const BoxDecoration(color: Brand.page, boxShadow: [BoxShadow(color: Color(0x14111827), blurRadius: 24)]),
          child: MediaQuery(
            // the system bars only touch the column where they overlap it
            data: scaled.copyWith(size: Size(maxWidth, mq.size.height), padding: inColumn(mq.padding), viewPadding: inColumn(mq.viewPadding)),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The app's stores (Riverpod) wrap everything; prefs and tokens are opened before it starts so
/// every store restores instantly.
class GaiaApp extends StatelessWidget {
  const GaiaApp({super.key, required this.prefs, required this.vault, this.api, this.checkout});
  final SharedPreferences prefs;
  final TokenVault vault;

  /// Swap in a fake backend for tests.
  final Api? api;

  /// Swap in a fake Easebuzz checkout for tests.
  final OpenCheckout? checkout;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        vaultProvider.overrideWithValue(vault),
        if (api != null) apiProvider.overrideWithValue(api!),
        if (checkout != null) checkoutProvider.overrideWithValue(checkout!),
      ],
      child: MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // registers this phone's push token for whoever is signed in
        builder: (context, child) => Consumer(builder: (_, ref, __) {
          ref.watch(pushSyncProvider);
          return FitScreen(child: child ?? const SizedBox.shrink());
        }),
        home: const HomeShell(),
      ),
    );
  }
}
