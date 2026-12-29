/// The user-lifecycle events reported to Colada.
library;

import 'package:meta/meta.dart';

import 'exceptions.dart';

/// A user-lifecycle event reported to Colada.
///
/// Your job is to fire the right event at the right moment.
///
/// [Purchase] and [Subscribe] require an amount and currency.
///
/// ```dart
/// await Colada.track(
///   const Purchase(amount: 49.99, currency: 'SAR', orderId: 'ORD-1'),
/// );
/// ```
///
/// If the same event also reaches the ad platforms from another integration
/// (your own pixel or your store platform), pass that integration's event
/// id so the platforms count it once — see `Colada.track`'s `eventId`:
///
/// ```dart
/// await Colada.track(
///   Purchase(amount: 249, currency: 'SAR', orderId: order.id),
///   eventId: storeEventId,
/// );
/// ```
///
/// There is no `Download` event: Colada reports it by itself.
@immutable
sealed class ColadaEvent {
  /// Creates an event.
  const ColadaEvent();

  /// Name of the event, e.g. `Purchase`.
  String get eventName;

  /// Event-specific fields.
  Map<String, Object?> get metadata;

  /// Throws [ColadaInvalidEventException] if this event cannot be sent.
  ///
  /// Called for you by `Colada.track`.
  @mustCallSuper
  void validate() {
    _validateMetadata(eventName, metadata);
  }

  /// Flat representation, for forwarding into your own analytics or logs.
  Map<String, Object?> toMap() => <String, Object?>{
        'eventName': eventName,
        'metadata': metadata,
      };

  @override
  String toString() => '$eventName($metadata)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ColadaEvent &&
          other.runtimeType == runtimeType &&
          other.eventName == eventName &&
          _mapEquals(other.metadata, metadata);

  @override
  int get hashCode => Object.hash(
        runtimeType,
        eventName,
        Object.hashAllUnordered(
          metadata.entries
              .map((MapEntry<String, Object?> e) => (e.key, e.value)),
        ),
      );
}

/// Fire immediately after a user successfully creates an account.
///
/// **Ordering matters.** Call this only *after* your own sign-up call has
/// returned and you have called `Colada.setUser`.
///
/// [name], [email], [phoneNumber] and [userMetadata] are optional and saved on
/// the user's profile. To save or update them outside sign-up, pass them to
/// `Colada.setUser` instead.
///
/// ```dart
/// // Right after your own sign-up call returns and you have set the user:
/// await Colada.setUser(user.id);
/// await Colada.track(
///   CompleteRegistration(name: user.name, email: user.email),
/// );
/// ```
final class CompleteRegistration extends ColadaEvent {
  /// Creates a registration event carrying whatever the sign-up form collected.
  ///
  /// Pass only fields your form actually captured; do not fabricate values to
  /// "complete" the record.
  const CompleteRegistration({
    this.name,
    this.email,
    this.phoneNumber,
    this.userMetadata = const <String, String>{},
    this.extras = const <String, Object?>{},
  });

  /// The user's full name, as your sign-up form captured it.
  final String? name;

  /// The user's email address.
  final String? email;

  /// The user's phone number, in international format.
  final String? phoneNumber;

  /// Extra string pairs saved on the user's profile, e.g. `{'plan': 'gold'}`.
  /// Keys must not be empty or contain `$` or `.`.
  final Map<String, String> userMetadata;

  /// Additional fields to retain against this event.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'CompleteRegistration';

  @override
  Map<String, Object?> get metadata => <String, Object?>{
        ...extras,
        if (phoneNumber != null) 'phoneNumber': phoneNumber,
        if (name != null) 'name': name,
        if (email != null) 'email': email,
        if (userMetadata.isNotEmpty) 'userMetadata': userMetadata,
      };

  /// Also rejects `userMetadata` keys that are not allowed.
  @override
  void validate() {
    super.validate();
    for (final key in userMetadata.keys) {
      if (key.isEmpty ||
          key.contains(r'$') ||
          key.contains('.') ||
          key.contains('\u0000') ||
          const {'__proto__', 'prototype', 'constructor'}.contains(key)) {
        throw ColadaInvalidEventException(
          eventName,
          'userMetadata key "$key" is not allowed: keys must not be empty, '
          r'contain "$", "." or a NUL, or be a prototype key.',
        );
      }
    }
  }
}

