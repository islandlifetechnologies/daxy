import 'package:collection/collection.dart';
import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy/src/core/repository/ignore_repository.dart';
import 'package:daxy_common/daxy_common.dart';

/// The GUI-side store of live proxied conversations.
///
/// The server pushes requests and responses to this repository (via the
/// [DaxyService] notification routing), and the request-list widget observes it
/// through [toStream].
class ContainerRepository({
  final IgnoreRepository? _ignoreRepository,
}) extends StreamNotifier<void> {
  final _containers = <DaxyProxyEntryContainer>[];

  /// An unmodifiable view of the current conversations, ordered as received.
  List<DaxyProxyEntryContainer> get containers =>
      List.unmodifiable(_containers);

  /// Records a newly received request, creating a container for it unless its
  /// URI matches an active ignore pattern.
  void attachRequest(DaxyProxyEntry request) {
    if (_ignoreRepository?.matches(request.uri.toString()) == true) {
      return;
    }

    _containers.add(DaxyProxyEntryContainer(request: request));
    notifyListeners(null);
  }

  /// Attaches a [response] to the container with the matching id.  The
  /// container's own `response` setter notifies its listeners, so this repository
  /// does not need to notify the list itself.
  void attachResponse(DaxyProxyEntry response) {
    final req = _containers.where((c) => c.id == response.id).firstOrNull;

    if (req != null) {
      req.response = response;
      // notifyListeners();
    }
  }

  /// Removes all containers, clearing the request list.
  void clear() {
    _containers.clear();
    notifyListeners(null);
  }

  /// Records that [requestId] was intercepted by [interceptorId], updating the
  /// matching container (which notifies its own listeners).
  void intercepted({
    required String interceptorId,
    required String requestId,
  }) => _containers.firstWhereOrNull((e) => e.id == requestId)?.interceptor =
      interceptorId;

  /// Removes the container with [id], only notifying listeners when something
  /// was actually removed.
  void remove(String id) {
    final count = _containers.length;
    _containers.removeWhere((c) => c.id == id);

    if (_containers.length != count) {
      notifyListeners(null);
    }
  }

  /// Removes every displayed container whose URI matches [_ignoreRepository],
  /// returning the removed container IDs.
  List<String> removeIgnored() {
    final ignoreRepo = _ignoreRepository;
    if (ignoreRepo == null) {
      return const [];
    }

    final removedIds = <String>[];
    _containers.removeWhere((c) {
      final matched = ignoreRepo.matches(c.uri.toString());
      if (matched) {
        removedIds.add(c.id);
      }
      return matched;
    });

    if (removedIds.isNotEmpty) {
      notifyListeners(null);
    }

    return removedIds;
  }
}
