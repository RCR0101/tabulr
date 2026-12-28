import 'common/app_notice_bar.dart';
import 'package:flutter/material.dart';
import '../services/data/user_settings_service.dart';
import '../services/data/app_announcement_service.dart';

class TopAnnouncementWidget extends StatefulWidget {
  const TopAnnouncementWidget({super.key});

  @override
  State<TopAnnouncementWidget> createState() => _TopAnnouncementWidgetState();
}

class _TopAnnouncementWidgetState extends State<TopAnnouncementWidget> {
  bool _isTemporarilyHidden = false;
  final UserSettingsService _userSettingsService = UserSettingsService();
  final AppAnnouncementService _announcementService = AppAnnouncementService();

  @override
  void initState() {
    super.initState();
    _announcementService.fetchAnnouncement();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_userSettingsService, _announcementService]),
      builder: (context, child) {
        // Don't show if temporarily hidden this session
        if (_isTemporarilyHidden) {
          return const SizedBox.shrink();
        }

        // Don't show until user settings have loaded
        if (_userSettingsService.userSettings == null) {
          return const SizedBox.shrink();
        }

        final announcementText = _announcementService.getAnnouncementText(
          _userSettingsService.dontShowTopUpdated,
        );

        if (announcementText == null || announcementText.trim().isEmpty) {
          return const SizedBox.shrink();
        }

        return AppNoticeBar(
          icon: Icons.campaign_outlined,
          message: announcementText,
          onDismiss: () => setState(() => _isTemporarilyHidden = true),
          onDisable: () async {
            setState(() => _isTemporarilyHidden = true);
            await _userSettingsService.updateDontShowTopUpdated();
          },
        );
      },
    );
  }
}
