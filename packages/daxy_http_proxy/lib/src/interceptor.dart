import 'dart:io';

/// Represents a single HTTP request that has been intercepted by the proxy.
class const ProxyRequest({
  /// The raw body bytes, or `null` for requests without a body.
  final List<int>? body,

  /// The HTTP headers, available as the native [HttpHeaders] type.
  required final HttpHeaders headers,

  /// The HTTP method (e.g. `GET`, `POST`).
  required final String method,

  /// An optional short-circuit response. When non-null after
  /// [ProxyInterceptor.onRequest], the proxy skips the upstream call and
  /// returns this response directly to the client.
  final ProxyResponse? response,

  /// When `true`, suppresses proxy logging for this request and its response.
  final bool silent = false,

  /// The full URL of the request.
  required final Uri url,
});

/// Represents a single HTTP response that has been intercepted by the proxy.
class const ProxyResponse({
  /// The raw body bytes.
  required final List<int> body,

  /// The HTTP headers.
  required final HttpHeaders headers,

  /// The HTTP status code (e.g. `200`, `404`).
  required final int statusCode,
});

/// Interface for intercepting and optionally modifying HTTP traffic that
/// passes through the proxy.
///
/// Implement this class and pass it to [ProxyServer] to inspect or mutate
/// requests and responses.
///
/// Example — log every request URL:
/// ```dart
/// class LoggingInterceptor extends ProxyInterceptor {
///   @override
///   Future<ProxyRequest> onRequest(ProxyRequest request) async {
///     print('→ ${request.method} ${request.url}');
///     return request;
///   }
/// }
/// ```
abstract class const ProxyInterceptor() {
  /// Called just before the request is forwarded upstream.
  ///
  /// Return the (possibly modified) [request] to continue.
  Future<ProxyRequest> onRequest(ProxyRequest request) async => request;

  /// Called after the upstream response is received, before it is forwarded
  /// to the client.
  ///
  /// Return the (possibly modified) [response] to continue.
  Future<ProxyResponse> onResponse(
    ProxyRequest request,
    ProxyResponse response,
  ) async => response;
}
