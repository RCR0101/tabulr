import 'package:flutter/material.dart';
import '../models/export_options.dart';
import '../utils/design_constants.dart';
import '../services/ui/responsive_service.dart';
import 'common/app_button.dart';

class ExportOptionsDialog extends StatefulWidget {
  final ExportOptions initialOptions;

  /// The background choice only means something for the PNG capture; the ICS
  /// export shares this dialog and hides it.
  final bool showBackgroundOption;

  /// Names the export format in the title/button (e.g. 'PNG', 'ICS') so the
  /// shared dialog reads correctly for whichever caller opened it.
  final String formatLabel;

  const ExportOptionsDialog({
    super.key,
    this.initialOptions = const ExportOptions(),
    this.showBackgroundOption = true,
    this.formatLabel = 'PNG',
  });

  @override
  State<ExportOptionsDialog> createState() => _ExportOptionsDialogState();
}

class _ExportOptionsDialogState extends State<ExportOptionsDialog> {
  late ExportOptions _options;

  @override
  void initState() {
    super.initState();
    _options = widget.initialOptions;
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context);
    final dialogWidth = ResponsiveService.getValue(context, 
      mobile: MediaQuery.sizeOf(context).width - 32,
      tablet: 500.0, 
      desktop: 400.0
    );
    
