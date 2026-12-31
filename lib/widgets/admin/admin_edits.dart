import 'package:flutter/material.dart';
import '../../services/ui/page_leave_warning_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';

/// One instance per mounted editor. A new load invalidates callbacks for the
/// previous selection, even if the user switches A → B → A.
class AdminEdits extends ChangeNotifier {
  AdminEdits(String source, {required this.message, required this.write})
    : _source = '$source.${_nextId++}';

  static int _nextId = 0;
  final String _source;
  final String message;
  final Future<String> Function() write;
  int _selection = 0;
  int _revision = 0;
  bool _disposed = false;
  bool _dirty = false;
  Future<bool>? _pending;

  bool get dirty => _dirty;
  bool get saving => _pending != null;
  bool current(int token) => !_disposed && token == _selection;

  int beginLoad() {
    _selection++;
    _pending = null;
    _setDirty(false);
    return _selection;
  }

  void changed() {
    _revision++;
    _setDirty(true);
  }

  void _setDirty(bool value) {
    _dirty = value;
    PageLeaveWarningService().setUnsaved(_source, value);
    notifyListeners();
  }

  Future<bool> save() {
    if (_disposed) return Future.value(false);
    if (!dirty) return Future.value(true);
    final running = _pending;
    if (running != null) return running;
    final selection = _selection;
    final revision = _revision;
    final task = Future.sync(write)
        .then(
          (success) {
            if (!current(selection) || revision != _revision) return false;
            _setDirty(false);
            ToastService.showSuccess(success);
            return true;
          },
          onError: (Object error) {
            if (current(selection)) ToastService.showError('Save failed');
            return false;
          },
        )
        .whenComplete(() {
          if (current(selection)) {
            _pending = null;
            notifyListeners();
          }
        });
    _pending = task;
    notifyListeners();
    return task;
  }

  Future<bool> confirm(BuildContext context, {String verb = 'leave'}) async {
    final selection = _selection;
    final ok = await AppDialog.confirmLeave(
      context: context,
      message: message,
      verb: verb,
      save: save,
    );
    return ok && context.mounted && current(selection);
  }

  @override
  void dispose() {
    _disposed = true;
    PageLeaveWarningService().clear(_source);
    super.dispose();
  }
}

class AdminEditGuard extends StatelessWidget {
  const AdminEditGuard({super.key, required this.edits, required this.child});
  final AdminEdits edits;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: edits,
    child: child,
    builder:
        (context, child) => PopScope(
          canPop: !edits.dirty,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final navigator = Navigator.of(context);
            if (await edits.confirm(context) && navigator.canPop()) {
              navigator.pop();
            }
          },
          child: child!,
        ),
  );
}

/// Uses the same saving and disabled states for quiet and prominent actions.
class AdminSaveAction extends StatelessWidget {
  const AdminSaveAction(
    this.edits, {
    super.key,
    this.enabled = true,
    this.variant = AppButtonVariant.primary,
  });
  final AdminEdits edits;
  final bool enabled;
  final AppButtonVariant variant;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: edits,
    builder:
        (_, _) =>
            !edits.dirty
                ? const SizedBox.shrink()
                : Padding(
                  padding: const EdgeInsets.only(right: AppDesign.spacingSm),
                  child: UnsavedIndicator(
                    child: AppButton(
                      label: 'Save',
                      variant: variant,
                      compact: true,
                      icon:
                          variant == AppButtonVariant.ghost
                              ? Icons.save_rounded
                              : Icons.check_rounded,
                      isLoading: edits.saving,
                      onTap: enabled ? edits.save : null,
                    ),
                  ),
                ),
  );
}

/// Shows the draft status without crowding a narrow app bar.
class UnsavedIndicator extends StatelessWidget {
  const UnsavedIndicator({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Unsaved changes',
    child: Badge(backgroundColor: AppDesign.warning(context), smallSize: 9, child: child),
  );
}
