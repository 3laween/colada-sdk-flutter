import Colada
import Flutter
import UIKit

public class ColadaSdkPlugin: NSObject, FlutterPlugin, ColadaHostApi {
  private var initialized = false

  private var debug = false
  private var strictMode = false
  private var autoForward = true

  fileprivate var logEventSink: PigeonEventSink<NativeLogRecord>?

  private lazy var logStreamHandler = BridgeLogStreamHandler(plugin: self)

  fileprivate var attributionEventSink: PigeonEventSink<NativeAttribution>?

  private var attributionTask: Task<Void, Never>?

  private lazy var attributionStreamHandler = BridgeAttributionStreamHandler(plugin: self)

  private var pendingLinks: [URL] = []

  private static let maxPendingLinks = 5

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = ColadaSdkPlugin()
    ColadaHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    LogEmittedStreamHandler.register(
      with: registrar.messenger(),
      streamHandler: instance.logStreamHandler
    )
    AttributionResolvedStreamHandler.register(
      with: registrar.messenger(),
      streamHandler: instance.attributionStreamHandler
    )
    registrar.publish(instance)
    registrar.addApplicationDelegate(instance)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    ColadaHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
    stopObservingAttribution()
    logEventSink = nil
  }

  func initialize(config: NativeConfig, completion: @escaping (Result<Void, Error>) -> Void) {
    debug = config.debug
    strictMode = config.strictMode
    autoForward = config.automaticDeepLinkForwarding

    Task {
      do {
        try await ColadaSDK.shared.configure(
          apiKey: config.publicTenantKey,
          strictMode: false,
          debug: self.debug,
          existingDeviceId: config.existingDeviceId,
          logSink: self.makeNativeLogSink(),
          appleAdsAttribution: config.appleAdsAttribution
        )
        self.onMain {
          self.initialized = true
          self.emitLog(ColadaLogLevel.debug, "Native Colada iOS SDK configured.")
          self.drainPendingLinks()
          completion(.success(()))
        }
      } catch {
        self.onMain { completion(.failure(self.mapNativeError(error))) }
      }
    }
  }

  func isInitialized(completion: @escaping (Result<Bool, Error>) -> Void) {
    completion(.success(initialized))
  }

  func deviceId(completion: @escaping (Result<String?, Error>) -> Void) {
    guard initialized else {
      completion(.success(nil))
      return
    }
    Task {
      let identity = await ColadaSDK.shared.deviceIdentity
      self.onMain { completion(.success(identity)) }
    }
  }

  func setUser(
    externalUserId: String,
    name: String?,
    email: String?,
    phoneNumber: String?,
    completion: @escaping (Result<Void, Error>) -> Void
  ) {
    Task {
      do {
        try await ColadaSDK.shared.setExternalUserId(
          externalUserId, name: name, email: email, phoneNumber: phoneNumber)
        self.onMain { completion(.success(())) }
      } catch {
        self.onMain { completion(.failure(self.mapNativeError(error))) }
      }
    }
  }

  func clearUser(completion: @escaping (Result<Void, Error>) -> Void) {
    Task {
      await ColadaSDK.shared.clearUser()
      self.onMain { completion(.success(())) }
    }
  }

  func track(
    eventName: String,
    metadata: [String: Any?],
    eventId: String?,
    completion: @escaping (Result<Void, Error>) -> Void
  ) {
    guard let name = AttributionEventName(rawValue: eventName) else {
      completion(
        .failure(
          unsupported(
            feature: "custom event names",
            message:
              "The native iOS SDK accepts only its nine fixed event names, so '\(eventName)' "
              + "cannot be sent. Use one of the typed ColadaEvent subclasses instead.")))
      return
    }

    let userInfo = Self.userInfo(from: metadata)
    let sendAsRegistration = name == .completeRegistration && userInfo != nil
    let transmittable =
      sendAsRegistration ? Self.registrationKeys : Self.metadataKeys
    let dropped = metadata.keys.filter { !transmittable.contains($0) }.sorted()

    if !dropped.isEmpty,
      let error = reportUnsupported(
        feature: "custom event metadata",
        detail:
          "The native iOS SDK transmits only \(transmittable.sorted().joined(separator: ", ")) "
          + "on \(eventName). Dropped: \(dropped.joined(separator: ", ")). The event itself "
          + "was still sent.")
    {
      completion(.failure(error))
      return
    }

    if strictMode, let eventId, eventId.utf16.count > Self.maxEventIdLength {
      completion(
        .failure(
          coladaError(
            code: ColadaErrorCode.invalidEvent,
            message:
              "\(eventName) eventId must be at most \(Self.maxEventIdLength) characters "
              + "(got \(eventId.utf16.count)). The event was not sent.")))
      return
    }

    Task {
      do {
        let result: AttributionEventResult
        if sendAsRegistration {
          result = try await ColadaSDK.shared.reportRegistration(
            userInfo: userInfo, eventId: eventId)
        } else {
          result = try await ColadaSDK.shared.reportEvent(
            name, metadata: Self.eventMetadata(from: metadata), eventId: eventId)
        }
        let sent =
          result.success
          ? Self.sentMessage(eventName: eventName, duplicate: result.duplicate == true)
          : nil
        self.onMain {
          if self.debug, let sent { self.emitLog(ColadaLogLevel.info, sent) }
          completion(.success(()))
        }
      } catch {
        self.onMain { completion(.failure(self.mapNativeError(error))) }
      }
    }
  }

  func flush(completion: @escaping (Result<Void, Error>) -> Void) {
    Task {
      await ColadaSDK.shared.flush()
      self.onMain { completion(.success(())) }
    }
  }

  func currentAttribution(completion: @escaping (Result<NativeAttribution?, Error>) -> Void) {
    guard initialized else {
      completion(.success(nil))
      return
    }
    Task {
      let result = await ColadaSDK.shared.lastAttribution
      let native = result.map(Self.attribution(from:))
      self.onMain { completion(.success(native)) }
    }
  }

  func consumeDeferredDeepLink(
    completion: @escaping (Result<NativeDeferredDeepLink?, Error>) -> Void
  ) {
    guard initialized else {
      completion(.success(nil))
      return
    }
    Task {
      let link = await ColadaSDK.shared.consumeDeferredDeepLink()
      let native = link.map(Self.deferredDeepLink(from:))
      self.onMain { completion(.success(native)) }
    }
  }

  func handleDeepLink(url: String, completion: @escaping (Result<Void, Error>) -> Void) {
    if let parsed = URL(string: url) {
      report(parsed)
    } else {
      emitLog(ColadaLogLevel.warn, "Ignored a deep link that is not a valid URL: \(url)")
    }
    completion(.success(()))
  }

  public func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any] = [:]
  ) -> Bool {
    if let url = launchOptions[.url] as? URL {
      forward(url)
    }
    if let activities = launchOptions[.userActivityDictionary] as? [AnyHashable: Any] {
      for case let activity as NSUserActivity in activities.values {
        forward(universalLink: activity)
      }
    }
    return true
  }

  public func application(
    _ application: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    forward(url)
    return false
  }

  public func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([UIUserActivityRestoring]) -> Void
  ) -> Bool {
    forward(universalLink: userActivity)
    return false
  }

  private func forward(universalLink activity: NSUserActivity) {
    guard activity.activityType == NSUserActivityTypeBrowsingWeb,
      let url = activity.webpageURL
    else {
      return
    }
    forward(url)
  }

  private func forward(_ url: URL) {
    guard initialized else {
      if pendingLinks.count >= Self.maxPendingLinks {
        pendingLinks.removeFirst()
      }
      pendingLinks.append(url)
      emitLog(ColadaLogLevel.debug, "Buffered a deep link until initialize: \(url)")
      return
    }
    guard autoForward else {
      emitLog(
        ColadaLogLevel.debug,
        "Ignored a deep link because automaticDeepLinkForwarding is off: \(url)")
      return
    }
    report(url)
  }

  private func drainPendingLinks() {
    let links = pendingLinks
    pendingLinks.removeAll()
    if links.isEmpty { return }
    guard autoForward else {
      emitLog(
        ColadaLogLevel.debug,
        "Dropped \(links.count) buffered deep link(s): automaticDeepLinkForwarding is off.")
      return
    }
    emitLog(
      ColadaLogLevel.debug,
      "Replaying \(links.count) deep link(s) buffered before initialize.")
    for url in links { report(url) }
  }

  private func report(_ url: URL) {
    emitLog(ColadaLogLevel.debug, "Reported a deep link: \(url)")
    Task { _ = await ColadaSDK.shared.handleDeepLink(url) }
  }

  fileprivate func startObservingAttribution(sink: PigeonEventSink<NativeAttribution>) {
    attributionEventSink = sink
    attributionTask?.cancel()
    attributionTask = Task { [weak self] in
      let stream = await ColadaSDK.shared.observeAttribution()
      for await result in stream {
        guard let self, !Task.isCancelled else { return }
        let native = Self.attribution(from: result)
        self.onMain { self.attributionEventSink?.success(native) }
      }
    }
  }

  fileprivate func stopObservingAttribution() {
    attributionTask?.cancel()
    attributionTask = nil
    attributionEventSink = nil
  }

  private static func attribution(from result: AttributionHandshakeResult) -> NativeAttribution {
    return NativeAttribution(
      matched: result.matched,
      matchMethod: result.matchMethod,
      utmSource: result.utmSource,
      utmCampaign: result.utmCampaign,
      utmMedium: result.utmMedium,
      utmContent: result.utmContent,
      utmTerm: result.utmTerm,
      clickId: result.clickId,
      attributionId: result.attributionId,
      tenantKey: result.tenantKey,
      deferredDeepLink: deferredDeepLink(from: result),
      extras: result.extras.mapValues { $0 as Any? }
    )
  }

  private static func deferredDeepLink(from result: AttributionHandshakeResult)
    -> NativeDeferredDeepLink?
  {
    deferredDeepLink(fromExtras: result.extras)
  }

  private static func deferredDeepLink(from link: DeferredDeepLink) -> NativeDeferredDeepLink {
    NativeDeferredDeepLink(extras: link.extras)
  }

  private static func deferredDeepLink(fromExtras extras: [String: String])
    -> NativeDeferredDeepLink?
  {
    guard extras.keys.contains(where: { $0 != "isCoffeeSubscription" }) else {
      return nil
    }
    return NativeDeferredDeepLink(extras: extras)
  }

  private static let metadataKeys: Set<String> = ["amount", "currency", "orderId"]

  private static let registrationKeys: Set<String> = ["name", "email", "phoneNumber", "userMetadata"]

  static func sentMessage(eventName: String, duplicate: Bool) -> String {
    duplicate
      ? "\(eventName) event was already sent successfully."
      : "\(eventName) event sent successfully."
  }

  private static let maxEventIdLength = 256

  private static func userInfo(from metadata: [String: Any?]) -> ColadaUserInfo? {
    let name = string(metadata, "name")
    let email = string(metadata, "email")
    let phoneNumber = string(metadata, "phoneNumber")
    let userMetadata = stringPairs(metadata, "userMetadata")
    if name == nil, email == nil, phoneNumber == nil, userMetadata.isEmpty { return nil }
    return ColadaUserInfo(
      name: name, email: email, phoneNumber: phoneNumber, userMetadata: userMetadata)
  }

  private static func eventMetadata(from metadata: [String: Any?]) -> AttributionEventMetadata? {
    let amount = double(metadata, "amount")
    let currency = string(metadata, "currency")
    let orderId = string(metadata, "orderId")
    if amount == nil, currency == nil, orderId == nil { return nil }
    return AttributionEventMetadata(amount: amount, currency: currency, orderId: orderId)
  }

  private static func stringPairs(_ metadata: [String: Any?], _ key: String) -> [String: String] {
    guard let wrapped = metadata[key], let raw = wrapped as? [AnyHashable: Any] else { return [:] }
    var pairs: [String: String] = [:]
    for (rawKey, rawValue) in raw {
      if let pairKey = rawKey as? String, let value = rawValue as? String { pairs[pairKey] = value }
    }
    return pairs
  }

  private static func string(_ metadata: [String: Any?], _ key: String) -> String? {
    guard let wrapped = metadata[key] else { return nil }
    return wrapped as? String
  }

  private static func double(_ metadata: [String: Any?], _ key: String) -> Double? {
    guard let wrapped = metadata[key] else { return nil }
    if let value = wrapped as? Double { return value }
    if let value = wrapped as? NSNumber { return value.doubleValue }
    return nil
  }

  private func reportUnsupported(feature: String, detail: String) -> PigeonError? {
    if strictMode {
      return unsupported(feature: feature, message: detail)
    }
    emitLog(ColadaLogLevel.warn, "\(feature) is not supported on iOS. \(detail)")
    return nil
  }

  private func unsupported(feature: String, message: String) -> PigeonError {
    coladaError(
      code: ColadaErrorCode.unsupported,
      message: message,
      details: ["feature": feature, "platform": "iOS"]
    )
  }

  fileprivate func emitLog(_ level: String, _ message: String, error: String? = nil) {
    if level == ColadaLogLevel.debug && !debug { return }
    let record = NativeLogRecord(level: level, message: message, error: error)
    onMain { self.logEventSink?.success(record) }
  }

  private func makeNativeLogSink() -> ColadaLogSink {
    return { [weak self] level, message, error in
      let wire: String
      switch level {
      case .debug: wire = ColadaLogLevel.debug
      case .info: wire = ColadaLogLevel.info
      case .warn: wire = ColadaLogLevel.warn
      case .error: wire = ColadaLogLevel.error
      @unknown default: wire = ColadaLogLevel.info
      }
      let record = NativeLogRecord(
        level: wire,
        message: message,
        error: error.map { String(describing: $0) }
      )
      self?.onMain { self?.logEventSink?.success(record) }
    }
  }

  private func mapNativeError(_ error: Error) -> PigeonError {
    guard let error = error as? ColadaError else {
      return coladaError(
        code: ColadaErrorCode.network,
        message: "The native Colada SDK failed: \(error)"
      )
    }

    switch error {
    case .deliveryFailed(let attempts):
      return coladaError(
        code: ColadaErrorCode.deliveryFailed,
        message: "Delivery failed after \(attempts) attempts. The event will be sent later.",
        details: ["attempts": attempts]
      )

    case .encodingFailed:
      return coladaError(
        code: ColadaErrorCode.invalidEvent,
        message: "The request body could not be encoded."
      )

    case .networkError:
      return coladaError(
        code: ColadaErrorCode.network,
        message: "The request could not be sent."
      )

    case .missingExternalUserId:
      return coladaError(
        code: ColadaErrorCode.missingUser,
        message: "Call Colada.setUser before tracking an event on iOS."
      )

    case .backendRejected(let statusCode, let message):
      var details: [String: Any] = ["statusCode": statusCode]
      if let message { details["serverMessage"] = message }
      return coladaError(
        code: ColadaErrorCode.backendRejected,
        message: message ?? "The request was rejected.",
        details: details
      )

    case .invalidConversionValue:
      return coladaError(
        code: ColadaErrorCode.invalidEvent,
        message: "The SKAdNetwork conversion value was outside the valid range."
      )

    case .blockedByTrackingPrevention:
      return coladaError(
        code: ColadaErrorCode.trackingBlocked,
        message: "iOS blocked the request because App Tracking Transparency was not granted."
      )

    case .tokenExpired:
      return coladaError(
        code: ColadaErrorCode.tokenExpired,
        message: "The Colada session expired and could not be renewed."
      )

    case .deviceIdentityUnavailable:
      return coladaError(
        code: ColadaErrorCode.deviceIdentityUnavailable,
        message: "The device identity could not be read. Try again later."
      )

    case .invalidConfiguration(let reason):
      return coladaError(
        code: ColadaErrorCode.invalidConfig,
        message: reason
      )

    case .invalidExternalUserId:
      return coladaError(
        code: ColadaErrorCode.invalidConfig,
        message: "externalUserId must not be blank."
      )

    case .invalidEventMetadata(let reason):
      return coladaError(
        code: ColadaErrorCode.invalidEvent,
        message: reason
      )

    case .strictModeViolation(let operation, let underlying):
      return coladaError(
        code: ColadaErrorCode.invalidEvent,
        message: "\(operation) failed: \(underlying)"
      )

    @unknown default:
      return coladaError(
        code: ColadaErrorCode.network,
        message: "The native Colada SDK failed: \(error)"
      )
    }
  }

  fileprivate func onMain(_ block: @escaping () -> Void) {
    if Thread.isMainThread {
      block()
    } else {
      DispatchQueue.main.async(execute: block)
    }
  }

  private static func notImplemented(_ method: String) -> PigeonError {
    coladaError(
      code: ColadaErrorCode.notInitialized,
      message: "Colada.\(method) is not wired on iOS yet (arrives in Phases 10-12)."
    )
  }
}

