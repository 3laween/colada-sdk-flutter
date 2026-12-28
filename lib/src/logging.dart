/// Diagnostic log records emitted by the SDK.
library;

import 'package:meta/meta.dart';

/// Severity of a [ColadaLogRecord].
enum ColadaLogLevel {
  /// Detailed tracing. Emitted only when `ColadaConfig.debug` is `true`.
  debug('debug'),

  /// Notable lifecycle events, such as attribution resolving.
  info('info'),

  /// Something unexpected that the SDK recovered from.
  ///
  /// Also used when a capability is unavailable on the current platform.
  warn('warn'),

  /// The SDK could not complete an operation.
  error('error');

  const ColadaLogLevel(this.wireValue);

  /// The raw value.
  final String wireValue;

  /// Maps a raw value to a level, falling back to [info] rather than throwing.
  static ColadaLogLevel fromWire(String? value) {
    for (final level in ColadaLogLevel.values) {
      if (level.wireValue == value?.toLowerCase()) return level;
    }
    return ColadaLogLevel.info;
  }
}

/// One diagnostic message from the SDK.
///
/// Delivered on `Colada.logs`. With `ColadaConfig.debug` off, only `warn` and
/// `error` records are emitted.
@immutable
class ColadaLogRecord {
  /// Creates a log record.
  const ColadaLogRecord({
    required this.level,
    required this.message,
    this.error,
  });

  /// Severity of this record.
  final ColadaLogLevel level;

  /// Human-readable text. Never contains a full tenant key.
  final String message;

  /// Associated error description, when there is one.
  final String? error;

  @override
  String toString() =>
      '[${level.name}] $message${error == null ? '' : ' ($error)'}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ColadaLogRecord &&
          other.level == level &&
          other.message == message &&
          other.error == error;

  @override
  int get hashCode => Object.hash(level, message, error);
}
