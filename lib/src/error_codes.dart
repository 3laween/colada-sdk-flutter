/// Error codes reported by the SDK.
library;

/// The error codes.
abstract final class ColadaErrorCode {
  /// A method was called before the SDK finished starting.
  static const String notInitialized = 'colada/not-initialized';

  /// The configuration was rejected by the SDK.
  static const String invalidConfig = 'colada/invalid-config';

  /// The event was rejected by the SDK.
  static const String invalidEvent = 'colada/invalid-event';

  /// An event was tracked before the user was identified. iOS only.
  static const String missingUser = 'colada/missing-user';

  /// The request was rejected.
  ///
  /// `details` carries `{'statusCode': int, 'serverMessage': String?}`.
  static const String backendRejected = 'colada/backend-rejected';

  /// Delivery failed.
  ///
  /// `details` carries `{'attempts': int}`.
  static const String deliveryFailed = 'colada/delivery-failed';

  /// The request could not be sent.
  static const String network = 'colada/network';

  /// The session expired.
  static const String tokenExpired = 'colada/token-expired';

  /// The device identity could not be read. iOS only.
  static const String deviceIdentityUnavailable =
      'colada/device-identity-unavailable';

  /// The OS blocked the request on privacy grounds. iOS only.
  static const String trackingBlocked = 'colada/tracking-blocked';

  /// The capability does not exist on this platform.
  ///
  /// `details` carries `{'feature': String, 'platform': String}`.
  static const String unsupported = 'colada/unsupported';

  /// Every code, for exhaustiveness checks in tests.
  static const List<String> values = <String>[
    notInitialized,
    invalidConfig,
    invalidEvent,
    missingUser,
    backendRejected,
    deliveryFailed,
    network,
    tokenExpired,
    deviceIdentityUnavailable,
    trackingBlocked,
    unsupported,
  ];
}
