import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:test/test.dart';

void main() {
  group('DaxyProxyEntry', () {
    test('generates id and uses clock.now() when omitted', () {
      final fixedTime = DateTime.utc(2026, 6, 1, 12, 30);
      final entry = withClock(Clock.fixed(fixedTime), () {
        return DaxyProxyEntry(
          context: {'status': 200},
          method: 'GET',
          plugin: 'http',
          uri: Uri.parse('https://example.com/items'),
        );
      });

      expect(entry.id, isNotEmpty);
      expect(entry.timestamp, fixedTime);
    });

    test('fromRequest copies method, plugin, uri with empty context', () {
      final request = DaxyProxyEntry(
        context: {'body': 'hello', 'status': 200},
        id: 'req-1',
        method: 'POST',
        plugin: 'http',
        uri: Uri.parse('https://example.com/submit'),
      );

      final derived = DaxyProxyEntry.fromRequest(request);

      expect(derived.id, isNot(request.id));
      expect(derived.context, isEmpty);
      expect(derived.method, 'POST');
      expect(derived.plugin, 'http');
      expect(derived.uri, request.uri);
    });

    test('fullContext merges context over uri and method', () {
      final entry = DaxyProxyEntry(
        context: {'body': 'abc', 'method': 'OVERRIDE'},
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com/test'),
      );

      expect(entry.fullContext, {
        'body': 'abc',
        'method': 'OVERRIDE',
        'uri': 'https://example.com/test',
      });
    });

    test('asBytes decodes base64 and falls back to utf8', () {
      final base64Value = base64.encode(utf8.encode('binary-data'));
      final entry = DaxyProxyEntry(
        context: {'b64': base64Value, 'plain': 'hello!'},
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com'),
      );

      expect(
        entry.asBytes('b64'),
        Uint8List.fromList(utf8.encode('binary-data')),
      );
      expect(entry.asBytes('plain'), Uint8List.fromList(utf8.encode('hello!')));
      expect(entry.asBytes('missing'), isNull);
    });

    test('size returns decoded byte length or 0 when absent', () {
      final entry = DaxyProxyEntry(
        context: {
          'body': base64.encode([1, 2, 3, 4, 5]),
        },
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com'),
      );

      expect(entry.size('body'), 5);
      expect(entry.size('missing'), 0);
    });

    test('asJson handles decoded objects, JSON strings, and invalid JSON', () {
      final entry = DaxyProxyEntry(
        context: {
          'invalid': '{not-json',
          'list': [1, 2],
          'map': {'a': 1},
          'str': '{"ok":true}',
        },
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com'),
      );

      expect(entry.asJson('map'), {'a': 1});
      expect(entry.asJson('list'), [1, 2]);
      expect(entry.asJson('str'), {'ok': true});
      expect(entry.asJson('invalid'), isNull);
      expect(entry.asJson('missing'), isNull);
    });

    test('copyWith updates only supplied fields', () {
      final original = DaxyProxyEntry(
        context: {'a': 1},
        id: 'orig-id',
        method: 'PUT',
        plugin: 'http',
        uri: Uri.parse('https://example.com/1'),
      );

      final updated = original.copyWith(context: {'b': 2}, id: 'new-id');

      expect(updated.id, 'new-id');
      expect(updated.context, {'b': 2});
      expect(updated.method, 'PUT');
      expect(updated.plugin, 'http');
      expect(updated.uri, original.uri);
    });

    test('toJson and fromJson round-trip', () {
      final original = DaxyProxyEntry(
        context: {'status': 200},
        id: 'entry-1',
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com/items?q=1'),
      );

      final roundTripped = DaxyProxyEntry.fromJson(original.toJson());

      expect(roundTripped.id, original.id);
      expect(roundTripped.context, original.context);
      expect(roundTripped.method, original.method);
      expect(roundTripped.plugin, original.plugin);
      expect(roundTripped.uri, original.uri);
    });
  });
}
