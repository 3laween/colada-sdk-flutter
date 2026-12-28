/// Connects `Colada` to the platform code.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

import 'attribution.dart';
import 'config.dart';
import 'exception_mapper.dart';
import 'exceptions.dart';
import 'logging.dart';
import 'mappers.dart';
import 'messages.g.dart';

/// Connects `Colada` to the platform code.
@internal
class ColadaBridge {
  /// Creates a bridge.
  ColadaBridge({
    ColadaHostApi? hostApi,
    Stream<NativeAttribution> Function()? attributionSource,
    Stream<NativeLogRecord> Function()? logSource,
    void Function(String line)? printer,
  })  : _hostApi = hostApi ?? ColadaHostApi(),
        _attributionSource = attributionSource ?? attributionResolved,
        _logSource = logSource ?? logEmitted,
        _printer = printer ?? _debugPrint;

  /// The bridge every `Colada` call goes through.
  static ColadaBridge instance = ColadaBridge();

  /// Replaces [instance]. Test-only.
  @visibleForTesting
  static void setInstance(ColadaBridge bridge) {
    instance.dispose();
    instance = bridge;
  }

  /// Restores the real bridge. Test-only.
  @visibleForTesting
  static void resetInstance() {
    instance.dispose();
    instance = ColadaBridge();
  }

  final ColadaHostApi _hostApi;
  final Stream<NativeAttribution> Function() _attributionSource;
  final Stream<NativeLogRecord> Function() _logSource;

  /// Where log lines are printed.
  final void Function(String line) _printer;

  static void _debugPrint(String line) => debugPrint(line);

  /// `ColadaConfig.debug` from the last successful [initialize].
  bool _debug = false;

  StreamController<ColadaAttribution>? _attributionController;
  StreamSubscription<NativeAttribution>? _attributionSubscription;
  ColadaAttribution? _lastAttribution;

  StreamController<ColadaLogRecord>? _logController;
  StreamSubscription<NativeLogRecord>? _logSubscription;

  /// See `Colada.initialize`.
  Future<void> initialize(ColadaConfig config) => _guard(
        'initialize',
        () async {
          await _hostApi.initialize(configToNative(config));
          _debug = config.debug;
          _ensureAttributionStarted();
          _ensureLogsStarted();
          if (_debug) {
            _emitLog(
              const ColadaLogRecord(
                level: ColadaLogLevel.info,
                message: 'Colada SDK initialized.',
              ),
            );
          }
        },
      );

  /// See `Colada.isInitialized`.
  Future<bool> isInitialized() =>
      _guard('isInitialized', () => _hostApi.isInitialized());

  /// See `Colada.deviceId`.
  Future<String?> deviceId() => _guard('deviceId', () => _hostApi.deviceId());

  /// See `Colada.setUser`.
  Future<void> setUser(
    String externalUserId, {
    String? name,
    String? email,
    String? phoneNumber,
  }) =>
      _guard(
        'setUser',
        () => _hostApi.setUser(externalUserId, name, email, phoneNumber),
      );

  /// See `Colada.clearUser`.
  Future<void> clearUser() => _guard('clearUser', () => _hostApi.clearUser());

  /// See `Colada.track`.
  Future<void> track(
    String eventName,
    Map<String, Object?> metadata, {
    String? eventId,
  }) =>
      _guard('track', () => _hostApi.track(eventName, metadata, eventId));

  /// See `Colada.flush`.
  Future<void> flush() => _guard('flush', () => _hostApi.flush());

  /// See `Colada.attribution`.
  Future<ColadaAttribution?> currentAttribution() =>
      _guard('attribution', () async {
        final native = await _hostApi.currentAttribution();
        return native == null ? null : attributionFromNative(native);
      });

  /// See `Colada.consumeDeferredDeepLink`.
  Future<ColadaDeferredDeepLink?> consumeDeferredDeepLink() =>
      _guard('consumeDeferredDeepLink', () async {
        final native = await _hostApi.consumeDeferredDeepLink();
        return native == null ? null : deferredDeepLinkFromNative(native);
      });

  /// See `Colada.handleDeepLink`.
  Future<void> handleDeepLink(Uri uri) =>
      _guard('handleDeepLink', () => _hostApi.handleDeepLink(uri.toString()));

  /// See `Colada.attributionStream`.
  Stream<ColadaAttribution> get attributionStream {
    final controller = _ensureAttributionStarted();
    return _withReplay(_lastAttribution, controller.stream);
  }

  /// See `Colada.logs`.
  Stream<ColadaLogRecord> get logs => _ensureLogsStarted().stream;

  StreamController<ColadaAttribution> _ensureAttributionStarted() {
    final existing = _attributionController;
    if (existing != null) return existing;

    final controller = StreamController<ColadaAttribution>.broadcast();
    _attributionController = controller;
    _attributionSubscription = _attributionSource().listen(
      (NativeAttribution native) {
        final mapped = attributionFromNative(native);
        _lastAttribution = mapped;
        if (!controller.isClosed) controller.add(mapped);
      },
      onError: (Object error) {
        if (controller.isClosed) return;
        controller.addError(
          error is PlatformException
              ? mapPlatformException('attributionStream', error)
              : error,
        );
      },
    );
    return controller;
  }

  StreamController<ColadaLogRecord> _ensureLogsStarted() {
    final existing = _logController;
    if (existing != null) return existing;

    final controller = StreamController<ColadaLogRecord>.broadcast();
    _logController = controller;
    _logSubscription = _logSource().listen(
      (NativeLogRecord native) => _emitLog(logRecordFromNative(native)),
      onError: (Object _) {},
    );
    return controller;
  }

  /// Delivers [record], and prints it with `ColadaConfig.debug` on.
  void _emitLog(ColadaLogRecord record) {
    if (_debug) _printer('[Colada] $record');
    final controller = _logController;
    if (controller != null && !controller.isClosed) controller.add(record);
  }

  static Stream<T> _withReplay<T>(T? cached, Stream<T> upstream) async* {
    if (cached != null) yield cached;
    yield* upstream;
  }

  /// Runs [body], translating every platform failure into a [ColadaException].
  Future<T> _guard<T>(String method, Future<T> Function() body) async {
    try {
      return await body();
    } on PlatformException catch (error) {
      throw mapPlatformException(method, error);
    } on MissingPluginException {
      throw mapMissingPlugin(method);
    }
  }

  /// Releases the stream subscriptions. Test-only; the plugin lives as long as
  /// the app does.
  @visibleForTesting
  void dispose() {
    unawaited(_attributionSubscription?.cancel());
    unawaited(_logSubscription?.cancel());
    unawaited(_attributionController?.close());
    unawaited(_logController?.close());
    _attributionSubscription = null;
    _logSubscription = null;
    _attributionController = null;
    _logController = null;
    _lastAttribution = null;
    _debug = false;
  }
}
