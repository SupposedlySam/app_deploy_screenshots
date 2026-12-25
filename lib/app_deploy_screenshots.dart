// ignore_for_file: deprecated_member_use_from_same_package

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_deploy_screenshots/device.dart';
import 'package:app_deploy_screenshots/src/annotations.dart';
import 'package:app_deploy_screenshots/src/capture/capture_session.dart';
import 'package:app_deploy_screenshots/src/capture/capture_request.dart';
import 'package:app_deploy_screenshots/src/capture/screen_capturer.dart';
import 'package:app_deploy_screenshots/src/creative_asset.dart';
import 'package:app_deploy_screenshots/src/device_mockup.dart';
import 'package:app_deploy_screenshots/src/screenshot_pipeline.dart';
import 'package:app_deploy_screenshots/src/shot_loop.dart';

export 'src/screenshot_pipeline.dart' show WidgetSlideBuilder;
import 'package:app_deploy_screenshots/src/frame/marketing_frame.dart';
import 'package:app_deploy_screenshots/src/output/manifest_report.dart';
import 'package:app_deploy_screenshots/src/output/output_layout.dart';
import 'package:app_deploy_screenshots/src/output/output_paths.dart';
import 'package:app_deploy_screenshots/src/output/report.dart';
import 'package:app_deploy_screenshots/src/setup/channel_mocks.dart';
import 'package:app_deploy_screenshots/src/setup/fonts.dart';
import 'package:app_deploy_screenshots/src/status_bar.dart';
import 'package:app_deploy_screenshots/src/variant.dart';

export 'device.dart';
export 'src/png_encoder.dart' show encodeOpaquePng;
export 'extensions.dart';
export 'src/annotations.dart'
    show
        ScreenshotAnnotation,
        Spotlight,
        Callout,
        CalloutPlacement,
        MagnifierInset,
        MagnifierShape,
        Lift;
export 'src/capture/screen_capturer.dart' show CustomPump, DeviceSetup;
export 'src/creative_asset.dart' show CreativeAsset;
export 'src/device_mockup.dart'
    show DeviceMockup, ScreenCapture, ScreenCaptures;
export 'src/frame/device_style.dart'
    show
        DeviceStyle,
        DeviceBezel,
        DeviceShadow,
        DeviceOutline,
        DeviceGlow,
        ScreenCutout,
        ScreenCrop;
export 'src/frame/frame_decoration.dart' show FrameDecoration;
export 'src/frame/frame_layout.dart' show FrameLayout, FrameBleed, SlideLayout;
export 'src/frame/caption.dart' show Caption, CaptionEmphasis;
export 'src/frame/marketing_frame.dart'
    show ScreenshotFrame, MarketingFrame, FrameBackground;
export 'src/output/output_layout.dart' show OutputLayout, LocaleFolder;
export 'src/output/report.dart' show ScreenshotRecord;
export 'src/status_bar.dart' show StatusBarOverlay;
export 'src/store_listing.dart' show StoreListing;
export 'src/variant.dart'
    show ScreenshotVariant, ScreenshotContext, ScreenshotSource;

/// Function definition for allowing for custom file name building
typedef FileNameBuilder = String Function(Device device);

/// Store screenshots from widget tests.
///
/// The static methods here are the whole public surface. They delegate to
/// the capture pipeline in `src/`: setup, capture, framing and output.
class AppDeployScreenshots {
  static final _session = CaptureSession.shared;
  static final _pipeline = ScreenshotPipeline(_session);

  /// Comprehensive setup for screenshot tests with font loading and configuration
  ///
  /// This should be called in your `flutter_test_config.dart` or in `setUpAll`
  ///
  /// [loadFonts] - Whether to load custom fonts (recommended: true)
  /// [verbose] - Whether to print detailed setup information
  /// [mockPlatformChannels] - Whether to stub the `shared_preferences` and
  /// `receive_sharing_intent` channels, for apps using those plugins that
  /// fail without a platform. On by default, as in 1.x; the default becomes
  /// `false` in 2.0, so pass it explicitly if your tests rely on it.
  /// [loadEmojiFont] - Whether to load [emojiFontFamily] (see [loadEmojiFont])
  static Future<void> initialize({
    bool loadFonts = true,
    bool verbose = false,
    bool mockPlatformChannels = true,
    bool loadEmojiFont = true,
  }) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (verbose) debugPrint('🚀 Initializing screenshot test environment...');

