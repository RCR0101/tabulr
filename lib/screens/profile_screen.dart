import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../models/user_profile.dart';
import '../services/data/profile_service.dart';
import '../services/data/student_batch.dart';
import '../services/ui/toast_service.dart';
import '../utils/branch_constants.dart' as branch_constants;
import '../utils/design_constants.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_dropdown.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ProfileService _service = ProfileService();
  final TextEditingController _idController = TextEditingController();

  static final List<String> _semesters = SemesterConstants.regular;

  final List<String> _branches =
      branch_constants.branchCodeToName.keys.toList()..sort();

  String? _primaryBranch;
  String? _secondaryBranch;
  String? _semester;
  int? _joinYear;
  bool _loading = true;
  bool _loadFailed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final UserProfile p;
    try {
      p = await _service.loadOrThrow();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _loadFailed = false;
      _idController.text = p.studentId;
      _primaryBranch = p.primaryBranch;
      _secondaryBranch = p.secondaryBranch;
      _semester = p.currentSemester;
      _joinYear = clampedStudentBatch();
      _loading = false;
    });
  }

  int? get _yearInId =>
      batchFromBitsId(_idController.text);

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await _service.save(
      UserProfile(
        studentId: _idController.text.trim(),
        primaryBranch: _primaryBranch,
        secondaryBranch: _secondaryBranch,
        currentSemester: _semester,
        // The ID already says it, and to the exact year.
        joinYear:
            _joinYear == _yearInId?.clamp(2024, 2026) ? null : _joinYear,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      ToastService.showSuccess('Profile saved');
    } else {
      ToastService.showError('Could not save. Are you signed in?');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.badge_outlined,
          title: 'Profile',
          subtitle: 'Set defaults used across Tabulr',
        ),
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.profile)],
        centerTitle: false,
      ),
      body:
          _loading
              ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: const GenericListSkeleton(count: 4),
                ),
              )
              : _loadFailed
              ? EmptyStateWidget(
                icon: Icons.cloud_off_outlined,
                title: "Couldn't load your profile",
                subtitle: 'Check your connection, then try again.',
                actionLabel: 'Try again',
                actionIcon: Icons.refresh_rounded,
                onAction: () {
                  setState(() => _loading = true);
                  _load();
                },
              )
              : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.all(AppDesign.spacingMd),
                    children: [
                      _infoBanner(context),
                      const SizedBox(height: AppDesign.spacingMd),
                      _card(context),
                      const SizedBox(height: AppDesign.spacingXl),
                    ],
                  ),
                ),
              ),
    );
  }

  Widget _infoBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      child: Row(
        children: [
          Icon(Icons.badge_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: AppDesign.spacingSm),
          Expanded(
            child: Text(
              'Set these once. Your curriculum, electives, degree audit, compulsory courses and exam rooms all use them.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context) {
    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _idController,
            textCapitalization: TextCapitalization.characters,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Student ID',
              hint: 'e.g. 2023XXPSYYYYH',
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          AppDropdown<String>(
            value: _primaryBranch,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Primary branch',
            ),
            items: _branchItems(),
            onChanged: (v) => setState(() => _primaryBranch = v),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          AppDropdown<String?>(
            value: _secondaryBranch,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Secondary branch (dual degree)',
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('None')),
              ..._branchItems(),
            ],
            onChanged: (v) => setState(() => _secondaryBranch = v),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          AppDropdown<String>(
            value: _semester,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Current semester',
            ),
            items:
                _semesters
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text('Semester $s'),
                      ),
                    )
                    .toList(),
            onChanged: (v) => setState(() => _semester = v),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          AppDropdown<int>(
            value: _joinYear,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Year you joined',
            ),
            items: [
              for (final e in curriculumBatchLabels.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _joinYear = v),
          ),
          const SizedBox(height: AppDesign.spacingLg),
          Align(
            alignment: Alignment.centerRight,
            child: AppButton(
              label: 'Save profile',
              icon: Icons.save_outlined,
              isLoading: _saving,
              onTap: _saving ? null : _save,
            ),
          ),
        ],
      ),
    );
  }

  List<DropdownMenuItem<String>> _branchItems() {
    return _branches.map((code) {
      final name = branch_constants.branchCodeToName[code] ?? code;
      return DropdownMenuItem<String>(
        value: code,
        child: Text('$code · $name', overflow: TextOverflow.ellipsis),
      );
    }).toList();
  }
}
