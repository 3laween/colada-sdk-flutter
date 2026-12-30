import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut: 'android/src/main/kotlin/io/coladaapp/sdk/flutter/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'io.coladaapp.sdk.flutter'),
    swiftOut: 'ios/colada_sdk/Sources/colada_sdk/Messages.g.swift',
    copyrightHeader: 'pigeons/copyright_header.txt',
  ),
)
class NativeConfig {
  NativeConfig({
    required this.publicTenantKey,
    required this.debug,
    required this.strictMode,
    required this.automaticDeepLinkForwarding,
    required this.appleAdsAttribution,
    this.existingDeviceId,
  });

  String publicTenantKey;
  bool debug;
  bool strictMode;
  bool automaticDeepLinkForwarding;
  bool appleAdsAttribution;
  String? existingDeviceId;
}

class NativeDeferredDeepLink {
  NativeDeferredDeepLink({
    required this.extras,
  });

  Map<String, String> extras;
}

class NativeAttribution {
  NativeAttribution({
    required this.matched,
    required this.extras,
    this.matchMethod,
    this.utmSource,
    this.utmCampaign,
    this.utmMedium,
    this.utmContent,
    this.utmTerm,
    this.clickId,
    this.attributionId,
    this.tenantKey,
    this.deferredDeepLink,
  });

  bool matched;
  String? matchMethod;
  String? utmSource;
  String? utmCampaign;
  String? utmMedium;
  String? utmContent;
  String? utmTerm;
  String? clickId;
  String? attributionId;
  String? tenantKey;
  NativeDeferredDeepLink? deferredDeepLink;
  Map<String, Object?> extras;
}

class NativeLogRecord {
  NativeLogRecord({
    required this.level,
    required this.message,
    this.error,
  });

  String level;
  String message;
  String? error;
}

@HostApi()
abstract class ColadaHostApi {
  @async
  void initialize(NativeConfig config);

  @async
  bool isInitialized();

  @async
  String? deviceId();

  @async
  void setUser(
    String externalUserId,
    String? name,
    String? email,
    String? phoneNumber,
  );

  @async
  void clearUser();

  @async
  void track(String eventName, Map<String, Object?> metadata, String? eventId);

  @async
  void flush();

  @async
  NativeAttribution? currentAttribution();

  @async
  NativeDeferredDeepLink? consumeDeferredDeepLink();

  @async
  void handleDeepLink(String url);
}

@EventChannelApi()
abstract class ColadaEventChannels {
  NativeAttribution attributionResolved();

  NativeLogRecord logEmitted();
}
