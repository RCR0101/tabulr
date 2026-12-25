import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';
import '../../widgets/admin/admin_workspace.dart';

/// What the dashboard's upload and settings sections share: the frame, file
/// boxes, progress and results.
mixin AdminForm<T extends StatefulWidget> on State<T> {
  List<String> getHeaders(List<TextEditingController> controllers) {
    return controllers
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Future<void> pickFile({
    required List<String> extensions,
    required ValueChanged<PlatformFile> onPicked,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      withData: true,
    );
    if (result != null && result.files.isNotEmpty) {
      onPicked(result.files.first);
    }
  }

  // Uploads are foreground actions, but the finally-blocks below still fire if
  // the admin leaves mid-op — guard every rebuild against a disposed state.
  void setStateIfMounted(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Widget buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
    String? subtitle,
    Key? key,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return AdminSection(
      key: key,
      title: title,
      subtitle: subtitle,
      trailing: Icon(icon, size: 19, color: scheme.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget buildFilePicker({
    required String label,
    required PlatformFile? file,
    required List<String> extensions,
    required ValueChanged<PlatformFile?> onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.spacingSm + 4,
        vertical: AppDesign.spacingSm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(
          color:
              file != null
                  ? scheme.primary.withValues(alpha: 0.3)
                  : scheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityHigh,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            Expanded(
              child: InkWell(
                onTap:
                    () => pickFile(
                      extensions: extensions,
                      onPicked: (f) => onChanged(f),
                    ),
                borderRadius: AppDesign.buttonBorderRadius(context),
                child: Row(
                  children: [
                    Icon(
                      file != null
                          ? Icons.check_circle_rounded
                          : Icons.upload_file_rounded,
                      size: 18,
                      color:
                          file != null
                              ? scheme.primary
                              : scheme.onSurface.withValues(
                                alpha: AppDesign.opacityMedium,
                              ),
                    ),
                    const SizedBox(width: AppDesign.spacingSm),
                    Expanded(
                      child: Text(
                        file?.name ?? 'No file selected',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color:
                              file != null
                                  ? scheme.onSurface
                                  : scheme.onSurface.withValues(
                                    alpha: AppDesign.opacityLow,
                                  ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (file != null)
              IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityMedium,
                  ),
                ),
                onPressed: () => onChanged(null),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                splashRadius: 14,
              ),
          ],
        ),
      ),
    );
  }

  Widget buildHeaderExclusions(List<TextEditingController> controllers) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wrap (not Row) so the hint drops to the next line on narrow phones
        // instead of overflowing off the right edge.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppDesign.spacingXs,
          runSpacing: 2,
          children: [
            Text(
              'Additional headers to exclude',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface.withValues(
                  alpha: AppDesign.opacityHigh,
                ),
              ),
            ),
            Text(
              '(defaults are built-in, add semester-specific ones here)',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDesign.spacingSm),
        for (var i = 0; i < controllers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDesign.spacingXs + 2),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controllers[i],
                    style: AppDesign.fieldText(context, size: 13),
                    decoration: AppDesign.inputDecoration(
                      context,
                      hint: 'e.g. COMP CODE, SEATING ARRANGEMENT...',
                      dense: true,
                    ),
                  ),
                ),
                if (controllers.length > 1)
                  IconButton(
                    icon: Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 18,
                      color: scheme.error.withValues(alpha: 0.7),
                    ),
                    onPressed: () {
                      setStateIfMounted(() {
                        controllers[i].dispose();
                        controllers.removeAt(i);
                      });
                    },
                    padding: const EdgeInsets.only(left: AppDesign.spacingXs),
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                  ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () {
              setStateIfMounted(
                () => controllers.add(TextEditingController()),
              );
            },
            borderRadius: AppDesign.buttonBorderRadius(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDesign.spacingXs,
                horizontal: AppDesign.spacingSm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: AppDesign.spacingXs),
                  Text(
                    'Add header',
                    style: TextStyle(fontSize: 13, color: scheme.primary),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
      ],
    );
  }

  Widget buildProgressIndicator(String message) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingSm),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: AppDesign.spacingSm + 2),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 13, color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildResultBadge(String result) {
    final isError = result.startsWith('Error');
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingSm),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: 16,
            color: isError ? scheme.error : scheme.primary,
          ),
          const SizedBox(width: AppDesign.spacingSm),
          Expanded(
            child: Text(
              result,
              style: TextStyle(
                fontSize: 13,
                color: isError ? scheme.error : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
