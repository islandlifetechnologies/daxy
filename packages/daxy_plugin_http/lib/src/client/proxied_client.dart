import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

class ProxiedClient implements http.Client {
  ProxiedClient({
    http.Client? baseClient,
    required this._client,
    this._plugin = 'http',
  }) : _baseClient = baseClient ?? http.Client();

  static final _logger = Logger('ProxiedClient');

  final http.Client _baseClient;
  final DaxyClient _client;
  final String _plugin;

  @override
  void close() {}

  @override
  Future<http.Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _withProxy('DELETE', url, headers: headers, body: body);

  @override
  Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _withProxy('GET', url, headers: headers);

  @override
  Future<http.Response> head(Uri url, {Map<String, String>? headers}) =>
      _withProxy('HEAD', url, headers: headers);

  @override
  Future<http.Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _withProxy('PATCH', url, headers: headers, body: body);

  @override
  Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _withProxy('POST', url, headers: headers, body: body);

  @override
  Future<http.Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) => _withProxy('PUT', url, headers: headers, body: body);

  @override
  Future<String> read(Uri url, {Map<String, String>? headers}) {
    throw UnsupportedError('[HttpHandler]: read() is not supported.');
  }

  @override
  Future<Uint8List> readBytes(Uri url, {Map<String, String>? headers}) {
    throw UnsupportedError('[HttpHandler]: readBytes() is not supported.');
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    dynamic body;
    final list = await request.finalize().toList();
    final bytes = <int>[];
    for (final l in list) {
      bytes.addAll(l);
    }
    body = bytes;
    try {
      if (request.headers['content-type']?.contains('application/json') ==
          true) {
        body = utf8.decode(bytes);
      }
    } catch (e, stack) {
      _logger.severe('Unable to decode body', e, stack);
    }
    final response = await _withProxy(
      request.method,
      request.url,
      body: body,
      headers: request.headers,
    );

    return http.StreamedResponse(
      Stream.fromIterable([response.bodyBytes.toList()]),
      contentLength: response.contentLength,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      request: request,
      reasonPhrase: response.reasonPhrase,
      response.statusCode,
    );
  }

  Future<http.Response> _withProxy(
    String method,
    Uri url, {
    Object? body,
    Map<String, String>? headers,
  }) async {
    final encoded = body is String
        ? body
        : (body is Map || body is List
              ? json.encode(body)
              : body is List<int>
              ? base64.encode(body)
              : body is Uint8List
              ? base64.encode(body)
              : body?.toString());

    final req = DaxyProxyEntry(
      context: {'headers': headers, 'body': encoded},

      id: const Uuid().v4(),
      method: method,
      plugin: _plugin,
      timestamp: DateTime.now(),
      uri: url,
    );

    final response = await _client.proxy(
      onExecute: () async {
        http.Response res;

        switch (method.toUpperCase()) {
          case 'DELETE':
            res = await _baseClient.delete(url, headers: headers);
            break;
          case 'GET':
            res = await _baseClient.get(url, headers: headers);
            break;
          case 'HEAD':
            res = await _baseClient.head(url, headers: headers);
            break;
          case 'PATCH':
            res = await _baseClient.patch(url, body: body, headers: headers);
            break;
          case 'POST':
            res = await _baseClient.post(url, body: body, headers: headers);
            break;
          case 'PUT':
            res = await _baseClient.put(url, body: body, headers: headers);
            break;
          default:
            throw Exception('Unsupported method: $method');
        }

        final contentType = res.headers['content/type'] ?? 'application/json';
        var resBody = '';

        if (contentType.startsWith('application/json')) {
          try {
            resBody = JsonEncoder.withIndent(
              '  ',
            ).convert(json.decode(res.body));
          } catch (_) {
            resBody = res.body;
          }
        } else if (contentType.startsWith('text/')) {
          resBody = res.body;
        } else {
          resBody = base64Encode(res.bodyBytes);
        }

        return DaxyProxyEntry(
          context: {
            'status': res.statusCode,
            'headers': res.headers,
            'body': resBody,
          },
          method: method,
          plugin: _plugin,
          uri: url,
        );
      },
      request: req,
    );

    return http.Response(
      response.context['body'],
      response.context['status'],
      headers: SplayTreeMap<String, String>.from(
        response.context['headers'] ?? const {},
      ),
    );
  }
}