/// Fire when a user actually authenticates.
///
/// **Not on every app open.** Restoring a saved session is not a login — call
/// `Colada.setUser` for that and do not fire this event, or a daily-active user
/// generates dozens of conversion events per day.
///
/// ```dart
/// // In your login handler, after credentials are accepted:
/// await Colada.setUser(user.id);
/// await Colada.track(const Login());
/// ```
final class Login extends ColadaEvent {
  /// Creates a login event.
  const Login({this.extras = const <String, Object?>{}});

  /// Additional fields to attach.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'Login';

  @override
  Map<String, Object?> get metadata => extras;
}

/// Fire after a payment has successfully completed — not when it is initiated.
///
/// ```dart
/// // Once the payment gateway confirms the charge:
/// await Colada.track(
///   Purchase(amount: 49.99, currency: 'SAR', orderId: order.id),
/// );
/// ```
final class Purchase extends ColadaEvent {
  /// Creates a purchase event.
  ///
  /// All three fields are required.
  const Purchase({
    required this.amount,
    required this.currency,
    required this.orderId,
  });

  /// Transaction value, e.g. `49.99`.
  final double amount;

  /// ISO 4217 currency code, e.g. `SAR`.
  final String currency;

  /// Your system's order or transaction identifier.
  final String orderId;

  @override
  String get eventName => 'Purchase';

  @override
  Map<String, Object?> get metadata => <String, Object?>{
        'amount': amount,
        'currency': currency,
        'orderId': orderId,
      };

  @override
  void validate() {
    super.validate();
    _requireFinite(eventName, 'amount', amount);
    _requireNotBlank(eventName, 'currency', currency);
    _requireNotBlank(eventName, 'orderId', orderId);
  }
}

/// Fire when a subscription is activated.
///
/// ```dart
/// // After the subscription is confirmed active:
/// await Colada.track(const Subscribe(amount: 9.99, currency: 'SAR'));
/// ```
final class Subscribe extends ColadaEvent {
  /// Creates a subscription event.
  const Subscribe({required this.amount, required this.currency});

  /// Subscription value.
  final double amount;

  /// ISO 4217 currency code, e.g. `SAR`.
  final String currency;

  @override
  String get eventName => 'Subscribe';

  @override
  Map<String, Object?> get metadata => <String, Object?>{
        'amount': amount,
        'currency': currency,
      };

  @override
  void validate() {
    super.validate();
    _requireFinite(eventName, 'amount', amount);
    _requireNotBlank(eventName, 'currency', currency);
  }
}

/// Fire when a user adds an item to their cart.
///
/// Attach whatever context is useful via [extras].
///
/// ```dart
/// await Colada.track(
///   AddToCart(extras: {'itemId': item.id, 'price': item.price}),
/// );
/// ```
final class AddToCart extends ColadaEvent {
  /// Creates an add-to-cart event.
  const AddToCart({this.extras = const <String, Object?>{}});

  /// Additional fields to attach.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'AddToCart';

  @override
  Map<String, Object?> get metadata => extras;
}

/// Fire when a user starts the checkout flow, before payment.
///
/// ```dart
/// await Colada.track(
///   InitiateCheckout(extras: {'cartTotal': cartTotal}),
/// );
/// ```
final class InitiateCheckout extends ColadaEvent {
  /// Creates a checkout-started event.
  const InitiateCheckout({this.extras = const <String, Object?>{}});

  /// Additional fields to attach.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'InitiateCheckout';

  @override
  Map<String, Object?> get metadata => extras;
}

/// Fire when a user views a product, store page, or menu item.
///
/// ```dart
/// await Colada.track(
///   ViewContent(extras: {'contentId': product.id, 'type': 'product'}),
/// );
/// ```
final class ViewContent extends ColadaEvent {
  /// Creates a content-viewed event.
  const ViewContent({this.extras = const <String, Object?>{}});

  /// Additional fields to attach.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'ViewContent';

