// Placeholder tests for [InterceptorCondition].  The bodies below are currently
// commented out because they reference an older condition API (a `matches`
// method plus `contextMetadata`/`ContextMetadata` on [DaxyProxyEntry]) that no
// longer exists; the suite is retained as a reference for the intended coverage
// (matching on uri, method, body value, and transient vars) and is re-enabled
// once conditions are evaluated through the interceptor context instead.
// import 'dart:convert';

// import 'package:daxy_common/daxy_common.dart';
// import 'package:test/test.dart';
// import 'package:uuid/uuid.dart';

// void main() {
//   group('common', () {
//     test('uri', () {
//       final condition = InterceptorCondition(
//         contextPath: 'uri',
//         criteria: r'${value.toUpperCase() == "HTTP://EXAMPLE.COM"}',
//       );

//       expect(
//         condition.matches(
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {},
//               contextMetadata: ContextMetadata(data: {}),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );
//     });

//     test('method', () {
//       final condition = InterceptorCondition(
//         criteria: r'${method.toUpperCase() == "GET"}',
//       );

//       expect(
//         condition.matches(
//           r"${request['uri']}",
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {},
//               contextMetadata: ContextMetadata(data: {}),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );
//     });
//   });

//   group('value', () {
//     test('body value', () {
//       final condition = InterceptorCondition(criteria: r'John');

//       expect(
//         condition.matches(
//           r"${json_path(requestBody, '$.person.firstName')}",
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {
//                 'body': json.encode({
//                   'person': {'firstName': 'John', 'lastName': 'Smith'},
//                 }),
//               },
//               contextMetadata: ContextMetadata(
//                 data: {
//                   'body': ContextMetadataData(
//                     contentType: 'application/json',
//                     expression: 'requestBody',
//                     title: 'Body',
//                   ),
//                 },
//               ),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );
//     });

//     test('uri', () {
//       final condition = InterceptorCondition(
//         criteria: r'${value.toUpperCase() == "HTTP://EXAMPLE.COM"}',
//       );

//       expect(
//         condition.matches(
//           r"${request['uri']}",
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {},
//               contextMetadata: ContextMetadata(
//                 data: {
//                   'body': ContextMetadataData(
//                     contentType: 'application/json',
//                     expression: 'requestBody',
//                     title: 'Body',
//                   ),
//                 },
//               ),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );

//       expect(
//         condition.matches(
//           r'${uri}',
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {},
//               contextMetadata: ContextMetadata(
//                 data: {
//                   'body': ContextMetadataData(
//                     contentType: 'application/json',
//                     expression: 'requestBody',
//                     title: 'Body',
//                   ),
//                 },
//               ),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );
//     });

//     test('method', () {
//       final condition = InterceptorCondition(
//         criteria: r'${value.toUpperCase() == "GET"}',
//       );

//       expect(
//         condition.matches(
//           r"${request['method']}",
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {},
//               contextMetadata: ContextMetadata(
//                 data: {
//                   'body': ContextMetadataData(
//                     contentType: 'application/json',
//                     expression: 'requestBody',
//                     title: 'Body',
//                   ),
//                 },
//               ),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );
//       expect(
//         condition.matches(
//           r'${method}',
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               context: {},
//               contextMetadata: ContextMetadata(
//                 data: {
//                   'body': ContextMetadataData(
//                     contentType: 'application/json',
//                     expression: 'requestBody',
//                     title: 'Body',
//                   ),
//                 },
//               ),
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {},
//           ),
//         ),
//         true,
//       );
//     });
//   });

//   group('vars', () {
//     test('vars', () {
//       final condition = InterceptorCondition(
//         criteria:
//             r'${json_path(value, "$.foobar") == (vars["foo"] + vars["bar"])}',
//       );

//       expect(
//         condition.matches(
//           r'${requestBody}',
//           InterceptorContext(
//             response: null,
//             request: DaxyProxyEntry(
//               contextMetadata: ContextMetadata(
//                 data: {
//                   'body': ContextMetadataData(
//                     contentType: 'application/json',
//                     expression: 'requestBody',
//                     title: 'Body',
//                   ),
//                 },
//               ),
//               context: {
//                 'body': {'foobar': 'FOOBAR'},
//               },
//               id: Uuid().v4(),
//               method: 'GET',
//               plugin: 'http',
//               timestamp: DateTime.now(),
//               uri: Uri.parse('http://example.com'),
//             ),
//             vars: {'foo': 'FOO', 'bar': 'BAR'},
//           ),
//         ),
//         true,
//       );
//     });
//   });
// }
