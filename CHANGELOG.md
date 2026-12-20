# Changelog

## Unreleased

- **`Colada.setUser` can save the user's profile.** New optional named parameters:
  `Colada.setUser(id, name: …, email: …, phoneNumber: …)`. The native SDKs send only values
  that changed, as an `UpdateUser` event, so calling it on every launch costs nothing.
- **`CompleteRegistration` gains `userMetadata`**, optional string pairs saved on the profile.
  Its contact fields now travel as the event's `userData`.
- Needs native Android and iOS versions with this API. The native pins are not bumped yet.

## 0.3.1

- **`debug: true` now prints the SDK's logs to the console.** Every record on `Colada.logs`
  is also printed with `debugPrint`, prefixed `[Colada]`, so you see them without listening to
  the stream. With `debug: false` nothing is printed, as before.
- **A log line when the SDK is ready:** `Colada SDK initialized.`, once `Colada.initialize`
  completes (with `debug: true`).
- **iOS: a log line when an event is sent:** `Purchase event sent successfully.` (with the
  event's own name) when the backend accepts it, or `Purchase event was already sent
  successfully.` when the backend already had it (with `debug: true`). It covers an event sent
  straight away, not one held until `setUser` or retried later.
- **iOS: App Store uploads no longer fail with ITMS-90208 when your app uses Swift Package
  Manager.** Pins native iOS `Colada` 0.3.1, which ships as a dynamic framework. If you added a
  build step that deletes `Colada.framework` from your app, **remove it before upgrading**:
  with that step left in, the app crashes at launch.
- **iOS: the native SDK now comes bundled with this plugin for CocoaPods apps.** CocoaPods
  Trunk stopped accepting new versions on 2 December 2026, so `Colada` 0.3.1 is not on
  CocoaPods. Apps that use CocoaPods need no change: run `pod install` after upgrading and the
  `Colada` pod goes away. Apps that use Swift Package Manager get the same version from the
  public Swift package, as before.
- **iOS: the SDK's privacy manifest now reaches your app with CocoaPods.** With 0.3.0 it was
  left out.
- No Dart API change. Native Android stays at `colada-android` 0.3.0.

## 0.3.0

- **Optional caller-supplied `eventId` on `Colada.track`.** New named parameter:
  `Colada.track(event, {String? eventId})`. If the same event also reaches the ad platforms
  from another integration (your own pixel or your store platform), pass that
  integration's event id so the platforms count it once:
  `await Colada.track(Purchase(amount: 249, currency: 'SAR', orderId: order.id), eventId: storeEventId);`.
  Dart trims the id and treats blank as absent; the native SDKs own the rest (an id over 256
  characters is not sent and logs a warning, or throws in `strictMode`) and only put it on the
  wire when supplied, keeping it through their retry queues. Existing calls are unchanged.
  On iOS it reaches both `reportEvent` and, for `CompleteRegistration` carrying user data,
  `reportRegistration`. Pigeon `ColadaHostApi.track` gains a nullable `eventId` argument.
- Pins native iOS `Colada` 0.3.0 and Android `colada-android` 0.3.0, the releases that add
  `eventId`.

## 0.2.7

- **Backend moved.** The SDK now talks to `https://api-ksa.coladaapp.io` instead of `https://backend.coladaapp.io`. Pins native iOS
  `Colada` 0.2.7 and Android `colada-android` 0.2.2. No Dart API change and no integration
  change; tenant keys are `pk_live_` as before.
- Supersedes 0.2.6, which pinned native versions that were never released and should not be
  used. (0.2.6 also accepted `pk_ksa_` keys; 0.2.7 does not.)

## 0.2.5

- **iOS: the session token is re-minted when the device id changes**, completing the
  `existingDeviceId` fix from 0.2.4 (native `Colada` 0.2.5). The backend embeds `deviceId`
  inside the `sdk/init` token, so a cached token kept asserting the *old* id on every
  authorized call even after the device id was healed — silently re-splitting the device
  until the token expired (~24h). The token now records the id it was minted for and
  refreshes on a mismatch (a third trigger alongside missing/expired); tokens from an older
  build are refreshed once. No Dart API change.

## 0.2.4

- **iOS: `existingDeviceId` is now honored, fixing two device ids for one device.** When a
  host app resolves its own device id before adopting the SDK, passing it via
  `ColadaConfig(existingDeviceId: ...)` makes the native iOS core (pinned to `Colada` 0.2.4)
  key attribution on that same id instead of minting its own — previously the iOS bridge
  refused `existingDeviceId`, so the app and the SDK reported one physical device under two
  `deviceId`s. Unlike Android's migration-only seed, iOS **force-adopts**: a supplied id that
  differs from the stored one overwrites it, healing a device that already split (it never
  overwrites on a transient Keychain read failure). Mirrors Android's
  `ColadaConfig.existingDeviceId`. No new Dart API — the field already existed.

## 0.2.3

- **iOS: the device id no longer rotates on reinstall/restore.** The native iOS core
  (pinned to `Colada` 0.2.3) now resolves device identity as
  `Keychain → identifierForVendor → UUID`, mirroring the Android core's `ANDROID_ID`
  waterfall. Previously a Keychain miss minted a brand-new random id, so one physical
  device could appear under several `deviceId`s on the attribution/events dashboard;
  `identifierForVendor` now lets iOS self-heal to the same id. `reset()` still severs the
  identity. No Dart API change — inherited from the native iOS core.

## 0.2.2

- **iOS: clipboard attribution now works on a fresh install.** On iOS the SDK now
  prompts for paste permission on first launch and keeps asking until the user
  allows, so the clipboard attribution token is read — matching Android and the
  behaviour the app had before adopting the SDK. Previously a fresh iOS install
  never prompted (a privacy-gated read that never fired), so the token was missed.
  No Dart API change: this is inherited from the native iOS core (pinned to
  `0.2.2`); your app gets it through the `Colada.initialize` you already call.

## 0.2.1

- **More reliable deep link attribution on iOS.** Re-engagement links now
  attribute correctly on iOS, matching Android — so campaigns that bring existing
  users back into your app are measured accurately on both platforms.
- **Clearer documentation.** Every event and method now includes a short
  description and a usage example.

## 0.2.0

Synced with the native cores' latest public API, and pins both natives at 0.2.0.
**Breaking** changes are marked — migrate before upgrading.

- **BREAKING — `ColadaDeferredDeepLink` is extras-only.** The typed `storeId`,
  `menuItemId` and `isCoffeeSubscription` properties were removed; the
  destination is now a single `Map<String, String> extras`. Colada's own fields
  appear under the keys `storeId` / `menuItemId` / `isCoffeeSubscription` (the
  last as `'true'`/`'false'`), alongside any tenant-specific fields. Migrate
  `link.storeId` → `link.extras['storeId']`, etc. `hasDestination` is now "any
  extras key other than `isCoffeeSubscription`". Both platforms populate the map
  identically.
- **BREAKING — `Purchase` / `Subscribe` required fields.** `Purchase` requires
  `amount` + `currency` + `orderId`, `Subscribe` requires `amount` + `currency`,
  all non-nullable. The implicit `'SAR'` currency default is gone — pass the
  currency explicitly. (These were already enforced in Dart; called out here for
  the record and because the native cores now reject a missing field.)
- **`clearUser()`** now maps to the native SDKs' explicit `clearUser()` on both
  platforms (previously `setExternalUserId(nil)` on iOS), so the outgoing user's
  queued events are flushed before the identity is cleared on iOS too.
- **Tracking before `setUser` is no longer an error on iOS.** Both platforms now
  buffer-and-hold the event and release it on the next `setUser`/`clearUser`.
  `ColadaMissingUserException` is retained for compatibility but is no longer
  raised for this case.
- **`Colada.logs` is now rich on iOS too.** The plugin registers a native
  `logSink` on both platforms (the iOS core gained one), so SDK records flow to
  the stream on iOS as well as Android. Verbosity follows `ColadaConfig.debug`.
- **Native cores pinned to 0.2.0.** Picks up the latest native attribution
  improvements. No Dart API or behavior change on the Flutter side.

## 0.1.1

First release. A single Flutter package bridging the native Colada Android and
iOS SDKs behind one async, type-safe Dart API.

- **Lifecycle:** `Colada.initialize`, `isInitialized`, `deviceId`, with
  client-side tenant-key validation.
- **Identity:** `setUser` / `clearUser`.
- **Events:** nine typed lifecycle events plus `RawEvent` (Android), as sealed
  classes with compile-time required fields; `track` and `flush`.
- **Attribution:** `attributionStream` (broadcast, replays the latest value),
  `attribution`, and `consumeDeferredDeepLink`.
- **Deep links:** automatic forwarding on both platforms — cold start, warm
  start, custom scheme, and Universal / App Links — with an opt-out
  (`automaticDeepLinkForwarding: false`) and a manual `handleDeepLink`.
- **Diagnostics:** `Colada.logs`, and a typed `ColadaException` hierarchy so no
  raw platform exception ever reaches the app.
- **Configuration:** `strictMode`, `debug`, and `existingDeviceId`.
- Documented platform differences in `doc/PLATFORM_DIFFERENCES.md`.
