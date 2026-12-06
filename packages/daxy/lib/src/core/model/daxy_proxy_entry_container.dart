import 'dart:async';

import 'package:daxy_common/daxy_common.dart';
import 'package:intl/intl.dart';

/// Pairs a proxied [request] with its optional [response].
///
/// This is the GUI's representation of a single conversation with the Daxy
/// server: a request arrives first and is stored, and the matching response is
/// attached later (looked up by [id]).  The container is observable so the
/// request list can re-render when the response or the matching [interceptor]
/// arrives.
class DaxyProxyEntryContainer({
  /// The request [DaxyProxyEntry] that started this conversation.
  required final DaxyProxyEntry request,
}) {
  this {
    // Build the initial display snapshot, which reports "RUNNING" until a
    // response has arrived.
    _display = DaxyProxyEntryContainerDisplay(container: this);
  }

  /// Broadcast stream used to notify the GUI that this container changed.
  final _streamController = StreamController<void>.broadcast();

  late DaxyProxyEntryContainerDisplay _display;
  String? _interceptor;
  DaxyProxyEntry? _response;

  /// A display snapshot of the fields currently shown in the request list.  It
  /// is rebuilt whenever [response] changes so the cached strings stay current.
  DaxyProxyEntryContainerDisplay get display => _display;

  /// The elapsed time between the request and its response, or `null` while the
  /// response is still in flight.
  Duration? get duration => _response == null
      ? null
      : Duration(
          milliseconds:
              _response!.timestamp.millisecondsSinceEpoch -
              request.timestamp.millisecondsSinceEpoch,
        );

  /// The conversation id, which matches the id of both the [request] and its
  /// eventual [response].
  String get id => request.id;

  /// Whether an interceptor has matched and intercepted this conversation.
  bool get intercepted => _interceptor != null;

  /// The id of the interceptor that matched this conversation, or `null`.
  String? get interceptor => _interceptor;

  String get method => request.method;

  String get plugin => request.plugin;

  /// The response [DaxyProxyEntry], or `null` until it arrives.
  DaxyProxyEntry? get response => _response;

  /// The HTTP status of the response, or `null` before it arrives.
  String? get status => _response?.context['status']?.toString();

  Uri get uri => request.uri;

  /// Sets the matching interceptor id and notifies listeners.
  set interceptor(String? interceptor) {
    _interceptor = interceptor;
    notifyListeners();
  }

  /// Attaches the response for this conversation, rebuilds the cached [display],
  /// and notifies listeners.
  set response(DaxyProxyEntry? value) {
    _response = value;
    _display = DaxyProxyEntryContainerDisplay(container: this);
    notifyListeners();
  }

  /// Closes the underlying stream.
  void dispose() {
    _streamController.close();
  }

  /// Notifies listeners that this container has changed.
  void notifyListeners() => _streamController.add(null);

  /// Returns the broadcast stream listeners subscribe to.
  Stream<void> toStream() => _streamController.stream;
}

/// A pre-formatted, immutable snapshot of the fields shown for a
/// [DaxyProxyEntryContainer] in the request list.
///
/// Recomputing all of these strings on every render is expensive, so the
/// container caches a [DaxyProxyEntryContainerDisplay] and rebuilds it only when
/// the response (and therefore the duration/status/size) changes.
class DaxyProxyEntryContainerDisplay({
  required DaxyProxyEntryContainer container,
}) {
  this
    : // No response yet means the call is still in flight.
      duration = container.duration == null
          ? 'RUNNING'
          : '${container.duration!.inMilliseconds / 1000.0} s',
      method = container.method.toUpperCase(),
      start = _timeFormat.format(container.request.timestamp),
      // An absent status (no response yet) is shown as "RUNNING".
      status = container.status?.toUpperCase() ?? 'RUNNING',
      // A missing body size is shown as a placeholder.
      size = _getSize(container.response?.size('body')) ?? '...',
      uri = _removeQuery(container.uri);

  /// Formats the start time of a request as `HH:mm:ss`.
  static final _timeFormat = DateFormat('HH:mm:ss');

  /// Formatted request duration in seconds, or `'RUNNING'` while pending.
  final String duration;

  /// The upper-cased HTTP method.
  final String method;

  /// The human-readable response body size, or `'...'` when unknown.
  final String size;

  /// The formatted start time (`HH:mm:ss`).
  final String start;

  /// The upper-cased HTTP status, or `'RUNNING'` while pending.
  final String status;

  /// The request URI with its query string stripped.
  final String uri;

  /// Formats a byte [size] as `MB` or `kB`, or `null` when unknown.
  static String? _getSize(int? size) => size == null
      ? null
      : (size > 1000000
            ? '${(size / 1000000).toStringAsFixed(2)} MB'
            : ('${(size / 1000).toStringAsFixed(2)} kB'));

  /// Strips the query string from [uri] so the request list shows only the
  /// path, which is what the user is usually interested in.
  static String _removeQuery(Uri uri) {
    final str = uri.toString();
    final index = str.indexOf('?');
    return index > 0 ? str.substring(0, index) : str;
  }
}
