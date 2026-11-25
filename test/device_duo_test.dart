import 'dart:io';

import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:app_deploy_screenshots/src/output/app_store_display.dart';
import 'package:app_deploy_screenshots/src/status_bar_area.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/png.dart';

// Each test file writes to its own temp directory; files run in parallel.
final root = Directory.systemTemp.createTempSync('ads_duo_').path;

const outer = Device.iphoneDuoOuter;
const inner = Device.iphoneDuoInner;
const grey = Color(0xFF808080);

bool isDark(Color c) => c.r < 0.2 && c.g < 0.2 && c.b < 0.2;
bool isWhite(Color c) => c.r > 0.9 && c.g > 0.9 && c.b > 0.9;
bool isGrey(Color c) =>
    (c.r - 0.5).abs() < 0.06 &&
    (c.g - 0.5).abs() < 0.06 &&
    (c.b - 0.5).abs() < 0.06;

/// Logical rect on a 3× device to image pixels.
Rect px(Rect logical) => Rect.fromLTRB(
  logical.left * 3,
  logical.top * 3,
  logical.right * 3,
  logical.bottom * 3,
);

/// The centre of the dark ink inside [logical], in logical points, or null
/// when there is none.
Offset? inkCentre(DecodedPng png, Rect logical) {
  final r = px(logical);
  var (sx, sy, n) = (0.0, 0.0, 0);
  for (var y = r.top.toInt(); y < r.bottom.toInt(); y++) {
    for (var x = r.left.toInt(); x < r.right.toInt(); x++) {
      if (isDark(png.pixel(x, y))) (sx, sy, n) = (sx + x, sy + y, n + 1);
    }
  }
  return n == 0 ? null : Offset(sx / n / 3, sy / n / 3);
}

/// The bounds of whatever is drawn over the grey background inside
/// [logical], in logical points, or null when nothing is. Unlike
/// [inkCentre] it counts the battery's faint outline and nub.
Rect? drawnBounds(DecodedPng png, Rect logical) {
  final r = px(logical);
  Rect? bounds;
  for (var y = r.top.toInt(); y < r.bottom.toInt(); y++) {
    for (var x = r.left.toInt(); x < r.right.toInt(); x++) {
      if (isGrey(png.pixel(x, y))) continue;
      final dot = Rect.fromLTWH(x / 3, y / 3, 1 / 3, 1 / 3);
      bounds = bounds?.expandToInclude(dot) ?? dot;
    }
  }
  return bounds;
}

Future<DecodedPng> shoot(
  WidgetTester tester,
  String file,
  Device device,
) async {
  await AppDeployScreenshots.byDevice(
    tester,
    file,
    device: device,
    fileName: '$root/$file.png',
    customPump: (t) => t.pump(const Duration(milliseconds: 16)),
    statusBar: const StatusBarOverlay(),
  );
  return DecodedPng.read(tester, '$root/$file.png');
}

