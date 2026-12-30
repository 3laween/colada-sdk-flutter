/// Conversions between the public models and the generated types.
library;

import 'attribution.dart';
import 'config.dart';
import 'logging.dart';
import 'messages.g.dart';

/// Converts a config.
NativeConfig configToNative(ColadaConfig config) => NativeConfig(
      publicTenantKey: config.publicTenantKey,
      debug: config.debug,
      strictMode: config.strictMode,
      automaticDeepLinkForwarding: config.automaticDeepLinkForwarding,
      appleAdsAttribution: config.appleAdsAttribution,
      existingDeviceId: config.existingDeviceId,
    );

/// Converts an attribution.
ColadaAttribution attributionFromNative(NativeAttribution native) =>
    ColadaAttribution(
      matched: native.matched,
      matchMethod: ColadaMatchMethod.fromWire(native.matchMethod),
      utmSource: native.utmSource,
      utmCampaign: native.utmCampaign,
      utmMedium: native.utmMedium,
      utmContent: native.utmContent,
      utmTerm: native.utmTerm,
      clickId: native.clickId,
      attributionId: native.attributionId,
      tenantKey: native.tenantKey,
      deferredDeepLink: native.deferredDeepLink == null
          ? null
          : deferredDeepLinkFromNative(native.deferredDeepLink!),
      extras: Map<String, Object?>.unmodifiable(native.extras),
    );

/// Converts a deferred deep link.
ColadaDeferredDeepLink deferredDeepLinkFromNative(
  NativeDeferredDeepLink native,
) =>
    ColadaDeferredDeepLink(
      extras: Map<String, String>.unmodifiable(native.extras),
    );

/// Converts a log record.
ColadaLogRecord logRecordFromNative(NativeLogRecord native) => ColadaLogRecord(
      level: ColadaLogLevel.fromWire(native.level),
      message: native.message,
      error: native.error,
    );
