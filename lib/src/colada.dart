/// The Colada SDK facade.
library;

import 'attribution.dart';
import 'bridge.dart';
import 'config.dart';
import 'events.dart';
import 'exceptions.dart';
import 'logging.dart';

/// The Colada SDK. This is the only type you call.
///
/// ### Integration in three steps
///
/// **1. Initialize**, once, as early as possible:
///
/// ```dart
/// Future<void> main() async {
///   WidgetsFlutterBinding.ensureInitialized();
///   await Colada.initialize(
///     const ColadaConfig(
///       publicTenantKey: String.fromEnvironment('COLADA_TENANT_KEY'),
///     ),
///   );
///   runApp(const MyApp());
/// }
/// ```
///
/// Initialize before `runApp`, not from a widget.
///
/// **2. Identify the user** after sign-up, after login, and on app start when
/// restoring a saved session:
///
/// ```dart
/// await Colada.setUser(user.id);
/// ```
///
/// **3. Track events** at the moments they happen. See [ColadaEvent].
///
/// Deep links need no step of their own: the plugin observes what the OS
/// delivers and reports it for you. See
/// [ColadaConfig.automaticDeepLinkForwarding].
///
/// ### What it guarantees
///
/// - **Never blocks.** Every method returns a `Future` that completes quickly;
///   network work happens in the background.
/// - **Only Colada types are thrown.** Every failure surfaces as a
///   [ColadaException], never a platform exception.
///
/// ### What differs by platform
///
/// Capabilities marked *Android only* or *iOS only* in these docs behave
/// differently on the other platform. [ColadaConfig.strictMode] makes those
/// differences loud during development.
abstract final class Colada {
  /// Starts the SDK. Call once, before `runApp`.
  ///
  /// Returns once the SDK has started; the rest continues in the background.
  /// Calling this more than once is safe — later calls are ignored.
  ///
  /// Throws [ColadaInvalidConfigException] if [config] cannot be used.
  static Future<void> initialize(ColadaConfig config) async {
    config.validate();
    return ColadaBridge.instance.initialize(config);
  }

  /// Whether [initialize] has completed successfully.
  ///
  /// You should not normally need this — every method is safe to call
  /// regardless, and throws [ColadaNotInitializedException] if the SDK is not
  /// running. It exists for diagnostics.
  static Future<bool> get isInitialized =>
      ColadaBridge.instance.isInitialized();

  /// This device's stable Colada identifier, or `null` before [initialize].
  ///
  /// Read-only. To carry over an identifier from a previous implementation, use
  /// [ColadaConfig.existingDeviceId].
  static Future<String?> get deviceId => ColadaBridge.instance.deviceId();

  /// Associates all subsequent events with a user.
  ///
  /// Call after sign-up, after login, **and** on app start when restoring a
  /// saved session. Identifying the user is not the same as a login *event*:
  /// restoring a session should call this and **not** fire [Login].
  ///
  /// [externalUserId] must be your own identifier for the user, the same one your
  /// server uses with Colada.
  ///
  /// [name], [email] and [phoneNumber] are optional and saved on the user's
  /// profile. A value left out (or blank) leaves the saved one unchanged. Pass
  /// [phoneNumber] in international format (`+9665…`), unhashed.
  ///
  /// ```dart
  /// await Colada.setUser(user.id, phoneNumber: user.phone, email: user.email);
  /// ```
  ///
  /// Throws [ColadaInvalidConfigException] if [externalUserId] is blank.
  static Future<void> setUser(
    String externalUserId, {
    String? name,
    String? email,
    String? phoneNumber,
  }) async {
    if (externalUserId.trim().isEmpty) {
      throw const ColadaInvalidConfigException(
        'externalUserId',
        'must not be blank.',
      );
    }
    return ColadaBridge.instance.setUser(
      externalUserId,
      name: name,
      email: email,
      phoneNumber: phoneNumber,
    );
  }

  /// Clears the current user. Call on logout.
  ///
  /// Later activity is not attributed to this user.
  ///
  /// ```dart
  /// await Colada.clearUser();
  /// ```
  static Future<void> clearUser() => ColadaBridge.instance.clearUser();