    if (loadFonts) await loadAppFonts(verbose: verbose, skipOnError: true);

    try {
      await FontSetup.loadTextFont();
    } catch (e) {
      // Printed even when not verbose: captions would fall back to the
      // regular-only Roboto, and nothing else would say why.
      debugPrint('⚠️ app_deploy_screenshots: caption font not loaded: $e');
    }

    if (loadEmojiFont) {
      try {
        await AppDeployScreenshots.loadEmojiFont();
        if (verbose) debugPrint('  ✅ Loaded emoji font $emojiFontFamily');
      } catch (e) {
        // Printed even when not verbose: emoji would silently render as
        // boxes, and nothing else would say why.
        debugPrint('⚠️ app_deploy_screenshots: emoji font not loaded: $e');
      }
    }

    if (mockPlatformChannels) ChannelMocks.install(verbose: verbose);

    if (verbose) debugPrint('✅ Screenshot test environment ready!');
  }

  /// Font family of the bundled monochrome emoji font (Noto Emoji, SIL Open
  /// Font License 1.1).
  ///
  /// The test renderer cannot draw colour emoji, and it does not fall back
  /// between fonts on its own, so emoji render as empty boxes. Name this
  /// family as a fallback in the app's theme to draw them as clean outlines:
  ///
  /// ```dart
  /// ThemeData(
  ///   fontFamilyFallback: const [AppDeployScreenshots.emojiFontFamily],
  /// )
  /// ```
  ///
  /// This is safe to leave in a production theme. On a device the family
  /// does not exist, so it is skipped and the system emoji font is used.
  static const String emojiFontFamily = FontSetup.emojiFontFamily;

  /// Loads [emojiFontFamily]. [initialize] calls this by default.
  static Future<void> loadEmojiFont() => FontSetup.loadEmojiFont();

  /// Loads every font in the app's `FontManifest.json`, so text renders in
  /// real typefaces instead of the test font's black boxes.
  ///
  /// [verbose] - If true, prints detailed information about font loading progress
  /// [skipOnError] - If true, continues loading other fonts even if one fails
  static Future<void> loadAppFonts({
    bool verbose = false,
    bool skipOnError = true,
  }) => FontSetup.loadAppFonts(verbose: verbose, skipOnError: skipOnError);

  /// Captures [name] on every iOS and Android device in [Device.allDevices],
  /// into `app_deploy_screenshots/<platform>/<size>_<device>/`.
  ///
  /// For upload-ready store sizes only, use [forStores]. For store rules,
  /// see:
  /// * https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/
  /// * https://support.google.com/googleplay/android-developer/answer/9866151
  ///
  /// See [byDevices] for the other parameters.
  static Future<List<ScreenshotRecord>> byPlatform(
    WidgetTester tester,
    String name, {
    Finder? finder,
    CustomPump? customPump,
    DeviceSetup? deviceSetup,
    FileNameBuilder? fileNameBuilder,
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    int? order,
    StatusBarOverlay? statusBar,
    List<ScreenshotAnnotation> annotations = const [],
    ScreenshotFrame? frame,
  }) => _captureAll(
    tester,
    name,
    devices: [
      DevicePlatform.ios,
      DevicePlatform.android,
    ].expand(Device.byPlatform).toList(),
    pathFor: fileNameBuilder == null
        ? OutputPaths.platform
        : (device, context) =>
              OutputPaths.decorate(fileNameBuilder(context.device), context),
    finder: finder,
    customPump: customPump,
    deviceSetup: deviceSetup,
    variants: variants,
    order: order,
    statusBar: statusBar,
    annotations: annotations,
    frame: frame,
  );

  /// Captures [name] at the exact pixel sizes App Store Connect and Google
  /// Play ask for ([Device.appStore] and [Device.playStore]). By default
  /// into `app_deploy_screenshots/<platform>/<device>/`, one folder per
  /// upload slot; [output] chooses another layout, such as
  /// `OutputLayout.fastlane()`.
  ///
  /// See [byDevices] for the other parameters.
  static Future<List<ScreenshotRecord>> forStores(
    WidgetTester tester,
    String name, {
    List<Device> devices = const [...Device.appStore, ...Device.playStore],
    OutputLayout? output,
    @Deprecated('Use output: OutputLayout.folders(root). Removed in 2.0.')
    String? root,
    Finder? finder,
    CustomPump? customPump,
    DeviceSetup? deviceSetup,
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    int? order,
    StatusBarOverlay? statusBar,
    List<ScreenshotAnnotation> annotations = const [],
    ScreenshotFrame? frame,
  }) => _captureAll(
    tester,
    name,
    devices: devices,
    pathFor: _layout(output, root).pathsFor(devices, variants),
    finder: finder,
    customPump: customPump,
    deviceSetup: deviceSetup,
    variants: variants,
    order: order,
    statusBar: statusBar,
    annotations: annotations,
    frame: frame,
  );

  /// Renders a widget as a whole store slide, on every store size: a hero,
  /// a text poster, a photo with your logo, a stats page. It sits in the
  /// listing like any screenshot (same folders, [order] and [variants]),
  /// without touching the app under test, so it can go between captures.
  ///
  /// ```dart
  /// await AppDeployScreenshots.widgetForStores(
  ///   tester,
  ///   'hero',
  ///   order: 1,
  ///   builder: (context, shot) => const MyHeroSlide(),
  /// );
  /// ```
  ///
  /// The widget is laid out in points of [referenceSize] (a 6.9" iPhone),
  /// scaled by canvas area like captions, so one design keeps its
  /// proportions from a phone to a tablet canvas. `shot` gives the device,
  /// locale, brightness and canvas size.
  ///
  /// The widget gets a `MediaQuery`, text direction from the locale, a
  /// `Theme` ([theme], or one in the variant's brightness) and
  /// localizations: pass [localizationsDelegates] (e.g. your app's
  /// `AppLocalizations.localizationsDelegates`) for anything beyond English.
  static Future<List<ScreenshotRecord>> widgetForStores(
    WidgetTester tester,
    String name, {
    required WidgetSlideBuilder builder,
    List<Device> devices = const [...Device.appStore, ...Device.playStore],
    OutputLayout output = const OutputLayout.folders(),
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    int? order,
    Size referenceSize = const Size(440, 956),
    Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates,
    ThemeData Function(ScreenshotContext shot)? theme,
  }) {
    final pathFor = output.pathsFor(devices, variants);
    return ShotLoop.run(
      name,
      devices: devices,
      variants: variants,
      order: order,
      source: ScreenshotSource.widget,
      canvasFor: (device) => device.pixelSize,
      shoot: (context) => _pipeline.widget(
        tester,
        context,
        builder,
        path: pathFor(context.device, context),
        referenceSize: referenceSize,
        localizationsDelegates: localizationsDelegates,
        theme: theme?.call(context),
      ),
    );
  }

  /// Writes [frame] as a slide with no device, on every store size: a hero
  /// or text poster made from the background, caption and decorations
  /// alone, with no widget code.
  ///
  /// ```dart
  /// await AppDeployScreenshots.posterForStores(
  ///   tester,
  ///   'welcome',
  ///   order: 1,
  ///   frame: MarketingFrame(
  ///     background: FrameBackground.gradient(brandGradient),
  ///     caption: Caption(headline: 'Simple. Reliable. **Private.**',
  ///         emphasis: CaptionEmphasis.color(brandGreen)),
  ///     decorations: [FrameDecoration.image(logo, width: 140,
  ///         alignment: Alignment.bottomCenter)],
  ///   ),
  /// );
  /// ```
  ///
  /// Use `ScreenshotFrame.builder` to vary it by locale or brightness. It is
  /// an error for the builder to return null here.
  static Future<List<ScreenshotRecord>> posterForStores(
    WidgetTester tester,
    String name, {
    required ScreenshotFrame frame,
    List<Device> devices = const [...Device.appStore, ...Device.playStore],
    OutputLayout output = const OutputLayout.folders(),
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    int? order,
  }) {
    final pathFor = output.pathsFor(devices, variants);
    return ShotLoop.run(
      name,
      devices: devices,
      variants: variants,
      order: order,
      source: ScreenshotSource.poster,
      canvasFor: (device) => device.pixelSize,
      shoot: (context) {
        final resolved = frame.resolve(context);
        if (resolved == null) {
          throw ArgumentError(
            'posterForStores needs a frame, but the ScreenshotFrame.builder '
            'returned null for ${context.device.name} ${context.variant}.',
          );
        }
        final shot = context.copyWith(
          canvasSize: resolved.canvasSize ?? context.canvasSize,
        );
        return _pipeline.poster(
          tester,
          shot,
          resolved,
          path: pathFor(shot.device, shot),
        );
      },
    );
  }

  /// The layout in effect: [output], or folders under the deprecated
  /// [root].
  static OutputLayout _layout(OutputLayout? output, String? root) {
    assert(
      output == null || root == null,
      'Pass output: OutputLayout.folders(root) instead of both.',
    );
    return output ??
        (root == null
            ? const OutputLayout.folders()
            : OutputLayout.folders(root));
  }

  /// Renders one widget across several consecutive slides: a panorama that
  /// continues from one store screenshot to the next. [names] are the
  /// slides, left to right, numbered from [order]; the builder draws the
  /// whole strip, `names.length` canvases wide (`shot.canvasSize` is the
  /// strip's size), and each canvas-wide piece is written as its own
  /// screenshot.
  ///
  /// ```dart
  /// await AppDeployScreenshots.panoramaForStores(
  ///   tester,
  ///   ['plan', 'book', 'go'],
  ///   order: 2,
  ///   builder: (context, shot) => Stack(children: [
  ///     const Positioned.fill(child: BrandBackground()),
  ///     // A device straddling slides 1 and 2:
  ///     Positioned(left: 300, top: 220, width: 280,
  ///         child: DeviceMockup(screen: home.of(shot))),
  ///   ]),
  /// );
  /// ```
  ///
  /// Layout is in points of [referenceSize] per slide, so the strip is
  /// `names.length * 440` points wide by default.
  ///
  /// [order] is required because a panorama takes `names.length` places in
  /// the listing: number the slides around it to leave them free.
  /// `StoreListing.panorama` counts them for you.
  static Future<List<ScreenshotRecord>> panoramaForStores(
    WidgetTester tester,
    List<String> names, {
    required int order,
    required WidgetSlideBuilder builder,
    List<Device> devices = const [...Device.appStore, ...Device.playStore],
    OutputLayout output = const OutputLayout.folders(),
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    Size referenceSize = const Size(440, 956),
    Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates,
    ThemeData Function(ScreenshotContext shot)? theme,
  }) {
    return _pipeline.panoramaAll(
      tester,
      names: names,
      builder: builder,
      devices: devices,
      variants: variants,
      output: output,
      order: order,
      referenceSize: referenceSize,
      localizationsDelegates: localizationsDelegates,
      theme: theme,
    );
  }

  /// Renders a widget as App Store creative assets: the header at the top of
  /// the product page and the image in search results ([assets]).
  ///
  /// ```dart
  /// final home = await AppDeployScreenshots.captureScreens(
  ///   tester,
  ///   devices: const [Device.appStoreIphone69],
  /// );
  /// await AppDeployScreenshots.creativeAssets(
  ///   tester,
  ///   'launch',
  ///   builder: (context, shot) => ColoredBox(
  ///     color: brandBlue,
  ///     child: SafeArea(
  ///       child: Row(children: [
  ///         const Expanded(child: Text('Plan less. Fly more.')),
  ///         DeviceMockup(screen: home.of(shot)),
  ///       ]),
  ///     ),
  ///   ),
  /// );
  /// ```
  ///
  /// Apple crops these images on some devices. The art safe area, which it
  /// never crops, is the `MediaQuery` padding, so a [SafeArea] keeps its
  /// child inside. Text that reaches outside it prints a warning and is
  /// listed in [ScreenshotRecord.textOutsideSafeArea]; wrap text that is only
  /// decoration in [ExcludeSemantics]. Text painted by a `CustomPaint` or
  /// inside an image isn't checked. [writeReport] outlines the safe area on
  /// its contact sheets, never on the image itself.
  ///
  /// The layout is scaled so that every safe area covers as many points as
  /// [referenceSafeArea], in its own shape: about 446 × 179 for the header,
  /// 410 × 195 for search results and 342 × 234 for the universal image. So
  /// one text size suits all three.
  ///
  /// The images go in `creative_assets/` under [output]'s root, away from
  /// the screenshots, because fastlane would upload them as screenshots.
  /// Upload them in App Store Connect.
  ///
  /// `shot.creativeAsset` says which one is being drawn, and `shot.device` is
  /// [device], so `captures.of(shot)` finds its screen; for another device's,
  /// use `captures.of(shot.copyWith(device: ...))`. See [widgetForStores] for
  /// the other parameters.
  static Future<List<ScreenshotRecord>> creativeAssets(
    WidgetTester tester,
    String name, {
    required WidgetSlideBuilder builder,
    List<CreativeAsset> assets = CreativeAsset.perPlacement,
    Device device = Device.appStoreIphone69,
    OutputLayout output = const OutputLayout.folders(),
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    Size referenceSafeArea = const Size(400, 200),
    Iterable<LocalizationsDelegate<dynamic>>? localizationsDelegates,
    ThemeData Function(ScreenshotContext shot)? theme,
  }) => _pipeline.creativeAll(
    tester,
    name,
    builder: builder,
    assets: assets,
    device: device,
    variants: variants,
    output: output,
    referenceSafeArea: referenceSafeArea,
    localizationsDelegates: localizationsDelegates,
    theme: theme,
  );

  /// Captures the app on each of [devices] and [variants] and returns the
  /// screens instead of writing them, for laying out in a widget slide with
  /// [DeviceMockup]: two devices side by side, a before/after pair, or one
  /// device crossing a panorama.
  ///
  /// The status bar and [annotations] are drawn on each screen. Capture the
  /// same devices and variants the slide renders, so `captures.of(shot)`
  /// finds each one. The images are freed when the test ends.
  static Future<ScreenCaptures> captureScreens(
    WidgetTester tester, {
    List<Device> devices = const [...Device.appStore, ...Device.playStore],
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    Finder? finder,
    CustomPump? customPump,
    DeviceSetup? deviceSetup,
    StatusBarOverlay? statusBar,
    List<ScreenshotAnnotation> annotations = const [],
  }) {
    return _pipeline.captureAll(
      tester,
      devices: devices,
      variants: variants,
      request: CaptureRequest(
        finder: finder,
        customPump: customPump,
        deviceSetup: deviceSetup,
        statusBar: statusBar,
        annotations: annotations,
      ),
    );
  }

  /// The directory screenshots are written to unless a path says otherwise.
  static const String defaultRoot = OutputPaths.defaultRoot;

  /// Captures [name] on each of [devices] (default: iPhone 16 Pro and iPad
  /// Pro M4), once per variant.
  ///
  /// * [finder] captures one widget instead of the whole screen.
  /// * [customPump] replaces the default `pumpAndSettle`. Use a fixed pump
  ///   for screens that never settle (spinners, pulses).
  /// * [deviceSetup] runs first for every device, under its overrides.
  /// * [fileNameBuilder] chooses the path. By default it is
  ///   `app_deploy_screenshots/<device>.<name>.png`. The [order] prefix and
  ///   variant suffix are added to the file name either way, so
  ///   `home.png` becomes `01_home.dark.png`.
  /// * [variants] renders each device once per [ScreenshotVariant], e.g.
  ///   `[ScreenshotVariant.light, ScreenshotVariant.dark]` or
  ///   `ScreenshotVariant.matrix(...)`.
  /// * [order] is the screenshot's position in the store listing, from 1.
  ///   The stores list screenshots in upload order.
  /// * [statusBar] draws a clean status bar into the top safe area.
  /// * [annotations] draws spotlights, callouts and magnifiers.
  /// * [frame] composites the screenshot into store artwork.
  ///
  /// Returns a record of every image written.
  ///
  /// See also: [byPlatform], [forStores], [byDevice]
  static Future<List<ScreenshotRecord>> byDevices(
    WidgetTester tester,
    String name, {
    Finder? finder,
    CustomPump? customPump,
    DeviceSetup? deviceSetup,
    List<Device>? devices,
    FileNameBuilder? fileNameBuilder,
    List<ScreenshotVariant> variants = const [ScreenshotVariant.none],
    int? order,
    StatusBarOverlay? statusBar,
    List<ScreenshotAnnotation> annotations = const [],
    ScreenshotFrame? frame,
  }) {
    assert(devices == null || devices.isNotEmpty);
    return _captureAll(
      tester,
      name,
      devices: devices ?? const [Device.iphone16Pro, Device.ipadProM4],
      pathFor: fileNameBuilder == null
          ? OutputPaths.flat
          : (device, context) =>
                OutputPaths.decorate(fileNameBuilder(context.device), context),
      finder: finder,
      customPump: customPump,
      deviceSetup: deviceSetup,
      variants: variants,
      order: order,
      statusBar: statusBar,
      annotations: annotations,
      frame: frame,
    );
  }

  /// Captures one screenshot of [device] to [fileName].
  ///
  /// Output is a 24-bit PNG with no alpha channel, as Google Play and App
  /// Store Connect ask for. See [byDevices] for the parameters.
  ///
  /// [fileName] is used exactly as given; [order] and [variant] only
  /// describe the screenshot to builders and the manifest.
  ///
  /// See also: [byPlatform], [byDevices]
  static Future<ScreenshotRecord> byDevice(
    WidgetTester tester,
    String name, {
    required Device device,
    required String fileName,
    Finder? finder,
    DeviceSetup? deviceSetup,
    CustomPump? customPump,
    bool waitForImages = true,
    bool applyDeviceOverrides = true,
    ScreenshotVariant variant = ScreenshotVariant.none,
    int? order,
    StatusBarOverlay? statusBar,
    List<ScreenshotAnnotation> annotations = const [],
    ScreenshotFrame? frame,
  }) async {
    assert(
      !name.endsWith('.png'),
      'Screenshot names should not include file type',
    );
    final context = ScreenshotContext(
      name: name,
      device: variant.applyTo(device),
      variant: variant,
      order: order,
    );
    return _pipeline.screen(
      tester,
      context,
      CaptureRequest(
        finder: finder,
        deviceSetup: deviceSetup,
        customPump: customPump,
        waitForImages: waitForImages,
        applyDeviceOverrides: applyDeviceOverrides,
        statusBar: statusBar,
        annotations: annotations,
        frame: frame,
      ),
      path: fileName,
    );
  }

  static Future<List<ScreenshotRecord>> _captureAll(
    WidgetTester tester,
    String name, {
    required List<Device> devices,
    required String Function(Device device, ScreenshotContext context) pathFor,
    required Finder? finder,
    required CustomPump? customPump,
    required DeviceSetup? deviceSetup,
    required List<ScreenshotVariant> variants,
    required int? order,
    required StatusBarOverlay? statusBar,
    required List<ScreenshotAnnotation> annotations,
    required ScreenshotFrame? frame,
  }) async {
    assert(variants.isNotEmpty);
    assert(order == null || order > 0, 'order starts at 1');
    final records = <ScreenshotRecord>[];
    // Images are primed per device inside the capture, after its pumps.
    // Priming once up front is not enough: a widget laid out again at a new
    // device size (a list tile, a `ResizeImage` keyed by width) requests a
    // new image that nobody waits for, and the capture shows a placeholder.
    for (final device in devices) {
      for (final variant in variants) {
        final context = ScreenshotContext(
          name: name,
          device: variant.applyTo(device),
          variant: variant,
          order: order,
        );
        records.add(
          await byDevice(
            tester,
            name,
            device: device,
            fileName: pathFor(device, context),
            finder: finder,
            customPump: customPump,
            deviceSetup: deviceSetup,
            variant: variant,
            order: order,
            statusBar: statusBar,
            annotations: annotations,
            frame: frame,
          ),
        );
      }
    }
    return records;
  }

  /// Writes review material for everything under [root] (or [output]'s
  /// folder): `manifest.json` and one contact sheet per folder of
  /// screenshots in `_review/`.
  ///
  /// Also checks Google Play's guidance that text overlays cover no more than
  /// 20% of a screenshot. Every Play screenshot whose caption covers more
  /// than [playCaptionCoverageLimit] is printed and returned. It only warns,
  /// because the guidance is advice rather than an upload check; set the
  /// limit to null to skip it.
  ///
  /// Call it once screenshots are written, e.g. at the end of a test or in
  /// `tearDownAll`. Pass [tester] when calling inside a `testWidgets` body,
  /// so image work runs outside its fake-async zone.
  ///
  /// [root] stays alongside [output] (unlike the store methods' deprecated
  /// `root`) for screenshots written by [byDevices] or a custom
  /// `fileNameBuilder`, which have no layout.
  static Future<List<(String path, double coverage)>> writeReport({
    String? root,
    OutputLayout? output,
    WidgetTester? tester,
    bool manifest = true,
    bool contactSheets = true,
    int columns = 5,
    double? playCaptionCoverageLimit = 0.2,
  }) async {
    assert(
      output == null || root == null,
      'Pass either root or output, not both.',
    );
    return ManifestReport.write(
      root: output?.root ?? root ?? defaultRoot,
      session: _session,
      tester: tester,
      manifest: manifest,
      contactSheets: contactSheets,
      columns: columns,
      playCaptionCoverageLimit: playCaptionCoverageLimit,
    );
  }

  /// Render the closest [RepaintBoundary] of the [element] into an image.
  ///
  /// [pixelRatio] is image pixels per logical pixel for a boundary below the
  /// root view. The root view's layer is already in physical pixels.
  static Future<ui.Image> captureImage(
    Element element, {
    double pixelRatio = 1,
  }) => ScreenCapturer.captureImage(element, pixelRatio: pixelRatio);

  /// Waits for every [Image] widget and [BoxDecoration] image in the tree to
  /// finish decoding.
  static Future<void> primeAssets(WidgetTester tester) =>
      ScreenCapturer.primeAssets(tester);

  /// The `lib/` folder of [package] in the `package_config.json` at
  /// [configUri], or null if it is not listed.
  @Deprecated('Internal helper, no longer needed. Removed in 2.0.')
  @visibleForTesting
  static Uri? packageLibFromConfig(
    Uri configUri,
    Object? json,
    String package,
  ) => FontSetup.packageLibFromConfig(configUri, json, package);
}

/// An asset bundle that reads through to [rootBundle] without
/// [CachingAssetBundle]'s 10 KB string limit.
@Deprecated('Unused by the package. Removed in 2.0.')
class TestAssetBundle extends CachingAssetBundle {
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final data = await load(key);
    return utf8.decode(data.buffer.asUint8List());
  }

  @override
  Future<ByteData> load(String key) async => rootBundle.load(key);
}
