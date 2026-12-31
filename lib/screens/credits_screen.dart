import '../widgets/common/hover_nudge.dart';
import '../utils/page_info_helper.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_constants.dart';
import '../services/data/admin_service.dart';
import '../services/data/config_service.dart';
import '../services/data/local_cache_service.dart';
import '../utils/design_constants.dart';
import '../utils/name_utils.dart';
import '../widgets/app_tools.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/tabulr_mark.dart';

/// A person shown in the credits (creator, contributor, or admin).
class _Person {
  final String name;
  final String? subtitle;
  final String? avatarUrl;
  final String? url;

  const _Person({required this.name, this.subtitle, this.avatarUrl, this.url});

  Map<String, dynamic> toMap() => {
    'name': name,
    'subtitle': subtitle,
    'avatarUrl': avatarUrl,
    'url': url,
  };

  factory _Person.fromMap(Map<String, dynamic> m) => _Person(
    name: m['name'] as String? ?? '',
    subtitle: m['subtitle'] as String?,
    avatarUrl: m['avatarUrl'] as String?,
    url: m['url'] as String?,
  );
}

class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  // ── Configure these ───────────────────────────────────────────────────────

  /// "owner/repo", read off the one place the repo is named.
  static final String _githubRepoSlug = Uri.parse(
    AppUrls.githubRepo,
  ).path.substring(1);

  static const _creator = _Person(
    name: 'Aryan Dalmia',
    subtitle: 'Creator & Maintainer',
  );

  // -- Caching -- In memory for the session, then [LocalCacheService]. Either
  // saves the GitHub call and the getAdmins function.

  static List<_Person>? _memContributors;
  static List<_Person>? _memAdmins;

  static const _contributorsCacheKey = 'credits_contributors';

  /// For GitHub's list, which allows few requests from one campus network.
  static const _cacheTtlHours = 24 * 30;

  final LocalCacheService _localCache = LocalCacheService();


  List<_Person> _contributors = const [];
  bool _loadingContributors = true;

  List<_Person> _admins = const [];
  bool _loadingAdmins = true;

  @override
  void initState() {
    super.initState();
    _loadContributors();
    _loadAdmins();
  }

  Future<void> _loadAdmins() async {
    final cached = _memAdmins;
    if (cached != null) {
      if (mounted) {
        setState(() {
          _admins = cached;
          _loadingAdmins = false;
        });
      }
      return;
    }

    try {
      _admins =
          (await AdminService.getAdmins())
              .map(
                (a) => _Person(
                  name: a['name'] as String? ?? '',
                  subtitle: 'Admin',
                  avatarUrl: a['photoUrl'] as String?,
                ),
              )
              .where((p) => p.name.isNotEmpty)
              .toList();
      if (_admins.isNotEmpty) {
        _memAdmins = _admins;
      }
    } catch (_) {
      // Leave empty on failure; the section shows a friendly note.
    }
    if (mounted) setState(() => _loadingAdmins = false);
  }

  Future<void> _loadContributors() async {
    final cached = _memContributors ?? await _readCache(_contributorsCacheKey);
    if (cached != null) {
      _memContributors = cached;
      if (mounted) {
        setState(() {
          _contributors = cached;
          _loadingContributors = false;
        });
      }
      return;
    }

    try {
      final res = await http.get(
        Uri.parse(
          'https://api.github.com/repos/$_githubRepoSlug/contributors?per_page=50',
        ),
        headers: {'Accept': 'application/vnd.github+json'},
      );
      if (res.statusCode == 200) {
        final list =
            (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
        final fetched =
            list
                .where(
                  (c) =>
                      (c['type'] == 'User') &&
                      !(c['login'] as String? ?? '').endsWith('[bot]'),
                )
                .map((c) {
                  final n = (c['contributions'] as num?)?.toInt() ?? 0;
                  return _Person(
                    name: c['login'] as String? ?? '',
                    subtitle: '$n contribution${n == 1 ? '' : 's'}',
                    avatarUrl: c['avatar_url'] as String?,
                    url: c['html_url'] as String?,
                  );
                })
                .toList();
        if (fetched.isNotEmpty) {
          _contributors = fetched;
          _memContributors = fetched;
          await _writeCache(_contributorsCacheKey, fetched);
        }
      }
    } catch (_) {
      // Leave empty on failure; the section shows a friendly note.
    }
    if (mounted) setState(() => _loadingContributors = false);
  }

  Future<List<_Person>?> _readCache(String key) async {
    final raw = await _localCache.read(key, maxAgeHours: _cacheTtlHours);
    if (raw == null || raw.isEmpty) return null;
    return raw.map((m) => _Person.fromMap(m)).toList();
  }

  Future<void> _writeCache(String key, List<_Person> people) =>
      _localCache.write(key, people.map((p) => p.toMap()).toList());

  Future<void> _open(String? url) async {
    if (url == null) return;
    final uri = Uri.tryParse(url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.about)],
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.info_outline,
          title: 'About',
          subtitle: 'The Tabulr team',
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            children: [
              _appHeader(scheme),
              const SizedBox(height: AppDesign.spacingLg),
              _guideCard(scheme),
              const SizedBox(height: AppDesign.spacingLg),
              _section('Creator', [_personTile(_creator, scheme)]),
              const SizedBox(height: AppDesign.spacingLg),
              _section('GitHub Contributors', [
                ..._contributorChildren(scheme),
                ListTile(
                  leading: const Icon(Icons.star_border_rounded),
                  title: const Text('Star on GitHub'),
                  onTap: () => _open(AppUrls.githubRepo),
                ),
              ]),
              const SizedBox(height: AppDesign.spacingLg),
              _section('Tabulr Admins', _adminChildren(scheme)),
              const SizedBox(height: AppDesign.spacingXl),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _adminChildren(ColorScheme scheme) {
    if (_loadingAdmins) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppDesign.spacingMd),
          child: Center(child: TileLoader()),
        ),
      ];
    }
    if (_admins.isEmpty) {
      return [_emptyNote('Admins will be listed here.', scheme)];
    }
    return [for (final a in _admins) _personTile(a, scheme)];
  }

  List<Widget> _contributorChildren(ColorScheme scheme) {
    if (_loadingContributors) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppDesign.spacingMd),
          child: Center(child: TileLoader()),
        ),
      ];
    }
    if (_contributors.isEmpty) {
      // Reached when GitHub is unreachable or rate-limited (60/hr per IP,
      // unauthenticated), not when the repo is unset — that is configured above.
      return [_emptyNote("Couldn't load contributors from GitHub.", scheme)];
    }
    // Contributor names are GitHub handles — show them verbatim.
    return [
      for (final c in _contributors) _personTile(c, scheme, titleCase: false),
    ];
  }

  Widget _appHeader(ColorScheme scheme) {
    final config = ConfigService();
    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppDesign.cardColor(context),
            borderRadius: AppDesign.cardBorderRadius(context),
          ),
          alignment: Alignment.center,
          child: const TabulrMark(height: 44),
        ),
        const SizedBox(height: AppDesign.spacingSm + 4),
        Text(
          config.appName,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          'v${config.appVersion}',
          style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Made with ',
              style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
            ),
            Icon(
              Icons.favorite,
              size: 12,
              color: scheme.error.withValues(alpha: 0.75),
            ),
            Text(
              ' for students',
              style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _guideCard(ColorScheme scheme) {
    final info = AppTools.of(AppTool.guide);
    return TabulrSurface(
      onTap: () => info.pushOn(Navigator.of(context)),
          level: TabulrSurfaceLevel.panel,
          padding: const EdgeInsets.all(AppDesign.spacingMd),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: AppDesign.innerBorderRadius(context),
                ),
                child: Icon(info.icon, size: 22, color: scheme.primary),
              ),
              const SizedBox(width: AppDesign.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.description,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: AppDesign.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppDesign.spacingSm),
              HoverNudge(child: Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: scheme.primary,
              )),
            ],
          ),
        );
  }

  Widget _section(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: AppDesign.spacingSm),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: AppDesign.cardDecoration(context),
          // ListTiles paint ink/background on the nearest Material; provide a
          // transparent one above the decorated box so they stay visible.
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: children),
            ),
          ),
        ),
      ],
    );
  }

  Widget _personTile(
    _Person person,
    ColorScheme scheme, {
    bool titleCase = true,
  }) {
    final initials =
        person.name.isEmpty
            ? '?'
            : person.name
                .trim()
                .split(RegExp(r'\s+'))
                .take(2)
                .map((w) => w[0])
                .join();
    return ListTile(
      onTap: person.url == null ? null : () => _open(person.url),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: scheme.primary.withValues(alpha: 0.15),
        backgroundImage:
            (person.avatarUrl != null) ? NetworkImage(person.avatarUrl!) : null,
        child:
            person.avatarUrl == null
                ? Text(
                  initials.toUpperCase(),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                )
                : null,
      ),
      title: Text(
        titleCase ? titleCaseName(person.name) : person.name,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle:
          person.subtitle == null
              ? null
              : Text(person.subtitle!, style: const TextStyle(fontSize: 12)),
      trailing:
          person.url == null
              ? null
              : Icon(
                Icons.open_in_new_rounded,
                size: 16,
                color: AppDesign.muted(context),
              ),
    );
  }

  Widget _emptyNote(String text, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontStyle: FontStyle.italic,
          color: AppDesign.muted(context),
        ),
      ),
    );
  }
}
