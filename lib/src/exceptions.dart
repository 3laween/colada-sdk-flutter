/// Every failure the Colada SDK can report.
///
/// One sealed hierarchy, so you write one `catch` and get the same categories on
/// both platforms.
///
/// Because [ColadaException] is `sealed`, a `switch` over it is checked by the
/// compiler: adding a case in a future version breaks an exhaustive switch at
/// compile time rather than silently falling through at runtime.
///
/// ```dart
/// try {
///   await Colada.track(const Purchase(amount: 49.99, currency: 'SAR', orderId: 'ORD-1'));
/// } on ColadaMissingUserException {
///   // iOS only: setUser() has not been called yet.
/// } on ColadaException catch (e) {
///   log('Colada: ${e.message}');
/// }
/// ```
library;

import 'package:meta/meta.dart';

/// Base type for every error reported by the Colada SDK.
@immutable
sealed class ColadaException implements Exception {
  /// Creates an exception carrying a human-readable [message].
  const ColadaException(this.message);

  /// What went wrong, phrased so the fix is obvious from the message alone.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// A method was called before `Colada.initialize` completed.
///
/// Every call except `initialize` itself requires a started SDK. Initialize
/// once, as early as possible — ideally the first statement in `main()`, before
/// `runApp`.
final class ColadaNotInitializedException extends ColadaException {
  /// Creates the exception for the method named [method].
  const ColadaNotInitializedException(this.method)
      : super('Colada.$method was called before initialize() completed. '
            'Call Colada.initialize() first, as early as possible in main().');

  /// Name of the method that was called too early.
  final String method;
}

/// The configuration passed to `initialize` cannot be used.
///
/// Raised the same way on Android and iOS.
final class ColadaInvalidConfigException extends ColadaException {
  /// Creates the exception for [fieldName], describing the problem in [message].
  const ColadaInvalidConfigException(this.fieldName, String message)
      : super('ColadaConfig.$fieldName $message');

  /// The `ColadaConfig` property at fault, e.g. `publicTenantKey`.
  final String fieldName;
}

/// An event could not be built or is missing a required field.
///
/// Raised the same way on Android and iOS.
final class ColadaInvalidEventException extends ColadaException {
  /// Creates the exception for the event named [eventName].
  const ColadaInvalidEventException(this.eventName, String message)
      : super('$eventName $message');

  /// Wire name of the offending event, e.g. `Purchase`.
  final String eventName;
}

/// An event was tracked before the user was identified.
///
/// **iOS only.**
///
/// Call `Colada.setUser()` after sign-up, after login, **and** on app start
/// when restoring a saved session — then track.
final class ColadaMissingUserException extends ColadaException {
  /// Creates the exception.
  const ColadaMissingUserException()
      : super('An event was tracked before Colada.setUser() was called. Call '
            'setUser() first.');
}

/// The request was rejected and trying again cannot help.
///
/// For example a revoked key or a malformed field. Contrast
/// [ColadaDeliveryFailedException].
final class ColadaBackendRejectedException extends ColadaException {
  /// Creates the exception for HTTP [statusCode], with the server's own
  /// [serverMessage] when it supplied one.
  const ColadaBackendRejectedException(this.statusCode, [this.serverMessage])
      : super('The request was rejected with HTTP $statusCode'
            '${serverMessage == null ? '.' : ': $serverMessage'}');

  /// The HTTP status, e.g. `400`.
  final int statusCode;

  /// The error message, when there is one.
  final String? serverMessage;
}

/// The event could not be delivered yet.
///
/// The event is not lost: it is sent later.
final class ColadaDeliveryFailedException extends ColadaException {
  /// Creates the exception after [attempts] failed delivery attempts.
  const ColadaDeliveryFailedException(this.attempts)
      : super('Delivery failed after $attempts attempt(s). It will be '
            'sent later.');

  /// How many attempts were made.
  final int attempts;
}

/// The request could not be sent.
///
/// Usually the device is offline or the connection dropped.
final class ColadaNetworkException extends ColadaException {
  /// Creates the exception, optionally describing the underlying cause.
  const ColadaNetworkException([String? detail])
      : super('The request could not be sent'
            '${detail == null ? '.' : ': $detail'}');
}

/// The SDK session expired and could not be renewed.
///
/// Check the device clock and whether the key is still valid.
final class ColadaTokenExpiredException extends ColadaException {
  /// Creates the exception.
  const ColadaTokenExpiredException()
      : super('The Colada session expired and could not be renewed. Check the '
            'device clock and whether the tenant key is still valid.');
}

/// The device identity could not be read.
///
/// **iOS only.** Usually the device restarted and is still locked. Try again
/// later.
final class ColadaDeviceIdentityUnavailableException extends ColadaException {
  /// Creates the exception.
  const ColadaDeviceIdentityUnavailableException()
      : super('The device identity could not be read. Try again later.');
}

/// The OS blocked the request on privacy grounds.
///
/// **iOS only.** App Tracking Transparency has not been authorised.
final class ColadaTrackingBlockedException extends ColadaException {
  /// Creates the exception.
  const ColadaTrackingBlockedException()
      : super('The request was blocked by iOS tracking prevention. The network '
            'is fine — App Tracking Transparency has not been authorised.');
}

/// The requested capability does not exist on this platform.
///
/// Capabilities that are harmless to skip emit a warning on the log stream
/// instead, unless `ColadaConfig.strictMode` is on.
final class ColadaUnsupportedException extends ColadaException {
  /// Creates the exception for [feature], unsupported on [platform].
  const ColadaUnsupportedException({
    required this.feature,
    required this.platform,
    String? alternative,
  }) : super('$feature is not supported on $platform.'
            '${alternative == null ? '' : ' $alternative'}');

  /// The capability that is unavailable, e.g. `Custom event names`.
  final String feature;

  /// Platform on which it is unavailable, e.g. `iOS`.
  final String platform;
}
