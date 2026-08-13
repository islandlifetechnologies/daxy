// import 'dart:convert';

// import 'package:daxy_common/daxy_common.dart';
// import 'package:test/test.dart';

// void main() {
//   group('request', () {
//     test('uri only', () {
//       const p = 'http';
//       final interceptor = ProxyInterceptor(
//         conditions: [],
//         plugin: p,
//         responder: InterceptorResponder(
//           context: {
//             'body': json.encode({
//               'person': {'first': 'Jane', 'last': 'Smith'},
//             }),
//           },
//           respondTo: ProxyOnType.response,
//         ),
//         uri: 'http://example.com',
//         variables: {},
//       );

//       var (match, reason) = interceptor.matches(
//         DaxyProxyEntry(
//           context: {},
//           id: '1',
//           method: 'GET',
//           plugin: p,
//           timestamp: DateTime.now(),
//           uri: Uri.parse('http://example.com'),
//         ),
//       );

//       expect(match, true);
//       expect(reason, null);

//       (match, reason) = interceptor.matches(
//         DaxyProxyEntry(
//           context: {},
//           id: '1',
//           method: 'GET',
//           plugin: p,
//           timestamp: DateTime.now(),
//           uri: Uri.parse('http://example2.com'),
//         ),
//       );

//       expect(match, false);
//       expect(reason, 'URI does not match');
//     });
//   });
// }
