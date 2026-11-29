// The listing written straight into fastlane's upload folders, ready for
// `fastlane deliver` and `fastlane supply`, or for the upload action in
// .github/actions/upload_store_screenshots. Run from this folder:
//
//   flutter test test/fastlane_listing_test.dart
//
// Output goes to fastlane/screenshots/<locale>/ (App Store) and
// fastlane/metadata/android/<locale>/images/ (Google Play). fastlane uploads
// every file in a folder, so this writes one theme per locale; write the
// other theme to another root.
import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:app_deploy_screenshots_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('fastlane listing', (tester) async {
    await tester.pumpWidget(
      const ChatApp(fontFamilyFallback: [AppDeployScreenshots.emojiFontFamily]),
    );

    final listing = StoreListing(
      tester,
      output: const OutputLayout.fastlane(),
      variants: [
        ScreenshotVariant(locale: const Locale('en', 'US')),
        ScreenshotVariant(locale: const Locale('fr', 'FR')),
      ],
      statusBar: const StatusBarOverlay(),
      // Some screens keep animating; a fixed pump never waits for them.
      customPump: (t) => t.pump(const Duration(milliseconds: 100)),
    );

    await listing.screenshot('inbox');
  });
}
