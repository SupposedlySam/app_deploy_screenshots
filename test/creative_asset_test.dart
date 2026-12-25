import 'dart:convert';
import 'dart:io';

import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/png.dart';

void main() {
  final root = Directory.systemTemp.createTempSync('ads_creative_').path;
  tearDownAll(() => Directory(root).deleteSync(recursive: true));

  // A quarter of the header's size, with the same proportions, so tests that
  // don't check the presets stay fast.
  const small = CreativeAsset(
    name: 'small',
    pixelSize: Size(960, 412),
    safeArea: Rect.fromLTWH(274, 123, 412, 165),
  );

  /// Runs [body] and returns what it printed.
  Future<List<String>> printed(Future<void> Function() body) async {
    final lines = <String>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add('$message');
    try {
      await body();
    } finally {
      debugPrint = original;
    }
    return lines;
  }

  Future<ScreenshotRecord> draw(
    WidgetTester tester,
    String name,
    Widget child,
  ) async => (await AppDeployScreenshots.creativeAssets(
    tester,
    name,
    assets: const [small],
    output: OutputLayout.folders('$root/draw'),
    builder: (_, _) => child,
  )).single;

  group('presets', () {
    test('match the sizes and safe areas in Apple\'s templates', () {
      expect(
        {
          for (final a in const [
            CreativeAsset.productPageHeader,
            CreativeAsset.searchResults,
            CreativeAsset.universal,
          ])
            a.name: (a.pixelSize, a.safeArea),
        },
        {
          'product_page_header': (
            const Size(3840, 1646),
            const Rect.fromLTWH(1097, 493, 1646, 661),
          ),
          'search_results': (
            const Size(3840, 2560),
            const Rect.fromLTWH(836, 765, 2168, 1030),
          ),
          'universal': (
            const Size(5244, 2950),
            const Rect.fromLTWH(1921, 660, 1402, 962),
          ),
        },
      );
    });

    testWidgets('SafeArea fills exactly the safe area of every preset', (
      tester,
    ) async {
      final records = await AppDeployScreenshots.creativeAssets(
        tester,
        'fill',
        assets: const [...CreativeAsset.perPlacement, CreativeAsset.universal],
        output: OutputLayout.folders('$root/fill'),
        builder: (_, _) => const ColoredBox(
          color: Colors.white,
          child: SafeArea(
            child: ColoredBox(
              color: Color(0xFFFF0000),
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      expect(records, hasLength(3));
      for (final r in records) {
        final asset = r.context.creativeAsset!;
        final png = await DecodedPng.read(tester, r.path);
        expect(
          Size(png.width.toDouble(), png.height.toDouble()),
          asset.pixelSize,
        );
        final red = png.bounds(isRed, step: 2)!;
        final safe = asset.safeArea;
        for (final (got, want) in [
          (red.left, safe.left),
          (red.top, safe.top),
          (red.right, safe.right),
          (red.bottom, safe.bottom),
        ]) {
          expect(got, closeTo(want, 4), reason: '${asset.name}: $red');
        }
      }
    });
  });

  testWidgets('every safe area is as many points, so one design fits', (
    tester,
  ) async {
    final sizes = <String, Size>{};
    await AppDeployScreenshots.creativeAssets(
      tester,
      'points',
      assets: const [...CreativeAsset.perPlacement, CreativeAsset.universal],
      output: OutputLayout.folders('$root/points'),
      builder: (_, shot) => SafeArea(
        child: LayoutBuilder(
          builder: (_, constraints) {
            sizes[shot.creativeAsset!.name] = constraints.biggest;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    expect(sizes, hasLength(3));
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      expect(size.width * size.height, closeTo(400 * 200, 1), reason: name);
    }
    expect(sizes['product_page_header']!.width, closeTo(446, 1));
    expect(sizes['search_results']!.width, closeTo(410, 1));
    expect(sizes['universal']!.width, closeTo(342, 1));
  });

  group('text outside the safe area', () {
    testWidgets('is reported, and text inside is not', (tester) async {
      late ScreenshotRecord record;
      final lines = await printed(() async {
        record = await draw(
          tester,
          'outside',
          const Stack(
            children: [
              Positioned(left: 0, top: 0, child: Text('In the corner')),
              SafeArea(child: Center(child: Text('Inside'))),
            ],
          ),
        );
      });
      expect(record.textOutsideSafeArea, ['In the corner']);
      expect(lines.single, contains('"In the corner"'));
      expect(lines.single, contains(record.path));
    });

    testWidgets('is found when it overflows the SafeArea it was put in', (
      tester,
    ) async {
      late ScreenshotRecord record;
      await printed(() async {
        record = await draw(
          tester,
          'overflow',
          SafeArea(child: Text('Long words ' * 40)),
        );
      });
      expect(record.textOutsideSafeArea, hasLength(1));
    });

    testWidgets('is found where a transform moves it', (tester) async {
      late ScreenshotRecord record;
      await printed(() async {
        record = await draw(
          tester,
          'moved',
          SafeArea(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -200),
                child: const Text('Moved'),
              ),
            ),
          ),
        );
      });
      expect(record.textOutsideSafeArea, ['Moved']);
    });

    testWidgets('ignores a wide box whose words fit', (tester) async {
      final lines = await printed(() async {
        final record = await draw(
          tester,
          'wide',
          const Center(
            child: SizedBox(
              width: double.infinity,
              child: Text('Short', textAlign: TextAlign.center),
            ),
          ),
        );
        expect(record.textOutsideSafeArea, isEmpty);
      });
      expect(lines, isEmpty);
    });

    testWidgets('ignores icons, hidden text and ExcludeSemantics', (
      tester,
    ) async {
      final record = await draw(
        tester,
        'decoration',
        const Stack(
          children: [
            Icon(Icons.star),
            ExcludeSemantics(child: Text('Pattern')),
            Offstage(child: Text('Offstage')),
            Opacity(opacity: 0, child: Text('Transparent')),
          ],
        ),
      );
      expect(record.textOutsideSafeArea, isEmpty);
    });
  });

  group('files', () {
    Future<List<String>> paths(
      WidgetTester tester,
      OutputLayout output,
      List<ScreenshotVariant> variants,
    ) async => [
      for (final r in await AppDeployScreenshots.creativeAssets(
        tester,
        'launch',
        assets: const [small],
        output: output,
        variants: variants,
        builder: (_, _) => const SizedBox(),
      ))
        r.path,
    ];
    const locales = [
      ScreenshotVariant(locale: Locale('en', 'US')),
      ScreenshotVariant(locale: Locale('ja', 'JP')),
    ];

    testWidgets('one per locale, apart from the screenshots', (tester) async {
      expect(await paths(tester, OutputLayout.folders('$root/f'), locales), [
        '$root/f/creative_assets/small/launch.en_US.png',
        '$root/f/creative_assets/small/launch.ja_JP.png',
      ]);
      expect(
        await paths(tester, OutputLayout.fastlane(root: '$root/l'), locales),
        [
          '$root/l/creative_assets/en-US/launch_small.png',
          '$root/l/creative_assets/ja/launch_small.png',
        ],
      );
      expect(Directory('$root/l/screenshots').existsSync(), isFalse);
    });

    testWidgets('an error before drawing if two would share a path', (
      tester,
    ) async {
      Object? error;
      var drawn = 0;
      try {
        await AppDeployScreenshots.creativeAssets(
          tester,
          'twice',
          assets: const [small, small],
          output: OutputLayout.folders('$root/twice'),
          builder: (_, _) {
            drawn++;
            return const SizedBox();
          },
        );
      } catch (e) {
        error = e;
      }
      expect(error, isA<ArgumentError>());
      expect(drawn, 0);
    });
  });

  testWidgets('a listing draws them with its captures, without using a place '
      'in the order', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(color: Color(0xFFFF0000)),
      ),
    );
    final listing = StoreListing(
      tester,
      devices: const [Device.playStorePhone, Device.appStoreIphone69],
      output: OutputLayout.folders('$root/listing'),
      customPump: (t) => t.pump(),
    );
    final home = await listing.captureScreens();
    final records = await listing.creativeAssets(
      'launch',
      assets: const [small],
      builder: (_, shot) => ColoredBox(
        color: Colors.white,
        child: SafeArea(child: DeviceMockup(screen: home.of(shot))),
      ),
    );
    expect(records.single.context.device.name, 'app_store_iphone_6_9');
    expect(listing.nextOrder, 1);
    expect(listing.records, records);
    final png = await DecodedPng.read(tester, records.single.path);
    expect(png.centroid(isRed), isNotNull, reason: 'the captured screen');
  });

  testWidgets('the report outlines the safe area on the sheet only', (
    tester,
  ) async {
    final out = OutputLayout.folders('$root/report');
    final record = (await AppDeployScreenshots.creativeAssets(
      tester,
      'launch',
      assets: const [small],
      output: out,
      builder: (_, _) => const ColoredBox(color: Colors.white),
    )).single;
    await AppDeployScreenshots.writeReport(output: out, tester: tester);

    bool isGreen(Color c) => c.g > 0.9 && c.r < 0.3 && c.b < 0.3;
    final sheet = await DecodedPng.read(
      tester,
      '$root/report/_review/creative_assets__small.png',
    );
    // The sheet draws images 640 px high, 32 px in from its edges.
    const scale = 640 / 412;
    final green = sheet.bounds(isGreen)!;
    expect(green.left, closeTo(32 + 274 * scale, 3));
    expect(green.top, closeTo(32 + 123 * scale, 3));
    expect(green.right, closeTo(32 + 686 * scale, 3));
    expect(green.bottom, closeTo(32 + 288 * scale, 3));

    final image = await DecodedPng.read(tester, record.path);
    expect(image.bounds(isGreen), isNull, reason: 'the upload is untouched');

    final entry =
        (jsonDecode(File('$root/report/manifest.json').readAsStringSync())
                as Map)['screenshots'][0]
            as Map;
    expect(entry['creativeAsset'], 'small');
    expect(entry['safeArea'], [274, 123, 412, 165]);
    expect(entry['textOutsideSafeArea'], isEmpty);
  });

  test('an ordinary screenshot\'s manifest entry has no creative keys', () {
    const record = ScreenshotRecord(
      path: 'a/b.png',
      context: ScreenshotContext(name: 'b', device: Device.appStoreIphone69),
      width: 1,
      height: 1,
      framed: false,
    );
    expect(record.toJson('a').keys, isNot(contains('safeArea')));
    expect(record.toJson('a').keys, isNot(contains('creativeAsset')));
  });
}
