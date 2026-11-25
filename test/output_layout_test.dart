import 'dart:io';

import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final root = Directory.systemTemp.createTempSync('ads_output_').path;
  tearDownAll(() => Directory(root).deleteSync(recursive: true));

  String path(
    OutputLayout layout,
    Device device, {
    ScreenshotVariant variant = ScreenshotVariant.none,
    int? order,
  }) => layout.pathsFor([device], [variant])(
    device,
    ScreenshotContext(
      name: 'inbox',
      device: device,
      variant: variant,
      order: order,
    ),
  );

  group('OutputLayout.fastlane', () {
    const fastlane = OutputLayout.fastlane(root: 'fl');
    const french = ScreenshotVariant(locale: Locale('fr', 'FR'));

    test('puts iOS screenshots where deliver reads them', () {
      expect(
        path(fastlane, Device.appStoreIphone69, variant: french, order: 1),
        'fl/screenshots/fr-FR/01_inbox_app_store_iphone_6_9.png',
      );
      expect(
        path(fastlane, Device.appStoreIpad13),
        'fl/screenshots/en-US/inbox_app_store_ipad_13.png',
      );
    });

    test('puts Play screenshots where supply reads them', () {
      expect(
        path(fastlane, Device.playStorePhone, variant: french, order: 2),
        'fl/metadata/android/fr-FR/images/phoneScreenshots/02_inbox.png',
      );
      expect(
        path(fastlane, Device.playStorePhone, variant: ScreenshotVariant.dark),
        'fl/metadata/android/en-US/images/phoneScreenshots/inbox.dark.png',
      );
    });

    String folder(Device d) => path(fastlane, d).split('/')[5];

    test('chooses the supply folder from the device type', () {
      expect(folder(Device.playStorePhone), 'phoneScreenshots');
      expect(folder(Device.playStorePhoneTall), 'phoneScreenshots');
      expect(folder(Device.playStoreTablet7), 'sevenInchScreenshots');
      expect(folder(Device.playStoreTablet10), 'tenInchScreenshots');
      expect(folder(Device.playStoreWear), 'wearScreenshots');
      // 960 dp across: a size-only guess would call it a 10" tablet.
      expect(folder(Device.androidTV), 'tvScreenshots');
    });

    test('falls back to the size for a device without a type', () {
      Device custom(double w, double h) => Device(
        name: 'custom',
        size: Size(w, h),
        platform: DevicePlatform.android,
      );
      expect(folder(custom(400, 800)), 'phoneScreenshots');
      expect(folder(custom(600, 960)), 'sevenInchScreenshots');
      expect(folder(custom(800, 1280)), 'tenInchScreenshots');
      expect(folder(custom(200, 200)), 'wearScreenshots');
    });

    test('refuses what supply would misfile, before capturing', () {
      expect(
        () => fastlane.pathsFor(
          const [Device.playStoreChromebook],
          const [ScreenshotVariant.none],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('no Chromebook screenshot folder'),
          ),
        ),
      );
      // Light and dark of one locale would both upload.
      expect(
        () => fastlane.pathsFor(
          const [Device.playStorePhone],
          [ScreenshotVariant.light, ScreenshotVariant.dark],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('en-US folder'),
          ),
        ),
      );
      // The control: one variant per locale, on every store device.
      fastlane.pathsFor(
        const [...Device.appStore, ...Device.playStore],
        ScreenshotVariant.matrix(
          brightnesses: const [Brightness.dark],
          locales: const [Locale('en', 'US'), Locale('fr', 'FR')],
        ),
      );
      // Folders hold anything.
      const OutputLayout.folders().pathsFor(
        const [Device.playStoreChromebook],
        const [ScreenshotVariant.light, ScreenshotVariant.dark],
      );
    });

    test('names each locale folder the way that store does', () {
      String folders(Locale locale) {
        final variant = ScreenshotVariant(locale: locale);
        final ios = path(fastlane, Device.appStoreIphone69, variant: variant);
        final play = path(fastlane, Device.playStorePhone, variant: variant);
        return '${ios.split('/')[2]} ${play.split('/')[3]}';
      }

      expect(folders(const Locale('fr', 'FR')), 'fr-FR fr-FR');
      expect(folders(const Locale('ja', 'JP')), 'ja ja-JP');
      expect(folders(const Locale('ja')), 'ja ja-JP');
      expect(folders(const Locale('de')), 'de-DE de-DE');
      expect(folders(const Locale('he', 'IL')), 'he iw-IL');
      expect(folders(const Locale('nb', 'NO')), 'no no-NO');
      expect(folders(const Locale('zh', 'CN')), 'zh-Hans zh-CN');
      expect(
        folders(
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ),
        'zh-Hant zh-TW',
      );
      expect(folders(const Locale('zh', 'HK')), 'zh-Hant zh-HK');
    });

    test('refuses a locale a store has no folder for', () {
      Matcher fails(String message) => throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains(message),
        ),
      );
      // Too vague: which English?
      expect(
        () => fastlane.pathsFor(
          const [Device.appStoreIphone69],
          const [ScreenshotVariant(locale: Locale('en'))],
        ),
        fails('en-AU, en-CA, en-GB, en-US'),
      );
      // Play has Indian English; the App Store doesn't.
      const indian = [ScreenshotVariant(locale: Locale('en', 'IN'))];
      fastlane.pathsFor(const [Device.playStorePhone], indian);
      expect(
        () => fastlane.pathsFor(const [Device.appStoreIphone69], indian),
        fails('The App Store has no screenshot folder for en-IN'),
      );
      expect(
        () => fastlane.pathsFor(
          const [Device.playStorePhone],
          const [ScreenshotVariant(locale: Locale('tlh'))],
        ),
        fails('does not list that language'),
      );
    });

    test('refuses two devices in one upload slot', () {
      // Two Play phones would write the same phoneScreenshots/01_home.png.
      expect(
        () => fastlane.pathsFor(
          const [Device.playStorePhone, Device.playStorePhoneTall],
          const [ScreenshotVariant.none],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('play_store_phone and play_store_phone_tall'),
              contains('phoneScreenshots'),
            ),
          ),
        ),
      );
      // Two iPhones of one pixel size: deliver would put both in one slot.
      expect(
        () => fastlane.pathsFor(
          [Device.appStoreIphone69, Device.appStoreIphone69.dark()],
          const [ScreenshotVariant.none],
        ),
        throwsArgumentError,
      );
    });

    group('warns when deliver would share an App Store set', () {
      late List<String> printed;
      late DebugPrintCallback original;
      setUp(() {
        printed = [];
        original = debugPrint;
        debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
      });
      tearDown(() => debugPrint = original);

      // Messages are printed once per process, so each test uses device
      // names of its own.
      List<String> warningsFor(List<Device> devices) {
        fastlane.pathsFor(devices, const [ScreenshotVariant.none]);
        return printed
            .where((m) => m.contains('app_deploy_screenshots'))
            .toList();
      }

      test('two 6.9" sizes: one set, a warning, no error', () {
        final warnings = warningsFor([
          Device.appStoreIphone69.copyWith(name: 'big_1320'),
          Device.iphone16ProMax.copyWith(name: 'big_1290'),
        ]);
        expect(warnings, hasLength(1));
        expect(
          warnings.single,
          allOf(
            contains('big_1320 (1320 × 2868 px) and big_1290 (1290 × 2796 px)'),
            contains('iPhone 6.9" screenshot set'),
          ),
        );
      });

      test('the iPhone Duo outer and inner displays share one set', () {
        const outer = Device(
          name: 'duo_outer_probe',
          size: Size(466, 678),
          devicePixelRatio: 3,
          platform: DevicePlatform.ios,
        );
        final inner = outer.copyWith(
          name: 'duo_inner_probe',
          size: const Size(669, 951),
        );
        final warnings = warningsFor([outer, inner]);
        expect(warnings.single, contains('iPhone Duo screenshot set'));
      });

      test('the required sizes are quiet', () {
        // Control for the two above: an iPhone and an iPad, one set each.
        expect(warningsFor(Device.appStore), isEmpty);
        // And the capture did happen: both got a path.
        expect(path(fastlane, Device.appStoreIpad13), contains('ipad_13'));
      });

      test('a size deliver does not accept', () {
        final warnings = warningsFor([
          Device.phone.copyWith(name: 'tiny_probe'),
        ]);
        expect(
          warnings.single,
          allOf(
            contains('tiny_probe captures at 375 × 667 px'),
            contains('does not accept'),
          ),
        );
      });

      test('says it once, not once per screenshot', () {
        final devices = [
          Device.appStoreIphone69.copyWith(name: 'once_a'),
          Device.iphone16ProMax.copyWith(name: 'once_b'),
        ];
        warningsFor(devices);
        warningsFor(devices);
        expect(printed.where((m) => m.contains('once_a')), hasLength(1));
      });

      test('Android devices are not App Store devices', () {
        // A size no App Store set takes, so iOS would warn about it.
        final android = Device.playStorePhone.copyWith(name: 'android_probe');
        expect(warningsFor([android]), isEmpty);
        expect(
          warningsFor([android.copyWith(platform: DevicePlatform.ios)]),
          hasLength(1),
          reason: 'control: the same device on iOS warns',
        );
      });
    });

    test('maps the default locale per store, and can be overridden', () {
      const japanese = OutputLayout.fastlane(
        root: 'fl',
        defaultLocale: Locale('ja', 'JP'),
      );
      expect(path(japanese, Device.appStoreIphone69).split('/')[2], 'ja');
      expect(path(japanese, Device.playStorePhone).split('/')[3], 'ja-JP');

      // A Mexican Spanish app: Play has no es-MX, so name its folder.
      final mexican = OutputLayout.fastlane(
        root: 'fl',
        localeFolder: (locale, platform) =>
            locale == const Locale('es', 'MX') &&
                platform == DevicePlatform.android
            ? 'es-419'
            : null,
      );
      const variant = ScreenshotVariant(locale: Locale('es', 'MX'));
      expect(
        path(mexican, Device.playStorePhone, variant: variant).split('/')[3],
        'es-419',
      );
      expect(
        path(mexican, Device.appStoreIphone69, variant: variant).split('/')[2],
        'es-MX',
      );
      expect(
        () => path(fastlane, Device.playStorePhone, variant: variant),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('localeFolder'),
          ),
        ),
      );
    });

    testWidgets('StoreListing checks its layout when it is made', (
      tester,
    ) async {
      expect(
        () => StoreListing(
          tester,
          output: fastlane,
          variants: const [ScreenshotVariant.light, ScreenshotVariant.dark],
        ),
        throwsArgumentError,
      );
    });
  });

  test('OutputLayout.folders keeps one folder per store slot', () {
    expect(
      path(
        const OutputLayout.folders('out'),
        Device.playStorePhone,
        variant: ScreenshotVariant.dark,
        order: 3,
      ),
      'out/android/play_store_phone/03_inbox.dark.png',
    );
  });

  testWidgets('forStores and writeReport use the same layout', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(color: Color(0xFF808080)),
      ),
    );
    final layout = OutputLayout.fastlane(root: '$root/fastlane');
    final records = await AppDeployScreenshots.forStores(
      tester,
      'home',
      order: 1,
      output: layout,
      devices: const [Device.appStoreIphone69, Device.playStorePhone],
      customPump: (t) => t.pump(),
    );
    expect(records.map((r) => r.path), [
      '$root/fastlane/screenshots/en-US/01_home_app_store_iphone_6_9.png',
      '$root/fastlane/metadata/android/en-US/images/phoneScreenshots/01_home.png',
    ]);
    await AppDeployScreenshots.writeReport(
      output: layout,
      tester: tester,
      contactSheets: false,
    );
    expect(File('$root/fastlane/manifest.json').existsSync(), isTrue);
  });
}