void main() {
  tearDownAll(() {
    final dir = Directory(root);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('presets', () {
    test('capture at the sizes App Store Connect takes for the Duo', () {
      expect(outer.pixelSize, const Size(1398, 2034));
      expect(inner.pixelSize, const Size(2007, 2853));
      for (final device in [outer, inner]) {
        expect(
          AppStoreDisplay.of(device, device.name),
          'APP_IPHONE_DUO',
          reason: device.name,
        );
      }
    });

    test('carry the insets measured on the Duo simulator', () {
      expect(outer.safeArea, const EdgeInsets.only(bottom: 34, right: 84));
      expect(outer.statusBarEdge, StatusBarEdge.right);
      expect(inner.safeArea, const EdgeInsets.only(top: 82, bottom: 34));
      expect(inner.statusBarEdge, StatusBarEdge.top);
    });

    test('declare their cameras instead of leaving them to the guess', () {
      // The guess reads only the top inset, and the outer display has none,
      // so it would draw no camera over a hole in the corner.
      const undeclared = Device(
        name: 'outer_undeclared',
        size: Size(466, 678),
        platform: DevicePlatform.ios,
        devicePixelRatio: 3.0,
        safeArea: EdgeInsets.only(bottom: 34, right: 84),
      );
      expect(
        ScreenCutout.auto.shapeFor(undeclared),
        CameraCutout.none,
        reason: 'control: the guess misses the hole',
      );
      expect(
        ScreenCutout.auto.shapeFor(outer),
        const CameraCutout.hole(diameter: 36, top: 48, right: 47.5),
      );
      // The inner display's camera sits under the panel. The guess agrees
      // (it takes 600 pt and wider for a tablet), but the preset says so
      // itself rather than leaning on that.
      expect(inner.camera, CameraCutout.none);
    });

    test('are found by their display sizes', () {
      expect(Device.byDisplaySize(DisplaySize.fiveFour), [outer]);
      expect(Device.byDisplaySize(DisplaySize.sevenSix), [inner]);
    });
  });

  group('statusBarArea', () {
    test('is the inset along the status bar edge', () {
      expect(outer.statusBarArea, const Rect.fromLTWH(382, 0, 84, 678));
      expect(inner.statusBarArea, const Rect.fromLTWH(0, 0, 669, 82));
      expect(
        outer
            .copyWith(
              safeArea: const EdgeInsets.only(left: 84),
              statusBarEdge: StatusBarEdge.left,
            )
            .statusBarArea,
        const Rect.fromLTWH(0, 0, 84, 678),
      );
    });

    test('is null when that edge has no inset', () {
      // The outer display's top inset is 0; its bar is on the right.
      expect(
        outer.copyWith(statusBarEdge: StatusBarEdge.top).statusBarArea,
        isNull,
      );
    });
  });

  group('a status bar down the side', () {
    // Around the clock: centred on the camera (418.5 pt across), 27 pt
    // below it.
    final clock = px(const Rect.fromLTWH(398, 82, 42, 22));
    final top = px(const Rect.fromLTWH(0, 0, 382, 60));

    testWidgets('is drawn in the right-hand column, not across the top', (
      tester,
    ) async {
      await tester.pumpWidget(const ColoredBox(color: grey));
      final png = await shoot(tester, 'side', outer);
      final topEdge = await shoot(
        tester,
        'side_control',
        outer.copyWith(name: 'top_edge', statusBarEdge: StatusBarEdge.top),
      );
      expect(png.fraction(clock, isDark, step: 1), greaterThan(0.05));
      expect(png.fraction(top, isGrey), 1);
      expect(
        topEdge.fraction(clock, isGrey, step: 1),
        1,
        reason: 'control: the edge decides where the bar goes',
      );
    });

    testWidgets('hangs below the camera, centred on it', (tester) async {
      // Moved down and further right than the Duo's, so neither the
      // column's centre nor a fixed height would land the clock here.
      const moved = CameraCutout.hole(diameter: 36, top: 200, right: 30);
      await tester.pumpWidget(const ColoredBox(color: grey));
      final png = await shoot(
        tester,
        'side_moved',
        outer.copyWith(name: 'moved_camera', camera: moved),
      );
      // The clock's band: 27 pt below the camera's bottom (218), and the
      // whole column wide so the centre is measured, not assumed.
      final clock = inkCentre(png, const Rect.fromLTWH(382, 233, 84, 24));
      expect(clock, isNotNull);
      expect(clock!.dx, closeTo(466 - 30, 1.5));
      expect(clock.dy, closeTo(218 + 27, 2));
      expect(
        inkCentre(png, const Rect.fromLTWH(382, 70, 84, 120)),
        isNull,
        reason: 'nothing left where the Duo camera would put it',
      );
    });

    testWidgets("follows the style the app publishes under the column", (
      tester,
    ) async {
      // Only the column asks for light icons. The top centre, where a top
      // status bar is sampled, publishes nothing, which would draw dark
      // ones.
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: ColoredBox(color: grey)),
              SizedBox(
                width: 84,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: SystemUiOverlayStyle.light,
                  child: ColoredBox(color: grey),
                ),
              ),
            ],
          ),
        ),
      );
      final png = await shoot(tester, 'side_light', outer);
      expect(png.fraction(top, isGrey), 1, reason: 'the app was captured');
      expect(png.fraction(clock, isWhite, step: 1), greaterThan(0.05));
      expect(png.fraction(clock, isDark, step: 1), 0);
    });
  });

  group('the inner display, open upright', () {
    // Measured on the Duo simulator (iOS 27.2): what it draws in the bar ends
    // 27 pt from the right edge, and the clock's centre is 48 pt down.
    testWidgets('gathers the clock and icons at the trailing end', (
      tester,
    ) async {
      await tester.pumpWidget(const ColoredBox(color: grey));
      final png = await shoot(tester, 'inner_bar', inner);

      final bar = drawnBounds(png, const Rect.fromLTWH(0, 0, 669, 82));
      expect(bar, isNotNull);
      expect(bar!.right, closeTo(669 - 27, 1.5));
      expect(
        inkCentre(png, const Rect.fromLTWH(0, 0, 400, 82)),
        isNull,
        reason: 'no clock at the leading edge, as an iPad would draw it',
      );
      // The clock alone: everything left of the icons.
      final clock = inkCentre(png, Rect.fromLTRB(400, 0, 669 - 27 - 71, 82));
      expect(clock, isNotNull);
      expect(clock!.dy, closeTo(48, 2));
    });

    testWidgets('control: a short bar on a wide screen keeps the iPad layout', (
      tester,
    ) async {
      await tester.pumpWidget(const ColoredBox(color: grey));
      final png = await shoot(
        tester,
        'inner_short_bar',
        inner.copyWith(
          name: 'ipad_like',
          safeArea: const EdgeInsets.only(top: 24, bottom: 20),
        ),
      );
      expect(inkCentre(png, const Rect.fromLTWH(0, 0, 100, 24)), isNotNull);
    });
  });

  group('ScreenCrop', () {
    test('cannot crop away a status bar down the side', () {
      expect(ScreenCrop.belowStatusBar.hidesStatusBarOn(outer), isFalse);
      expect(ScreenCrop.points(top: 100).hidesStatusBarOn(outer), isFalse);
      expect(
        ScreenCrop.belowStatusBar.hidesStatusBarOn(inner),
        isTrue,
        reason: 'control: a top bar is cropped',
      );
    });

    test('cuts only the home indicator from the outer display', () {
      final image = outer.pixelSize;
      expect(
        ScreenCrop.safeArea.sourceRectFor(
          outer,
          image,
          Offset.zero & outer.size,
        ),
        Rect.fromLTRB(0, 0, image.width, image.height - 34 * 3),
      );
    });
  });
}