  /// Reports a user-lifecycle event. See [ColadaEvent] for when to fire each.
  ///
  /// Throws [ColadaInvalidEventException] if the event is malformed.
  ///
  /// ⚠️ Do not gate your UI on the returned `Future`. On iOS it can take longer to
  /// complete, and can throw [ColadaDeliveryFailedException] or
  /// [ColadaBackendRejectedException].
  ///
  /// Tracking before [setUser] is **not** an error, but call [setUser] first when
  /// you can.
  ///
  /// ### Deduplicating with another integration
  ///
  /// If the same event also reaches the ad platforms from another integration
  /// (your own pixel or your store platform), pass that integration's
  /// event id as [eventId] so the platforms count it once:
  ///
  /// ```dart
  /// await Colada.track(
  ///   Purchase(amount: 249, currency: 'SAR', orderId: order.id),
  ///   eventId: storeEventId,
  /// );
  /// ```
  ///
  /// Give every event its own id: use the id your other integration sent for
  /// that same event, and pass nothing for an event it doesn't send. Reusing one
  /// id for two different events drops the second one.
  ///
  /// [eventId] is optional. It is trimmed, and a blank value is ignored. An id
  /// longer than 256 characters is not sent: a warning is logged (see [logs]), or
  /// the call throws when [ColadaConfig.strictMode] is on.
  static Future<void> track(ColadaEvent event, {String? eventId}) async {
    event.validate();
    final trimmed = eventId?.trim();
    return ColadaBridge.instance.track(
      event.eventName,
      event.metadata,
      eventId: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
    );
  }

  /// Asks the SDK to send any waiting events now.
  ///
  /// Rarely needed — events are sent automatically. Useful before a logout.
  ///
  /// ```dart
  /// // e.g. just before signing the user out:
  /// await Colada.flush();
  /// await Colada.clearUser();
  /// ```
  static Future<void> flush() => ColadaBridge.instance.flush();

  /// The attribution resolved for this device, or `null` if it has not resolved
  /// yet.
  ///
  /// Prefer [attributionStream]: reading this right after [initialize] will
  /// normally give you `null`.
  static Future<ColadaAttribution?> get attribution =>
      ColadaBridge.instance.currentAttribution();

  /// Attribution results, as they resolve.
  ///
  /// A broadcast stream that **replays the most recent result to a new
  /// listener**, so subscribing late cannot cause you to miss it.
  ///
  /// ```dart
  /// Colada.attributionStream.listen((result) {
  ///   if (result.matched) log('campaign: ${result.utmCampaign}');
  /// });
  /// ```
  static Stream<ColadaAttribution> get attributionStream =>
      ColadaBridge.instance.attributionStream;

  /// Returns the pending deferred deep link, or `null` if there is none.
  ///
  /// **Consumes it:** the second call returns `null`. That is deliberate — a
  /// returning user should not be teleported to a campaign landing page on
  /// every launch.
  ///
  /// Call once, after the user reaches a point where navigation makes sense —
  /// typically after your splash screen hands off, or after sign-up. Check
  /// [ColadaDeferredDeepLink.hasDestination] before navigating.
  ///
  /// ```dart
  /// final link = await Colada.consumeDeferredDeepLink();
  /// if (link != null && link.hasDestination) {
  ///   navigateToStore(link.extras['storeId']);
  /// }
  /// ```
  static Future<ColadaDeferredDeepLink?> consumeDeferredDeepLink() =>
      ColadaBridge.instance.consumeDeferredDeepLink();

  /// Reports a deep link.
  ///
  /// **You normally do not call this.** The plugin forwards incoming links for
  /// you; see [ColadaConfig.automaticDeepLinkForwarding]. Call it only if you
  /// set that to `false`, or for a link that reaches your app by some route the
  /// OS does not deliver as a URL.
  ///
  /// Safe to call with any link.
  static Future<void> handleDeepLink(Uri uri) =>
      ColadaBridge.instance.handleDeepLink(uri);

  /// Diagnostic log records from the SDK.
  ///
  /// A broadcast stream, useful for piping SDK diagnostics into your own crash
  /// reporter. Set [ColadaConfig.debug] for verbose records.
  ///
  /// ```dart
  /// Colada.logs.listen((record) => myCrashReporter.log(record.message));
  /// ```
  static Stream<ColadaLogRecord> get logs => ColadaBridge.instance.logs;
}
