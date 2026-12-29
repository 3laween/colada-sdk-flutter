/// Translates platform errors into Colada exceptions.
library;

import 'package:flutter/services.dart';

import 'error_codes.dart';
import 'exceptions.dart';

/// Converts a [PlatformException] into the matching [ColadaException].
ColadaException mapPlatformException(String method, PlatformException error) {
  final details = error.details;
  final map = details is Map
      ? <String, Object?>{
          for (final MapEntry<Object?, Object?> e in details.entries)
            '${e.key}': e.value,
        }
      : const <String, Object?>{};

  switch (error.code) {
    case ColadaErrorCode.notInitialized:
      return ColadaNotInitializedException(method);

    case ColadaErrorCode.invalidConfig:
      return ColadaInvalidConfigException(
        map['fieldName'] as String? ?? 'config',
        error.message ?? 'was rejected by the native SDK.',
      );

    case ColadaErrorCode.invalidEvent:
      return ColadaInvalidEventException(
        map['eventName'] as String? ?? 'event',
        error.message ?? 'was rejected by the native SDK.',
      );

    case ColadaErrorCode.missingUser:
      return const ColadaMissingUserException();

    case ColadaErrorCode.backendRejected:
      return ColadaBackendRejectedException(
        (map['statusCode'] as num?)?.toInt() ?? 0,
        map['serverMessage'] as String? ?? error.message,
      );

    case ColadaErrorCode.deliveryFailed:
      return ColadaDeliveryFailedException(
        (map['attempts'] as num?)?.toInt() ?? 0,
      );

    case ColadaErrorCode.network:
      return ColadaNetworkException(error.message);

    case ColadaErrorCode.tokenExpired:
      return const ColadaTokenExpiredException();

    case ColadaErrorCode.deviceIdentityUnavailable:
      return const ColadaDeviceIdentityUnavailableException();

    case ColadaErrorCode.trackingBlocked:
      return const ColadaTrackingBlockedException();

    case ColadaErrorCode.unsupported:
      return ColadaUnsupportedException(
        feature: map['feature'] as String? ?? method,
        platform: map['platform'] as String? ?? 'this platform',
        alternative: map['alternative'] as String?,
      );

    default:
      return ColadaNetworkException(
        '${error.code}${error.message == null ? '' : ': ${error.message}'}',
      );
  }
}

/// Converts a [MissingPluginException] into a typed exception.
ColadaException mapMissingPlugin(String method) => ColadaUnsupportedException(
      feature: 'Colada.$method',
      platform: 'this platform',
      alternative: 'The Colada SDK supports Android and iOS only.',
    );
