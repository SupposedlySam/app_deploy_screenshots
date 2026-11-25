import 'package:flutter/painting.dart';

import '../device.dart';

/// Where a [Device]'s status bar is, for the parts of the package that draw
/// it, sample the app's style under it, or crop it. Not exported.
extension StatusBarArea on Device {
  /// The status bar's area in the view, in logical points: the `safeArea`
  /// inset along `statusBarEdge`, or null when that inset is 0.
  Rect? get statusBarArea {
    final (w, h) = (size.width, size.height);
    return switch (statusBarEdge) {
      StatusBarEdge.top when safeArea.top > 0 => Rect.fromLTWH(
        0,
        0,
        w,
        safeArea.top,
      ),
      StatusBarEdge.left when safeArea.left > 0 => Rect.fromLTWH(
        0,
        0,
        safeArea.left,
        h,
      ),
      StatusBarEdge.right when safeArea.right > 0 => Rect.fromLTWH(
        w - safeArea.right,
        0,
        safeArea.right,
        h,
      ),
      _ => null,
    };
  }
}
