import 'dart:ui' show Rect, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

/// An App Store creative asset: the wide artwork at the top of a product
/// page or in search results, on iOS 27 and iPadOS 27 or later. It is
/// uploaded separately from the screenshots.
///
/// Apple crops these to fit each device and orientation, so each has an art
/// safe area. Inside a creative asset's builder, a `SafeArea` widget keeps
/// its child in it.
///
/// The sizes and safe areas are those of Apple's specifications and design
/// templates:
/// https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications/
@immutable
class CreativeAsset {
  /// A size of your own, such as a smaller search results image. For the
  /// sizes Apple lists, use the presets.
  const CreativeAsset({
    required this.name,
    required this.pixelSize,
    required this.safeArea,
  });

  /// The header at the top of the product page: 3840 × 1646 px (21:9).
  static const CreativeAsset productPageHeader = CreativeAsset(
    name: 'product_page_header',
    pixelSize: Size(3840, 1646),
    safeArea: Rect.fromLTWH(1097, 493, 1646, 661),
  );

  /// The image in search results: 3840 × 2560 px (3:2), the largest size
  /// Apple accepts and the one its safe area is given for.
  static const CreativeAsset searchResults = CreativeAsset(
    name: 'search_results',
    pixelSize: Size(3840, 2560),
    safeArea: Rect.fromLTWH(836, 765, 2168, 1030),
  );

  /// One image for both places: 5244 × 2950 px (16:9). Use it instead of
  /// [productPageHeader] and [searchResults], not beside them.
  ///
  /// Its safe area is small, and sits above the middle of the image.
  static const CreativeAsset universal = CreativeAsset(
    name: 'universal',
    pixelSize: Size(5244, 2950),
    safeArea: Rect.fromLTWH(1921, 660, 1402, 962),
  );

  /// One image for each place: [productPageHeader] and [searchResults].
  static const List<CreativeAsset> perPlacement = [
    productPageHeader,
    searchResults,
  ];

  /// Used in file names, e.g. `product_page_header`.
  final String name;

  /// The image's size, in pixels.
  final Size pixelSize;

  /// The part that is never cropped, in pixels. Keep text and anything else
  /// that matters inside it.
  final Rect safeArea;

  /// [safeArea] as the distance in from each edge, in pixels.
  EdgeInsets get safeInsets => EdgeInsets.fromLTRB(
    safeArea.left,
    safeArea.top,
    pixelSize.width - safeArea.right,
    pixelSize.height - safeArea.bottom,
  );

  @override
  bool operator ==(Object other) =>
      other is CreativeAsset &&
      other.name == name &&
      other.pixelSize == pixelSize &&
      other.safeArea == safeArea;

  @override
  int get hashCode => Object.hash(name, pixelSize, safeArea);

  @override
  String toString() => 'CreativeAsset($name)';
}
