import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../device.dart';
import 'device_style.dart';

/// Draws a device: glow, shadow, buttons, bezel, the screen, its cutout and
/// an outline, with an optional fade. Shared by frames and `DeviceMockup`,
/// so both draw exactly the same device.
abstract final class DevicePainter {
  /// Paints [image]'s [sourceRect] as the screen of [device], [screenSize]
  /// canvas pixels, centred on [centre] and turned by [angle] radians.
  ///
  /// [perPoint] is canvas pixels per device point (bezel, corners, cutout,
  /// buttons); [unit] is canvas pixels per caption point (shadow).
  static void paint(
    Canvas canvas, {
    required ui.Image image,
    required Rect sourceRect,
    required Size screenSize,
    required Offset centre,
    required double angle,
    required Device device,
    required DeviceStyle style,
    required double perPoint,
    required double unit,
  }) {
    final local = Rect.fromCenter(
      center: Offset.zero,
      width: screenSize.width,
      height: screenSize.height,
    );
    final screenShape = (_radiiFor(device, style) * perPoint).toRRect(local);
    final outer = screenShape.inflate((style.bezel?.width ?? 0) * perPoint);

    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(angle);
    if (style.fadeOut > 0) {
      canvas.saveLayer(outer.outerRect.inflate(64 * unit), Paint());
    }

    if (style.glow case final glow?) {
      canvas.drawRRect(
        outer,
        Paint()
          ..color = glow.color
          ..maskFilter = MaskFilter.blur(
            BlurStyle.outer,
            glow.radius * perPoint,
          ),
      );
    }
    if (style.shadow case final shadow?) {
      canvas.drawRRect(
        outer.shift(Offset(0, shadow.offset * unit)),
        Paint()
          ..color = shadow.color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadow.blur * unit),
      );
    }
    if (style.bezel case final bezel?) {
      if (style.buttons) {
        _paintButtons(canvas, outer, device.platform, perPoint, bezel.color);
      }
      canvas.drawRRect(outer, Paint()..color = bezel.color);
    }

    canvas
      ..save()
      ..clipRRect(screenShape)
      ..drawImageRect(
        image,
        sourceRect,
        local,
        Paint()..filterQuality = FilterQuality.high,
      );
    // A cutout sits over the status bar, so not when that is cropped away.
    if (!style.crop.hidesStatusBarOn(device)) {
      style.cutout
          .shapeFor(device)
          .paint(
            canvas,
            local,
            perPoint,
            style.bezel?.color ?? const Color(0xFF000000),
          );
    }
    canvas.restore();

    if (style.outline case final outline?) {
      canvas.drawRRect(
        outer,
        Paint()
          ..color = outline.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = outline.width * perPoint,
      );
    }

    if (style.fadeOut > 0) {
      // Keep the device where the mask is opaque, fading out towards the
      // bottom. dstIn multiplies what was drawn by the mask's alpha.
      final fadeTop = outer.bottom - outer.height * style.fadeOut;
      canvas
        ..drawRect(
          outer.outerRect.inflate(64 * unit),
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(
              Offset(0, fadeTop),
              Offset(0, outer.bottom),
              const [Color(0xFF000000), Color(0x00000000)],
            ),
        )
        ..restore();
    }
    canvas.restore();
  }

  /// The screen's corner radii in device points: the style's one radius
  /// if it sets one, else the device's own, else 16 on every corner for a
  /// device that has none.
  static BorderRadius _radiiFor(Device device, DeviceStyle style) {
    if (style.cornerRadius case final radius?) {
      return BorderRadius.circular(radius);
    }
    final radii = device.screenRadii;
    return radii == BorderRadius.zero ? BorderRadius.circular(16) : radii;
  }

  /// Draws side buttons sticking out of [outer] by 2.5 pt: on iPhone the
  /// action and volume buttons on the left and power on the right; on
  /// Android, power and volume on the right. Positions are fractions of the
  /// device height, so they suit any size.
  static void _paintButtons(
    Canvas canvas,
    RRect outer,
    DevicePlatform platform,
    double perPoint,
    Color bezel,
  ) {
    final paint = Paint()
      ..color = Color.lerp(bezel, const Color(0xFF808080), 0.25)!;
    final depth = 2.5 * perPoint;
    final h = outer.height;
    void button(bool left, double from, double to) {
      final x = left ? outer.left - depth : outer.right - depth;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            x,
            outer.top + h * from,
            x + depth * 2,
            outer.top + h * to,
          ),
          Radius.circular(depth),
        ),
        paint,
      );
    }

    if (platform == DevicePlatform.ios) {
      button(true, 0.17, 0.21); // action
      button(true, 0.25, 0.32); // volume up
      button(true, 0.34, 0.41); // volume down
      button(false, 0.26, 0.37); // power
    } else {
      button(false, 0.20, 0.27); // power
      button(false, 0.31, 0.43); // volume
    }
  }
}