private final class BridgeAttributionStreamHandler: AttributionResolvedStreamHandler {
  private weak var plugin: ColadaSdkPlugin?

  init(plugin: ColadaSdkPlugin) {
    self.plugin = plugin
  }

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<NativeAttribution>) {
    plugin?.startObservingAttribution(sink: sink)
  }

  override func onCancel(withArguments arguments: Any?) {
    plugin?.stopObservingAttribution()
  }
}

private final class BridgeLogStreamHandler: LogEmittedStreamHandler {
  private weak var plugin: ColadaSdkPlugin?

  init(plugin: ColadaSdkPlugin) {
    self.plugin = plugin
  }

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<NativeLogRecord>) {
    plugin?.logEventSink = sink
  }

  override func onCancel(withArguments arguments: Any?) {
    plugin?.logEventSink = nil
  }
}

enum ColadaLogLevel {
  static let debug = "debug"
  static let info = "info"
  static let warn = "warn"
  static let error = "error"
}

enum ColadaErrorCode {
  static let notInitialized = "colada/not-initialized"
  static let invalidConfig = "colada/invalid-config"
  static let invalidEvent = "colada/invalid-event"
  static let missingUser = "colada/missing-user"
  static let backendRejected = "colada/backend-rejected"
  static let deliveryFailed = "colada/delivery-failed"
  static let network = "colada/network"
  static let tokenExpired = "colada/token-expired"
  static let deviceIdentityUnavailable = "colada/device-identity-unavailable"
  static let trackingBlocked = "colada/tracking-blocked"
  static let unsupported = "colada/unsupported"
}

func coladaError(
  code: String,
  message: String,
  details: [String: Any]? = nil
) -> PigeonError {
  PigeonError(code: code, message: message, details: details)
}
