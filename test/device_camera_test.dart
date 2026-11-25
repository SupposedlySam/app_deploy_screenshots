import 'dart:io';

import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:app_deploy_screenshots/src/frame/frame_geometry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/png.dart';

// Each test file writes to its own temp directory; files run in parallel.
final root = Directory.systemTemp.createTempSync('ads_camera_').path;

const white = FrameBackground.solid(Color(0xFFFFFFFF));
const grey = Color(0xFF808080);

/// The 6.9" preset without its Dynamic Island guess getting in the way:
/// a top inset under 44 pt guesses no cutout at all.
final base = Device.appStoreIphone69.copyWith(
  name: 'camera_base',
  safeArea: const EdgeInsets.only(top: 20, bottom: 20),
);

bool isDark(Color c) => c.r < 0.2 && c.g < 0.2 && c.b < 0.2;
bool isGrey(Color c) =>
    (c.r - 0.5).abs() < 0.06 &&
    (c.g - 0.5).abs() < 0.06 &&
    (c.b - 0.5).abs() < 0.06;
bool isWhite(Color c) => c.r > 0.9 && c.g > 0.9 && c.b > 0.9;

Future<DecodedPng> shoot(
  WidgetTester tester,
  String file,
  Device device,
  DeviceStyle style,
) async {
  await tester.pumpWidget(const ColoredBox(color: grey));
  await AppDeployScreenshots.byDevice(
    tester,
    file,
    device: device,
    fileName: '$root/$file.png',
    customPump: (t) => t.pump(const Duration(milliseconds: 16)),
    frame: MarketingFrame(background: white, device: style),
  );
  return DecodedPng.read(tester, '$root/$file.png');
}

/// Maps a rect in [device]'s view points to the canvas of a frame drawn
/// with [style], from the same geometry the frame uses.
Rect onCanvas(Device device, DeviceStyle style, Rect view) {
  final screen = FrameGeometry.plan(
    frame: MarketingFrame(device: style),
    canvasSize: device.pixelSize,
    screen: ScreenSize(
      imageSize: device.pixelSize,
      viewRect: Offset.zero & device.size,
    ),
    captionHeight: 0,
  ).screen!;
  return Rect.fromPoints(
    screen.viewToCanvas(view.topLeft),
    screen.viewToCanvas(view.bottomRight),
  );
}