  @override
  Map<String, Object?> get metadata => extras;
}

/// Fire when a user submits an order, before payment is confirmed.
///
/// ```dart
/// await Colada.track(
///   PlaceAnOrder(extras: {'orderId': order.id, 'total': order.total}),
/// );
/// ```
final class PlaceAnOrder extends ColadaEvent {
  /// Creates an order-placed event.
  const PlaceAnOrder({this.extras = const <String, Object?>{}});

  /// Additional fields to attach.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'PlaceAnOrder';

  @override
  Map<String, Object?> get metadata => extras;
}

/// Fire when a user performs a search within the app.
///
/// ```dart
/// await Colada.track(
///   Search(extras: {'query': query, 'resultCount': results.length}),
/// );
/// ```
final class Search extends ColadaEvent {
  /// Creates a search event.
  const Search({this.extras = const <String, Object?>{}});

  /// Additional fields to attach.
  final Map<String, Object?> extras;

  @override
  String get eventName => 'Search';

  @override
  Map<String, Object?> get metadata => extras;
}

/// An event this SDK version does not have a type for.
///
/// ⚠️ **Android only.** On iOS, tracking a [RawEvent] throws
/// [ColadaUnsupportedException]. Prefer the typed events, which work everywhere.
///
/// ```dart
/// // Android only — prefer a typed event whenever one exists:
/// await Colada.track(
///   RawEvent(eventName: 'MyEvent', extras: {'foo': 'bar'}),
/// );
/// ```
final class RawEvent extends ColadaEvent {
  /// Creates an event named [eventName].
  const RawEvent({
    required this.eventName,
    this.extras = const <String, Object?>{},
  });

  @override
  final String eventName;

  /// Event-specific fields.
  final Map<String, Object?> extras;

  @override
  Map<String, Object?> get metadata => extras;

  @override
  void validate() {
    super.validate();
    _requireNotBlank(
        eventName.isEmpty ? 'RawEvent' : eventName, 'eventName', eventName);
    if (eventName == 'Download') {
      throw const ColadaInvalidEventException(
        'Download',
        'is reported automatically and must never be tracked by the app.',
      );
    }
  }
}

/// Throws unless [value] is a usable number.
void _requireFinite(String eventName, String field, double value) {
  if (!value.isFinite) {
    throw ColadaInvalidEventException(
      eventName,
      "requires a finite '$field', but got $value.",
    );
  }
}

/// Throws unless [value] contains something other than whitespace.
void _requireNotBlank(String eventName, String field, String value) {
  if (value.trim().isEmpty) {
    throw ColadaInvalidEventException(
      eventName,
      "requires a non-blank '$field'.",
    );
  }
}

/// Throws unless every metadata value can be sent.
void _validateMetadata(String eventName, Map<String, Object?> metadata) {
  for (final entry in metadata.entries) {
    _validateValue(eventName, entry.key, entry.value);
  }
}

void _validateValue(String eventName, String path, Object? value) {
  switch (value) {
    case null:
    case final bool _:
    case final String _:
      return;
    case final double d:
      if (!d.isFinite) {
        throw ColadaInvalidEventException(
          eventName,
          "metadata['$path'] is $d, which cannot be sent. Use a finite number.",
        );
      }
      return;
    case final num _:
      return;
    case final List<Object?> list:
      for (var i = 0; i < list.length; i++) {
        _validateValue(eventName, '$path[$i]', list[i]);
      }
      return;
    case final Map<Object?, Object?> map:
      for (final entry in map.entries) {
        if (entry.key is! String) {
          throw ColadaInvalidEventException(
            eventName,
            "metadata['$path'] has a non-String key (${entry.key.runtimeType}). "
            'Only String keys can be sent.',
          );
        }
        _validateValue(eventName, '$path.${entry.key}', entry.value);
      }
      return;
    default:
      throw ColadaInvalidEventException(
        eventName,
        "metadata['$path'] is a ${value.runtimeType}, which cannot be "
        'sent. Use null, bool, num, String, List or Map.',
      );
  }
}

/// Shallow map equality. Values are compared with `==`.
bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || b[entry.key] != entry.value) return false;
  }
  return true;
}
