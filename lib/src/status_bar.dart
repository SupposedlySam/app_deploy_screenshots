import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../device.dart';
import 'text_style_ext.dart';
import 'status_bar_area.dart';

/// Draws a clean status bar into the top safe-area inset: `9:41`, full
/// signal, full Wi-Fi, full battery. That is the look store screenshots use,
/// and a widget test otherwise has no status bar at all.
///
/// The icons are plain vector shapes, so no platform assets or licensed fonts
/// are needed. The bar fills the device's safe-area inset along its
/// `statusBarEdge`, the top unless the device says otherwise; nothing is
/// drawn when that inset is 0.
///
/// The icon colour follows the app, as it would on a phone: the package reads
/// the [SystemUiOverlayStyle] the app publishes at the status bar (an
/// `AppBar`, or an `AnnotatedRegion<SystemUiOverlayStyle>`). With no style
/// published, icons contrast with the platform brightness. Set
/// [iconBrightness] to override.
@immutable
class StatusBarOverlay {
  const StatusBarOverlay({
    String? time,
    this.iconBrightness,
    this.style,
    this.fontFamily = PackageText.family,
    this.batteryLevel = 1.0,
  }) : assert(batteryLevel >= 0 && batteryLevel <= 1),
       _time = time;

  final String? _time;

  /// The clock text passed in, or `9:41` if none was. With none passed,
  /// Android status bars draw `9:30` instead, the time Google's own Play
  /// listings show; [timeFor] gives the text drawn on each platform.
  String get time => _time ?? '9:41';

  /// The clock text drawn on [platform]: the one passed in, else `9:41` on
  /// iOS (Apple's marketing time) and `9:30` on Android.
  String timeFor(DevicePlatform platform) =>
      _time ?? (platform == DevicePlatform.ios ? '9:41' : '9:30');

  /// [Brightness.dark] draws dark icons (for a light background),
  /// [Brightness.light] draws light icons. Null reads it from the app.
  final Brightness? iconBrightness;

  /// Which platform's layout to draw. Null follows `Device.platform`.
  final DevicePlatform? style;

  /// Font for the clock. Defaults to the Roboto that ships with this
  /// package.
  final String fontFamily;

  /// Battery fill, 0–1.
  final double batteryLevel;

