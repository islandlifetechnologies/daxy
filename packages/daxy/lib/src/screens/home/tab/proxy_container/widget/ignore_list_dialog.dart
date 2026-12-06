import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy/src/core/service/daxy_service.dart';
import 'package:daxy/src/core/theme/daxy_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Dialog for viewing, editing, and applying URI ignore patterns.
///
/// Saving updates [IgnoreRepository], persists the list to the server, and
/// removes any currently displayed requests that match the updated patterns.
class const IgnoreListDialog({super.key}) extends StatefulWidget {
  @override
  State createState() => _IgnoreListDialogState();
}

class _IgnoreListDialogState() extends State<IgnoreListDialog> {
  final _addController = TextEditingController();
  final _controllers = <TextEditingController>[];

  @override
  void initState() {
    super.initState();

    final ignoreRepo = context.read<RepositoryLocator>().ignoreRepository;
    for (final pattern in ignoreRepo.patterns) {
      _controllers.add(TextEditingController(text: pattern));
    }
  }

  @override
  void dispose() {
    _addController.dispose();
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _addPattern() {
    final text = _addController.text.trim();
    if (text.isEmpty) {
      return;
    }

    setState(() {
      _controllers.add(TextEditingController(text: text));
      _addController.clear();
    });
  }

  void _saveAndApply() {
    final pending = _addController.text.trim();
    final patterns = <String>[
      for (final controller in _controllers)
        if (controller.text.trim().isNotEmpty) controller.text.trim(),
      if (pending.isNotEmpty) pending,
    ];

    final locator = context.read<RepositoryLocator>();
    final service = context.read<DaxyService>();

    locator.ignoreRepository.reload(patterns);
    service.updateIgnores(locator.ignoreRepository.patterns);

    final removedIds = locator.containerRepository.removeIgnored();
    if (removedIds.contains(locator.sessionRepository.selectedRequestId)) {
      locator.sessionRepository.selectedRequestId = null;
    }

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saveAndApply,
          child: const Text('Save & Apply'),
        ),
      ],
      content: SizedBox(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Requests matching any URI or RegExp below are hidden from the Proxy tab (the server still processes them normally).',
              style: TextStyle(color: DaxyTheme.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: DaxyPadding.lg),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _addController,
                    decoration: const InputDecoration(
                      hintText: 'Add URI or RegExp pattern',
                      labelText: 'New Ignore Pattern',
                    ),
                    onSubmitted: (_) => _addPattern(),
                    style: DaxyTheme.monospace.copyWith(fontSize: 13),
                  ),
                ),
                const SizedBox(width: DaxyPadding.md),
                IconButton(
                  icon: const Icon(Icons.add_circle, color: DaxyTheme.primary),
                  onPressed: _addPattern,
                  tooltip: 'Add Pattern',
                ),
              ],
            ),
            const SizedBox(height: DaxyPadding.lg),
            if (_controllers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: DaxyPadding.lg),
                child: Center(
                  child: Text(
                    'No ignore patterns configured.',
                    style: TextStyle(color: DaxyTheme.textSecondary),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.separated(
                  itemCount: _controllers.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: DaxyPadding.md),
                  shrinkWrap: true,
                  itemBuilder: (context, index) => Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controllers[index],
                          decoration: const InputDecoration(isDense: true),
                          style: DaxyTheme.monospace.copyWith(fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: DaxyPadding.sm),
                      IconButton(
                        icon: const Icon(
                          Icons.delete,
                          color: DaxyTheme.dangerLight,
                        ),
                        onPressed: () {
                          setState(() {
                            _controllers.removeAt(index).dispose();
                          });
                        },
                        tooltip: 'Remove Pattern',
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      title: const Text('Ignore List'),
    );
  }
}
