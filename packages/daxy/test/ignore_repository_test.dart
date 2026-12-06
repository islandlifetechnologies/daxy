import 'package:daxy/src/core/repository/container_repository.dart';
import 'package:daxy/src/core/repository/ignore_repository.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:flutter_test/flutter_test.dart';

DaxyProxyEntry _entry(String id, String uri) => DaxyProxyEntry(
  context: const {},
  id: id,
  method: 'GET',
  plugin: 'http',
  uri: Uri.parse(uri),
);

void main() {
  group('IgnoreRepository', () {
    test('matches exact URIs and regular expressions safely', () {
      final repo = IgnoreRepository();
      expect(repo.addPattern('https://example.com/a?x=1'), isTrue);
      expect(repo.addPattern('https://example.com/a?x=1'), isFalse);
      expect(repo.addPattern(r'.*\.png$'), isTrue);
      expect(repo.addPattern('[invalid-regex'), isTrue);

      expect(repo.matches('https://example.com/a?x=1'), isTrue);
      expect(repo.matches('https://cdn.example.com/logo.png'), isTrue);
      expect(repo.matches('https://example.com/api/users'), isFalse);
    });

    test('reload replaces, trims, and deduplicates patterns', () {
      final repo = IgnoreRepository();
      repo.reload(['  foo  ', '', 'bar', 'foo']);

      expect(repo.patterns, equals(['foo', 'bar']));
    });
  });

  group('ContainerRepository with IgnoreRepository', () {
    test('attachRequest skips ignored requests', () {
      final ignoreRepo = IgnoreRepository()..addPattern('https://ignored.test');
      final containerRepo = ContainerRepository(ignoreRepository: ignoreRepo);

      containerRepo.attachRequest(_entry('1', 'https://ignored.test/event'));
      containerRepo.attachRequest(_entry('2', 'https://kept.test/users'));

      expect(containerRepo.containers.map((c) => c.id), equals(['2']));
    });

    test('removeIgnored removes matching displayed requests', () {
      final ignoreRepo = IgnoreRepository();
      final containerRepo = ContainerRepository(ignoreRepository: ignoreRepo);

      containerRepo.attachRequest(_entry('1', 'https://a.test/analytics'));
      containerRepo.attachRequest(_entry('2', 'https://a.test/users'));
      containerRepo.attachRequest(_entry('3', 'https://b.test/analytics'));

      ignoreRepo.reload([r'.*/analytics$']);
      final removed = containerRepo.removeIgnored();

      expect(removed, equals(['1', '3']));
      expect(containerRepo.containers.map((c) => c.id), equals(['2']));
    });
  });
}
