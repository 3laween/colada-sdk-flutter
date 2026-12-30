# Changelog

## Unreleased

- iOS: Apple Ads installs are measured, on iOS 14.3 and later. On by default; turn it off with
  `ColadaConfig.appleAdsAttribution`.

## 0.4.3

- Bug fixes and stability improvements.
- Native SDKs 0.4.3.

## 0.4.2

- Bug fixes and stability improvements.
- Native Android SDK 0.4.2.

## 0.4.1

- Attribution fixes on iOS and Android.
- Native SDKs 0.4.1.

## 0.4.0

- `Colada.setUser` accepts optional `name`, `email` and `phoneNumber`.
- `CompleteRegistration` accepts optional `userMetadata`.
- `debug: true` prints the SDK's logs to the console.
- iOS: fixes App Store upload error ITMS-90208 with Swift Package Manager. Remove any build
  step that deletes `Colada.framework` before upgrading.
- iOS: the native SDK is bundled with the plugin for CocoaPods apps. Run `pod install` after
  upgrading.
- Native SDKs 0.4.0.

## 0.3.0

- Optional `eventId` on `Colada.track`.
- Native SDKs 0.3.0.

## 0.2.7

- Replaces 0.2.6, which should not be used.

## 0.2.5

- iOS fix for apps that pass `existingDeviceId`.

## 0.2.4

- iOS supports `existingDeviceId`.

## 0.2.3

- iOS device id fixes.

## 0.2.2

- iOS attribution fix on fresh installs.

## 0.2.1

- iOS deep link attribution fixes.
- Documentation improvements.

## 0.2.0

- **Breaking:** `ColadaDeferredDeepLink` exposes `extras` in place of `storeId`, `menuItemId`
  and `isCoffeeSubscription`. Use `link.extras['storeId']`.
- **Breaking:** `Purchase` requires `amount`, `currency` and `orderId`; `Subscribe` requires
  `amount` and `currency`. There is no default currency.
- `clearUser()`, events tracked before `setUser`, and `Colada.logs` now behave the same on
  iOS and Android.
- Native SDKs 0.2.0.

## 0.1.1

- First release.