    return AlertDialog(
      shape: AppDesign.dialogShape(context),
      insetPadding: isMobile 
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
        : null,
      title: Row(
        children: [
          Icon(
            Icons.image, 
            size: ResponsiveService.getAdaptiveIconSize(context, 24),
          ),
          SizedBox(width: ResponsiveService.getAdaptiveSpacing(context, 8)),
          Text('${widget.formatLabel} Export Options'),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Customize what information appears in each timetable cell:',
              style: TextStyle(
                fontSize: ResponsiveService.getAdaptiveFontSize(context, 14), 
                fontWeight: FontWeight.w500
              ),
            ),
            SizedBox(height: ResponsiveService.getAdaptiveSpacing(context, 16)),
            _buildOptionTile(
              title: 'Course Code',
              subtitle: 'e.g., MATH101, CS450',
              value: _options.showCourseCode,
              onChanged: (value) => setState(() {
                _options = _options.copyWith(showCourseCode: value);
              }),
              icon: Icons.code,
            ),
            _buildOptionTile(
              title: 'Course Title',
              subtitle: 'Full course name',
              value: _options.showCourseTitle,
              onChanged: (value) => setState(() {
                _options = _options.copyWith(showCourseTitle: value);
              }),
              icon: Icons.title,
            ),
            _buildOptionTile(
              title: 'Section ID',
              subtitle: 'Section number/identifier',
              value: _options.showSectionId,
              onChanged: (value) => setState(() {
                _options = _options.copyWith(showSectionId: value);
              }),
              icon: Icons.category,
            ),
            _buildOptionTile(
              title: 'Instructor Name',
              subtitle: 'Professor/teacher name',
              value: _options.showInstructor,
              onChanged: (value) => setState(() {
                _options = _options.copyWith(showInstructor: value);
              }),
              icon: Icons.person,
            ),
            _buildOptionTile(
              title: 'Room/Location',
              subtitle: 'Classroom or venue',
              value: _options.showRoom,
              onChanged: (value) => setState(() {
                _options = _options.copyWith(showRoom: value);
              }),
              icon: Icons.location_on,
            ),
            _buildOptionTile(
              title: 'Exam Dates',
              subtitle: 'MidSem & Compre dates below grid',
              value: _options.showExamDates,
              onChanged: (value) => setState(() {
                _options = _options.copyWith(showExamDates: value);
              }),
              icon: Icons.event,
            ),
            if (widget.showBackgroundOption) ...[
            SizedBox(height: ResponsiveService.getAdaptiveSpacing(context, 8)),
            Row(
              children: [
                Icon(
                  Icons.contrast,
                  size: ResponsiveService.getAdaptiveIconSize(context, 18.0),
                  color: Theme.of(context).colorScheme.primary,
                ),
                SizedBox(width: ResponsiveService.getAdaptiveSpacing(context, 8)),
                Expanded(
                  child: Text(
                    'Background',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize:
                          ResponsiveService.getAdaptiveFontSize(context, 16),
                    ),
                  ),
                ),
                SegmentedButton<bool>(
                  // No segment icons: the dialog is only ~290 px wide on a
                  // phone, and icon + label overflows the row there.
                  segments: const [
                    ButtonSegment(value: true, label: Text('Dark')),
                    ButtonSegment(value: false, label: Text('Light')),
                  ],
                  selected: {_options.darkBackground},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) {
                    ResponsiveService.triggerSelectionFeedback(context);
                    setState(() {
                      _options =
                          _options.copyWith(darkBackground: selection.first);
                    });
                  },
                ),
              ],
            ),
            SizedBox(height: ResponsiveService.getAdaptiveSpacing(context, 12)),
            ],
            Container(
              padding: ResponsiveService.getAdaptivePadding(context, const EdgeInsets.all(12)),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: AppDesign.cardBorderRadius(context),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline, 
                    size: ResponsiveService.getAdaptiveIconSize(context, 16),
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  SizedBox(width: ResponsiveService.getAdaptiveSpacing(context, 8)),
                  Expanded(
                    child: Text(
                      'Course code is recommended to keep enabled for clarity',
                      style: TextStyle(
                        fontSize: ResponsiveService.getAdaptiveFontSize(context, 12),
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Mobile-specific action buttons
            if (isMobile) ...[
              SizedBox(height: ResponsiveService.getAdaptiveSpacing(context, 20)),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.secondary,
                      compact: true,
                      expand: true,
                      onTap: () {
                        ResponsiveService.triggerSelectionFeedback(context);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  SizedBox(width: ResponsiveService.getAdaptiveSpacing(context, 12)),
                  Expanded(
                    child: AppButton(
                      label: 'Reset',
                      variant: AppButtonVariant.secondary,
                      compact: true,
                      expand: true,
                      onTap: () {
                        ResponsiveService.triggerMediumFeedback(context);
                        setState(() {
                          _options = const ExportOptions();
                        });
                      },
                    ),
                  ),
                ],
              ),
              SizedBox(height: ResponsiveService.getAdaptiveSpacing(context, 12)),
              AppButton(
                label: 'Export ${widget.formatLabel}',
                icon: Icons.download,
                expand: true,
                onTap: () {
                  ResponsiveService.triggerMediumFeedback(context);
                  Navigator.of(context).pop(_options);
                },
              ),
            ],
          ],
        ),
      ),
      actions: isMobile ? null : [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          compact: true,
          onTap: () {
            ResponsiveService.triggerSelectionFeedback(context);
            Navigator.of(context).pop();
          },
        ),
        AppButton(
          label: 'Reset',
          variant: AppButtonVariant.secondary,
          compact: true,
          onTap: () {
            ResponsiveService.triggerMediumFeedback(context);
            setState(() {
              _options = const ExportOptions();
            });
          },
        ),
        AppButton(
          label: 'Export ${widget.formatLabel}',
          icon: Icons.download,
          compact: true,
          onTap: () {
            ResponsiveService.triggerMediumFeedback(context);
            Navigator.of(context).pop(_options);
          },
        ),
      ],
      actionsPadding: isMobile 
        ? EdgeInsets.zero 
        : ResponsiveService.getAdaptivePadding(
            context, 
            const EdgeInsets.fromLTRB(24, 0, 24, 24),
          ),
    );
  }

  Widget _buildOptionTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required IconData icon,
  }) {
    return CheckboxListTile(
      contentPadding: ResponsiveService.getAdaptivePadding(
        context, 
        EdgeInsets.zero,
      ),
      value: value,
      onChanged: (bool? newValue) {
        ResponsiveService.triggerSelectionFeedback(context);
        onChanged(newValue ?? false);
      },
      title: Row(
        children: [
          Icon(
            icon, 
            size: ResponsiveService.getAdaptiveIconSize(context, 18.0), 
            color: Theme.of(context).colorScheme.primary,
          ),
          SizedBox(width: ResponsiveService.getAdaptiveSpacing(context, 8)),
          Expanded(
            child: Text(
              title, 
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: ResponsiveService.getAdaptiveFontSize(context, 16),
              ),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: EdgeInsets.only(
          left: ResponsiveService.getValue(context, mobile: 30, tablet: 28, desktop: 26),
        ),
        child: Text(
          subtitle,
          style: TextStyle(
            fontSize: ResponsiveService.getAdaptiveFontSize(context, 12.0),
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      controlAffinity: ListTileControlAffinity.trailing,
    );
  }
}