  /// Paints the bar in the view's logical coordinates, with (0, 0) at the
  /// top-left of the screen.
  void paint(Canvas canvas, Device device, {required Brightness icons}) {
    final area = device.statusBarArea;
    if (area == null) return;
    final color = icons == Brightness.dark
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF);
    final platform = style ?? device.platform;
    if (device.statusBarEdge != StatusBarEdge.top) {
      _paintColumn(canvas, device, area, color, platform);
    } else if (platform == DevicePlatform.ios) {
      _paintIos(canvas, area.width, area.height, color);
    } else {
      _paintAndroid(canvas, area.width, area.height, color);
    }
  }

  /// A status bar running down a side of the screen, as on the iPhone Duo's
  /// outer display: the clock, then the icons, stacked below the camera.
  ///
  /// Placed from the Duo simulator's outer display (Xcode 27.2): the column
  /// is centred on the camera, not on the inset, and the clock's centre is
  /// 27 pt below the camera with Wi-Fi 37 pt below that. The simulator shows
  /// no signal or battery icon; they are stacked below Wi-Fi here, as a
  /// phone with service would show them.
  void _paintColumn(
    Canvas canvas,
    Device device,
    Rect area,
    Color color,
    DevicePlatform platform,
  ) {
    final camera = device.camera?.boundsOn(device.size);
    final under = camera != null && area.contains(camera.center)
        ? camera
        : null;
    final cx = under?.center.dx ?? area.center.dx;
    final clockY = (under?.bottom ?? area.top + 30) + 27;
    final clock = _text(timeFor(platform), 17, FontWeight.w600, color);
    clock.paint(
      canvas,
      Offset(cx - clock.width / 2, clockY - clock.height / 2),
    );

    final stack = <_Icon>[
      _Icon(16, (c, o) => _wifi(c, o, 16, color)),
      _Icon(18, (c, o) => _iosSignal(c, o, color)),
      _Icon(27, (c, o) => _iosBattery(c, o, color)),
    ];
    var y = clockY + 37;
    for (final icon in stack) {
      icon.paint(canvas, Offset(cx - icon.width / 2, y));
      y += 22;
    }
  }

  void _paintIos(Canvas canvas, double width, double height, Color color) {
    // A notched or Dynamic Island iPhone centres the clock and the icons in
    // the two "ears" beside the cutout. iPads and older iPhones align them to
    // the edges of a short bar. A tall bar on a wide screen, the iPhone Duo's
    // inner display, gathers both at the trailing end.
    final tall = height >= 44;
    if (tall && width >= 600) {
      _paintIosTrailing(canvas, width, height, color);
      return;
    }
    final ears = tall;
    final cy = ears ? math.min(height / 2, 30.0) : height / 2;
    final clock = _text(
      timeFor(DevicePlatform.ios),
      ears ? 17 : 14,
      FontWeight.w600,
      color,
    );

    if (ears) {
      clock.paint(
        canvas,
        Offset(width * 0.18 - clock.width / 2, cy - clock.height / 2),
      );
    } else {
      clock.paint(canvas, Offset(width < 600 ? 16 : 20, cy - clock.height / 2));
    }

    final cluster = _iosCluster(color);
    final x = ears
        ? width * 0.82 - _clusterWidth(cluster, _iosGap) / 2
        : width - (width < 600 ? 16 : 20) - _clusterWidth(cluster, _iosGap);
    _paintCluster(canvas, cluster, x, cy, _iosGap);
  }

  /// The clock and the icons together at the trailing end of a tall bar, as
  /// the iPhone Duo's inner display draws them when it is open upright.
  ///
  /// Placed from the Duo simulator (Xcode 27.2, iOS 27.2, 82 pt bar): the
  /// clock's centre is 48 pt down, the icons end 27 pt from the right edge,
  /// and the clock ends 15 pt before them. The simulator shows Wi-Fi alone,
  /// in a ring; the plain glyphs with signal and battery are drawn here, as a
  /// phone with service would show them and as the side column does.
  void _paintIosTrailing(
    Canvas canvas,
    double width,
    double height,
    Color color,
  ) {
    final cy = height * 48 / 82;
    final cluster = _iosCluster(color);
    final clusterLeft = width - 27 - _clusterWidth(cluster, _iosGap);
    _paintCluster(canvas, cluster, clusterLeft, cy, _iosGap);
    final clock = _text(
      timeFor(DevicePlatform.ios),
      17,
      FontWeight.w600,
      color,
    );
    clock.paint(
      canvas,
      Offset(clusterLeft - 15 - clock.width, cy - clock.height / 2),
    );
  }

  List<_Icon> _iosCluster(Color color) => [
    _Icon(18, (c, o) => _iosSignal(c, o, color)),
    _Icon(16, (c, o) => _wifi(c, o, 16, color)),
    _Icon(27, (c, o) => _iosBattery(c, o, color)),
  ];

  static const _iosGap = 5.0;
  static const _androidGap = 6.0;

  double _clusterWidth(List<_Icon> cluster, double gap) =>
      cluster.fold<double>(0, (w, i) => w + i.width) +
      gap * (cluster.length - 1);

  /// Paints [cluster] left to right from [left], centred on [cy].
  void _paintCluster(
    Canvas canvas,
    List<_Icon> cluster,
    double left,
    double cy,
    double gap,
  ) {
    var x = left;
    for (final icon in cluster) {
      icon.paint(canvas, Offset(x, cy));
      x += icon.width + gap;
    }
  }

  void _paintAndroid(Canvas canvas, double width, double height, Color color) {
    final cy = height / 2;
    final clock = _text(
      timeFor(DevicePlatform.android),
      14,
      FontWeight.w500,
      color,
    );
    clock.paint(canvas, Offset(16, cy - clock.height / 2));

    final cluster = <_Icon>[
      _Icon(16, (c, o) => _wifi(c, o, 16, color)),
      _Icon(14, (c, o) => _androidSignal(c, o, color)),
      _Icon(8, (c, o) => _androidBattery(c, o, color)),
    ];
    final left = width - 16 - _clusterWidth(cluster, _androidGap);
    _paintCluster(canvas, cluster, left, cy, _androidGap);
  }

  TextPainter _text(String text, double size, FontWeight weight, Color color) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: PackageText.withWeightAxis(
            TextStyle(
              fontFamily: fontFamily,
              fontSize: size,
              fontWeight: weight,
              color: color,
              height: 1.0,
              fontFamilyFallback: PackageText.fallback,
            ),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  // Each icon paints with `o` at its left edge, vertically centred.

  void _iosSignal(Canvas canvas, Offset o, Color color) {
    const barWidth = 3.0, spacing = 1.8;
    const heights = [4.0, 6.5, 9.0, 11.5];
    final paint = Paint()..color = color;
    for (var i = 0; i < heights.length; i++) {
      final left = o.dx + i * (barWidth + spacing);
      final bottom = o.dy + heights.last / 2;
      canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          bottom - heights[i],
          left + barWidth,
          bottom,
          const Radius.circular(1),
        ),
        paint,
      );
    }
  }

  void _wifi(Canvas canvas, Offset o, double width, Color color) {
    // Three concentric arcs over a wedge, opening upwards, drawn as filled
    // annular sectors so they read at any scale.
    final centre = Offset(o.dx + width / 2, o.dy + width * 0.36);
    final paint = Paint()..color = color;
    const sweep = math.pi / 2;
    const start = -math.pi / 2 - sweep / 2;
    final radii = [width * 0.64, width * 0.43, width * 0.22];
    const thickness = 0.13;
    for (final r in radii.take(2)) {
      final inner = r - width * thickness;
      final path = Path()
        ..arcTo(Rect.fromCircle(center: centre, radius: r), start, sweep, true)
        ..arcTo(
          Rect.fromCircle(center: centre, radius: inner),
          start + sweep,
          -sweep,
          false,
        )
        ..close();
      canvas.drawPath(path, paint);
    }
    final dot = Path()
      ..moveTo(centre.dx, centre.dy)
      ..arcTo(
        Rect.fromCircle(center: centre, radius: radii.last),
        start,
        sweep,
        false,
      )
      ..close();
    canvas.drawPath(dot, paint);
  }

  void _iosBattery(Canvas canvas, Offset o, Color color) {
    const bodyWidth = 24.5, bodyHeight = 12.0;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(o.dx, o.dy - bodyHeight / 2, bodyWidth, bodyHeight),
      const Radius.circular(3.8),
    );
    canvas.drawRRect(
      body.deflate(0.5),
      Paint()
        ..color = color.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final inner = body.deflate(2);
    canvas.drawRRect(
      RRect.fromLTRBR(
        inner.left,
        inner.top,
        inner.left + inner.width * batteryLevel,
        inner.bottom,
        const Radius.circular(2),
      ),
      Paint()..color = color,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        o.dx + bodyWidth + 1,
        o.dy - 2,
        o.dx + bodyWidth + 2.5,
        o.dy + 2,
        const Radius.circular(1),
      ),
      Paint()..color = color.withValues(alpha: 0.4),
    );
  }

  void _androidSignal(Canvas canvas, Offset o, Color color) {
    const size = 14.0;
    final path = Path()
      ..moveTo(o.dx, o.dy + size / 2)
      ..lineTo(o.dx + size, o.dy + size / 2)
      ..lineTo(o.dx + size, o.dy - size / 2)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _androidBattery(Canvas canvas, Offset o, Color color) {
    const w = 8.0, h = 14.0;
    final paint = Paint()..color = color;
    canvas.drawRect(Rect.fromLTWH(o.dx + 2.5, o.dy - h / 2, 3, 1.5), paint);
    final body = Rect.fromLTWH(o.dx, o.dy - h / 2 + 1.5, w, h - 1.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(1.2)),
      Paint()..color = color.withValues(alpha: 0.35),
    );
    final filled = body.height * batteryLevel;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(body.left, body.bottom - filled, body.right, body.bottom),
        const Radius.circular(1.2),
      ),
      paint,
    );
  }
}

class _Icon {
  _Icon(this.width, this.paint);
  final double width;
  final void Function(Canvas canvas, Offset leftCentre) paint;
}

/// The icon brightness a real device would use for [device]'s status bar:
/// the [SystemUiOverlayStyle] the app publishes there, else a contrast with
/// the platform brightness.
Brightness statusBarIconsFor(SystemUiOverlayStyle? published, Device device) {
  if (published != null) {
    // Android states the icon brightness; iOS states the brightness of the
    // bar *behind* the icons, which is the inverse. Prefer the field for the
    // platform being drawn, and fall back to the other.
    final ios = device.platform == DevicePlatform.ios;
    final iconField = published.statusBarIconBrightness;
    final barField = published.statusBarBrightness;
    final fromBar = barField == null
        ? null
        : (barField == Brightness.light ? Brightness.dark : Brightness.light);
    final resolved = ios ? (fromBar ?? iconField) : (iconField ?? fromBar);
    if (resolved != null) return resolved;
  }
  return device.brightness == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
}
