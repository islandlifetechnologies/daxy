import 'dart:async';

import 'package:daxy_common/daxy_common.dart';
import 'package:intl/intl.dart';

class DaxyProxyEntryContainer {
  DaxyProxyEntryContainer({required this.request}) {
    _display = DaxyProxyEntryContainerDisplay(container: this);
  }

  final DaxyProxyEntry request;

  final _streamController = StreamController<void>.broadcast();

  late DaxyProxyEntryContainerDisplay _display;
  String? _interceptor;
  DaxyProxyEntry? _response;

  DaxyProxyEntryContainerDisplay get display => _display;

  Duration? get duration => _response == null
      ? null
      : Duration(
          milliseconds:
              _response!.timestamp.millisecondsSinceEpoch -
              request.timestamp.millisecondsSinceEpoch,
        );

  String get id => request.id;

  bool get intercepted => _interceptor != null;
  String? get interceptor => _interceptor;
  set interceptor(String? interceptor) {
    _interceptor = interceptor;
    notifyListeners();
  }

  String get method => request.method;

  String get plugin => request.plugin;

  DaxyProxyEntry? get response => _response;
  set response(DaxyProxyEntry? value) {
    _response = value;
    _display = DaxyProxyEntryContainerDisplay(container: this);
    notifyListeners();
  }

  String? get status => _response?.context['status']?.toString();

  Uri get uri => request.uri;

  void dispose() {
    _streamController.close();
  }

  void notifyListeners() => _streamController.add(null);

  Stream<void> toStream() => _streamController.stream;
}

class DaxyProxyEntryContainerDisplay {
  DaxyProxyEntryContainerDisplay({required DaxyProxyEntryContainer container})
    : duration = container.duration == null
          ? 'RUNNING'
          : '${container.duration!.inMilliseconds / 1000.0} s',
      method = container.method.toUpperCase(),
      start = _timeFormat.format(container.request.timestamp),
      status = container.status?.toUpperCase() ?? 'RUNNING',
      size = _getSize(container.response?.size('body')) ?? '...',
      uri = _removeQuery(container.uri);

  static final _timeFormat = DateFormat('HH:mm:ss');

  final String duration;
  final String method;
  final String size;
  final String start;
  final String status;
  final String uri;

  static String? _getSize(int? size) => size == null
      ? null
      : (size > 1000000
            ? '${(size / 1000000).toStringAsFixed(2)} MB'
            : ('${(size / 1000).toStringAsFixed(2)} kB'));

  static String _removeQuery(Uri uri) {
    final str = uri.toString();
    final index = str.indexOf('?');
    return index > 0 ? str.substring(0, index) : str;
  }
}