void main() {
  tearDownAll(() {
    final dir = Directory(root);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  const style = DeviceStyle.screenOnly(cutout: ScreenCutout.auto, shadow: null);

  group('Device.camera', () {
    // A 36 pt hole whose centre is 48 pt down and 47.5 pt from the right.
    const corner = CameraCutout.hole(diameter: 36, top: 48, right: 47.5);
    Rect holeCore(Device d) => onCanvas(
      d,
      style,
      Rect.fromCenter(
        center: Offset(d.size.width - 47.5, 48),
        width: 20,
        height: 20,
      ),
    );

    testWidgets('a declared hole is drawn where the device puts it', (
      tester,
    ) async {
      final declared = base.copyWith(name: 'hole', camera: corner);
      final guessed = await shoot(tester, 'guessed', base, style);
      final drawn = await shoot(tester, 'declared', declared, style);
      // Control: with no camera declared, the guess draws nothing here.
      expect(guessed.fraction(holeCore(base), isGrey, step: 1), 1);
      expect(drawn.fraction(holeCore(declared), isDark, step: 1), 1);
      // And nothing at the top centre, where every guess would put one.
      final centre = onCanvas(
        declared,
        style,
        Rect.fromCenter(
          center: Offset(declared.size.width / 2, 25),
          width: 100,
          height: 20,
        ),
      );
      expect(drawn.fraction(centre, isGrey, step: 2), 1);
    });

    testWidgets('CameraCutout.none overrides the Dynamic Island guess', (
      tester,
    ) async {
      final island = onCanvas(
        Device.appStoreIphone69,
        style,
        Rect.fromCenter(
          center: Offset(Device.appStoreIphone69.size.width / 2, 29.5),
          width: 100,
          height: 26,
        ),
      );
      final guessed = await shoot(
        tester,
        'island',
        Device.appStoreIphone69,
        style,
      );
      final hidden = await shoot(
        tester,
        'hidden',
        Device.appStoreIphone69.copyWith(camera: CameraCutout.none),
        style,
      );
      expect(guessed.fraction(island, isDark, step: 2), 1, reason: 'control');
      expect(hidden.fraction(island, isGrey, step: 2), 1);
    });

    testWidgets('an explicit ScreenCutout wins over the declared camera', (
      tester,
    ) async {
      final declared = base.copyWith(name: 'hole', camera: corner);
      const island = DeviceStyle.screenOnly(
        cutout: ScreenCutout.island,
        shadow: null,
      );
      final png = await shoot(tester, 'explicit', declared, island);
      expect(png.fraction(holeCore(declared), isGrey, step: 1), 1);
    });

    test('left, right or neither places the hole; both is refused', () {
      expect(
        () => CameraCutout.hole(diameter: 10, top: 10, left: 5, right: 5),
        throwsAssertionError,
      );
      expect(
        const CameraCutout.hole(diameter: 12, top: 12),
        CameraCutout.centredHole,
      );
      expect(
        const CameraCutout.hole(diameter: 12, top: 12, left: 1),
        isNot(const CameraCutout.hole(diameter: 12, top: 12, right: 1)),
      );
    });
  });

  group('Device.screenCorners', () {
    // Tight top-left, round everywhere else.
    final uneven = base.copyWith(
      name: 'uneven',
      screenCorners: const BorderRadius.only(
        topLeft: Radius.circular(8),
        topRight: Radius.circular(57),
        bottomLeft: Radius.circular(57),
        bottomRight: Radius.circular(57),
      ),
    );
    // 6 pt in from each corner along the diagonal: inside an 8 pt corner,
    // outside a 57 pt one.
    Rect near(Device d, Alignment corner) {
      final w = d.size.width, h = d.size.height;
      final x = corner.x < 0 ? 5.0 : w - 7, y = corner.y < 0 ? 5.0 : h - 7;
      return onCanvas(d, style, Rect.fromLTWH(x, y, 2, 2));
    }

    testWidgets('each corner is drawn with its own radius', (tester) async {
      final png = await shoot(tester, 'uneven', uneven, style);
      expect(png.fraction(near(uneven, Alignment.topLeft), isGrey), 1);
      for (final corner in [
        Alignment.topRight,
        Alignment.bottomLeft,
        Alignment.bottomRight,
      ]) {
        expect(
          png.fraction(near(uneven, corner), isWhite),
          1,
          reason: '$corner',
        );
      }
    });

    testWidgets('DeviceStyle.cornerRadius still sets all four', (tester) async {
      const square = DeviceStyle.screenOnly(cornerRadius: 0, shadow: null);
      final png = await shoot(tester, 'square', uneven, square);
      for (final corner in [Alignment.topLeft, Alignment.bottomRight]) {
        expect(
          png.fraction(near(uneven, corner), isGrey),
          1,
          reason: '$corner',
        );
      }
    });

    test('screenRadii reads either field', () {
      expect(uneven.screenRadii.topLeft, const Radius.circular(8));
      expect(
        Device.appStoreIphone69.screenRadii,
        BorderRadius.circular(Device.appStoreIphone69.screenCornerRadius),
      );
    });

    test('copyWith(screenCornerRadius:) drops screenCorners', () {
      final round = uneven.copyWith(screenCornerRadius: 30);
      expect(round.screenCorners, isNull);
      expect(round.screenRadii, BorderRadius.circular(30));
      // Control: an unrelated copy keeps them.
      expect(uneven.copyWith(name: 'x').screenCorners, uneven.screenCorners);
    });
  });
}
