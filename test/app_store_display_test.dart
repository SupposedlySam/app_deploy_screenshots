import 'package:app_deploy_screenshots/app_deploy_screenshots.dart';
import 'package:app_deploy_screenshots/src/output/app_store_display.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

// The display type deliver would give each preset, worked out by hand from
// fastlane's deliver/lib/deliver/app_screenshot.rb (DEVICE_RESOLUTIONS and
// calculate_display_type).
void main() {
  String? of(Device d) => AppStoreDisplay.of(d, d.name);

  test('iPhone presets', () {
    expect(of(Device.appStoreIphone69), 'APP_IPHONE_67');
    expect(of(Device.iphone16ProMax), 'APP_IPHONE_67');
    expect(of(Device.iphone14Plus), 'APP_IPHONE_65');
    expect(of(Device.iphone16Pro), 'APP_IPHONE_61');
    expect(of(Device.iphone14), 'APP_IPHONE_58');
    expect(of(Device.iphone8Plus), 'APP_IPHONE_55');
    expect(of(Device.iphoneSE3), 'APP_IPHONE_47');
  });

  test('landscape is the same set', () {
    final landscape = Device.appStoreIphone69.copyWith(
      size: Size(
        Device.appStoreIphone69.size.height,
        Device.appStoreIphone69.size.width,
      ),
    );
    expect(of(landscape), 'APP_IPHONE_67');
  });

  test('iPad presets, and the 12.9" size deliver files as 13"', () {
    expect(of(Device.appStoreIpad13), 'APP_IPAD_PRO_3GEN_129');
    expect(of(Device.ipadProM4), 'APP_IPAD_PRO_3GEN_129');
    expect(of(Device.ipadPro11), 'APP_IPAD_PRO_3GEN_11');
    // 2048 x 2732 is both 12.9" (2nd gen) and 13": deliver picks 12.9"
    // only for a path naming it, so this preset uploads as 13".
    expect(of(Device.ipadPro12_9), 'APP_IPAD_PRO_3GEN_129');
    expect(
      AppStoreDisplay.of(Device.ipadPro12_9, 'x/app_ipad_pro_129/a.png'),
      'APP_IPAD_PRO_129',
    );
  });

  test('Apple TV and Vision Pro share a size; the path tells them apart', () {
    expect(of(Device.appleTV), 'APP_APPLE_TV');
    expect(of(Device.visionPro), 'APP_APPLE_VISION_PRO');
  });

  test('sizes deliver accepts one way only stay one way', () {
    Device px(double w, double h) =>
        Device(name: 'p', size: Size(w, h), platform: DevicePlatform.ios);
    expect(AppStoreDisplay.of(px(640, 1096), ''), 'APP_IPHONE_40');
    expect(AppStoreDisplay.of(px(1096, 640), ''), isNull);
    expect(AppStoreDisplay.of(px(1136, 600), ''), 'APP_IPHONE_40');
    expect(AppStoreDisplay.of(px(600, 1136), ''), isNull);
  });

  test('a size deliver rejects', () {
    expect(of(Device.phone), isNull); // 375 x 667 at 1x
    expect(of(Device.iphone11), isNull); // 414 x 896 at 1x
  });

  test('every type has a readable name', () {
    expect(AppStoreDisplay.describe('APP_IPHONE_DUO'), 'iPhone Duo');
    expect(AppStoreDisplay.describe('APP_IPHONE_67'), 'iPhone 6.9"');
  });
}
