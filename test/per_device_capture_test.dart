import 'dart:io';
import 'dart:ui' show ViewPadding;

import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/png.dart';

/// Regressions for per-device capture: setup, image decoding and safe area
/// must all happen for every device, not once for the first.
void main() {
  final root = Directory.systemTemp.createTempSync('ads_per_device_').path;
  const devices = [Device.iphone16Pro, Device.ipadProM4];

  tearDownAll(() {
    final dir = Directory(root);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  // Screens that never settle must still be capturable.
  Future<void> fixedPump(WidgetTester t) =>
      t.pump(const Duration(milliseconds: 16));

  testWidgets('runs deviceSetup once per device, under that device', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final seen = <String>[];

    await AppDeployScreenshots.byDevices(
      tester,
      'setup',
      devices: devices,
      customPump: fixedPump,
      fileNameBuilder: (d) => '$root/${d.name}.setup.png',
      deviceSetup: (device, tester) async {
        await tester.pump();
        seen.add('${device.name}@${tester.view.physicalSize}');
      },
    );

    expect(seen, [
      'iphone16_pro@Size(1179.0, 2556.0)',
      'ipad_pro_m4@Size(2064.0, 2752.0)',
    ]);
  });

  testWidgets('decodes images laid out again at each device size', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) => ListView(
              // A new key per width forces a fresh Image, and a fresh decode,
              // at every device size, as a responsive list would.
              key: ValueKey(constraints.maxWidth),
              children: [
                Image.memory(
                  redPng,
                  height: 300,
                  width: constraints.maxWidth,
                  fit: BoxFit.fill,
                  cacheWidth: constraints.maxWidth.toInt(),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await AppDeployScreenshots.byDevices(
      tester,
      'images',
      devices: devices,
      customPump: fixedPump,
      fileNameBuilder: (d) => '$root/${d.name}.images.png',
    );

    for (final device in devices) {
      final png = await DecodedPng.read(
        tester,
        '$root/${device.name}.images.png',
      );
      final dpr = device.devicePixelRatio;
      // ListView pads its content below the status bar inset.
      final top = device.safeArea.top;
      final width = png.width.toDouble();
      final imageBand = Rect.fromLTWH(0, top * dpr, width, 300 * dpr);
      final belowImage = Rect.fromLTWH(0, (top + 320) * dpr, width, 100);

      expect(
        png.fraction(imageBand, isRed),
        greaterThan(0.99),
        reason: device.name,
      );
      // Positive control: red is where the image is, and only there.
      expect(png.fraction(belowImage, isRed), 0, reason: device.name);
    }
  });

  testWidgets('applies safe area in logical points', (tester) async {
    final paddings = <String, EdgeInsets>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            paddings['${MediaQuery.sizeOf(context)}'] = MediaQuery.paddingOf(
              context,
            );
            return const Scaffold();
          },
        ),
      ),
    );

    await AppDeployScreenshots.byDevices(
      tester,
      'safe_area',
      devices: devices,
      customPump: fixedPump,
      fileNameBuilder: (d) => '$root/${d.name}.safe_area.png',
    );

    expect(paddings['${Device.iphone16Pro.size}'], Device.iphone16Pro.safeArea);
    expect(paddings['${Device.ipadProM4.size}'], Device.ipadProM4.safeArea);
    expect(Device.iphone16Pro.safeArea.top, 62);
  });

  // With the keyboard down, a real phone reports viewPadding == padding.
  // Only `padding` used to be set, so widgets reading viewPadding laid out as
  // if the device had no notch or home indicator (reported by Flyby, 1.2.1).
  testWidgets('applies the safe area as viewPadding too, and resets it', (
    tester,
  ) async {
    final viewPaddings = <String, EdgeInsets>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            viewPaddings['${MediaQuery.sizeOf(context)}'] =
                MediaQuery.viewPaddingOf(context);
            return const Scaffold();
          },
        ),
      ),
    );

    await AppDeployScreenshots.byDevices(
      tester,
      'view_padding',
      devices: devices,
      customPump: fixedPump,
      fileNameBuilder: (d) => '$root/${d.name}.view_padding.png',
    );

    for (final device in devices) {
      expect(device.safeArea, isNot(EdgeInsets.zero), reason: device.name);
      expect(
        viewPaddings['${device.size}'],
        device.safeArea,
        reason: device.name,
      );
    }
    expect(_edges(tester.view.viewPadding), EdgeInsets.zero);
    expect(_edges(tester.view.padding), EdgeInsets.zero);
  });

  testWidgets('safeAreaTestValue sets padding and viewPadding', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.safeAreaTestValue = const EdgeInsets.fromLTRB(1, 2, 3, 4);

    const expected = EdgeInsets.fromLTRB(1, 2, 3, 4);
    expect(_edges(tester.view.padding), expected);
    expect(_edges(tester.view.viewPadding), expected);
  });
}

/// `ViewPadding` has no value equality; compare its four edges.
EdgeInsets _edges(ViewPadding p) =>
    EdgeInsets.fromLTRB(p.left, p.top, p.right, p.bottom);
