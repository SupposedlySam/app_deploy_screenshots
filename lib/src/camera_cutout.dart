import 'dart:ui';

import 'package:flutter/foundation.dart';

/// The front camera's cutout on a device's screen: its shape, its size and
/// where it sits, all in logical points.
///
/// A [Device] declares one through its `camera`. A `MarketingFrame` with
/// `ScreenCutout.auto` (as in `DeviceStyle.detailed()`) draws it. Without
/// one, the cutout is guessed from the device's size and top inset: a
/// Dynamic Island, a notch or a centred punch-hole. That guess cannot place
/// a camera in a corner, such as the iPhone Duo outer display's, and it
/// cannot tell that a camera sits under the display, such as the Duo inner
/// display's.
///
/// ```dart
/// // A 36 pt camera whose centre is 48 pt from the top and 47.5 pt from
/// // the right edge.
/// camera: CameraCutout.hole(diameter: 36, top: 48, right: 47.5),
/// ```
@immutable
sealed class CameraCutout {
  const CameraCutout();

  /// No cutout drawn: a camera under the display, or none at all.
  static const CameraCutout none = _NoCutout();

  /// The Dynamic Island of an iPhone 15 or 16 Pro: a pill 126 × 37 pt,
  /// centred, 11 pt from the top.
  static const CameraCutout island = _IslandCutout();

  /// The notch of an iPhone X to 14: about 210 × 30 pt, centred, flush with
  /// the top edge.
  static const CameraCutout notch = _NotchCutout();

  /// A round camera hole [diameter] points across, its centre [top] points
  /// below the top edge.
  ///
  /// Give [left] or [right] to place the centre that far from the left or
  /// right edge. Give neither to centre the hole across the screen.
  const factory CameraCutout.hole({
    required double diameter,
    required double top,
    double? left,
    double? right,
  }) = _HoleCutout;

  /// A centred 12 pt hole, 12 pt from the top: an Android phone's front
  /// camera.
  static const CameraCutout centredHole = CameraCutout.hole(
    diameter: 12,
    top: 12,
  );

  /// Paints the cutout over [screen], a rect on the canvas, at [perPoint]
  /// canvas pixels per point. Not part of the public API.
  @internal
  void paint(Canvas canvas, Rect screen, double perPoint, Color color);

  /// The cutout's bounds on a screen of [view] logical points, or null for
  /// a cutout not placed by its own geometry. Not part of the public API.
  @internal
  Rect? boundsOn(Size view) => null;
}

final class _NoCutout extends CameraCutout {
  const _NoCutout();

  @override
  void paint(Canvas canvas, Rect screen, double perPoint, Color color) {}

  @override
  String toString() => 'CameraCutout.none';
}

final class _IslandCutout extends CameraCutout {
  const _IslandCutout();

  @override
  void paint(Canvas canvas, Rect screen, double perPoint, Color color) {
    final w = 126 * perPoint, h = 37 * perPoint;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          screen.center.dx - w / 2,
          screen.top + 11 * perPoint,
          w,
          h,
        ),
        Radius.circular(h / 2),
      ),
      Paint()..color = color,
    );
  }

  @override
  String toString() => 'CameraCutout.island';
}

final class _NotchCutout extends CameraCutout {
  const _NotchCutout();

  @override
  void paint(Canvas canvas, Rect screen, double perPoint, Color color) {
    final w = 210 * perPoint, h = 30 * perPoint;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(screen.center.dx - w / 2, screen.top, w, h),
        bottomLeft: Radius.circular(20 * perPoint),
        bottomRight: Radius.circular(20 * perPoint),
      ),
      Paint()..color = color,
    );
  }

  @override
  String toString() => 'CameraCutout.notch';
}

final class _HoleCutout extends CameraCutout {
  const _HoleCutout({
    required this.diameter,
    required this.top,
    this.left,
    this.right,
  }) : assert(diameter > 0),
       assert(left == null || right == null, 'Give left or right, not both.');

  final double diameter;
  final double top;
  final double? left;
  final double? right;

  @override
  Rect boundsOn(Size view) => Rect.fromCircle(
    center: Offset(switch ((left, right)) {
      (final l?, _) => l,
      (_, final r?) => view.width - r,
      _ => view.width / 2,
    }, top),
    radius: diameter / 2,
  );

  @override
  void paint(Canvas canvas, Rect screen, double perPoint, Color color) {
    final hole = boundsOn(screen.size / perPoint);
    canvas.drawCircle(
      screen.topLeft + hole.center * perPoint,
      diameter / 2 * perPoint,
      Paint()..color = color,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _HoleCutout &&
      other.diameter == diameter &&
      other.top == top &&
      other.left == left &&
      other.right == right;

  @override
  int get hashCode => Object.hash(diameter, top, left, right);

  @override
  String toString() =>
      'CameraCutout.hole(diameter: $diameter, top: $top'
      '${left == null ? '' : ', left: $left'}'
      '${right == null ? '' : ', right: $right'})';
}
