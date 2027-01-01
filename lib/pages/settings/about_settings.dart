// MovieDex - Settings › About
//
// Part of MovieDex - MIT Licensed

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:moviedex/pages/settings/settings_widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutSettings extends StatefulWidget {
  const AboutSettings({super.key});

  @override
  State<AboutSettings> createState() => _AboutSettingsState();
}

class _AboutSettingsState extends State<AboutSettings> {
  static const _repoOwner = 'kodify-js';
  static const _repoName = 'MovieDex';

  // Kept across rebuilds/section switches so GitHub is only queried once.
  static Map<String, dynamic>? _repoInfo;
  static Map<String, dynamic>? _maintainerInfo;
  static String _version = '';

  @override
  void initState() {
    super.initState();
    if (_version.isEmpty) {
      PackageInfo.fromPlatform().then((info) {
        if (mounted) setState(() => _version = info.version);
      }).catchError((_) {});
    }
    if (_repoInfo == null || _maintainerInfo == null) _fetchGitHubInfo();
  }

  Future<void> _fetchGitHubInfo() async {
    const headers = {'Accept': 'application/vnd.github.v3+json'};
    try {
      final responses = await Future.wait([
        http.get(
          Uri.parse('https://api.github.com/repos/$_repoOwner/$_repoName'),
          headers: headers,
        ),
        http.get(
          Uri.parse('https://api.github.com/users/$_repoOwner'),
          headers: headers,
        ),
      ]);
      if (!mounted) return;
      if (responses.every((r) => r.statusCode == 200)) {
        setState(() {
          _repoInfo = json.decode(responses[0].body) as Map<String, dynamic>;
          _maintainerInfo =
              json.decode(responses[1].body) as Map<String, dynamic>;
        });
      }
    } catch (_) {
      // Offline or rate limited: the section simply hides the stats.
    }
  }

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showSettingsSnack(context, 'Could not open $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final repo = _repoInfo;
    final maintainer = _maintainerInfo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero card
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.3)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primary.withValues(alpha: 0.25),
                  scheme.surfaceContainer,
                ],
              ),
            ),
            child: Column(
              children: [
                Text(
                  'MovieDex',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _version.isEmpty ? 'Version …' : 'Version $_version',
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Open source movie streaming app',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (repo != null) ...[
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _GitHubStat(
                        icon: Icons.star_rounded,
                        count: '${repo['stargazers_count'] ?? 0}',
                        label: 'Stars',
                        color: scheme.primary,
                      ),
                      _GitHubStat(
                        icon: Icons.call_split_rounded,
                        count: '${repo['forks_count'] ?? 0}',
                        label: 'Forks',
                        color: Colors.green,
                      ),
                      _GitHubStat(
                        icon: Icons.remove_red_eye_rounded,
                        count: '${repo['watchers_count'] ?? 0}',
                        label: 'Watchers',
                        color: Colors.purple,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        if (maintainer != null)
          SettingsGroup(
            title: 'Maintained by',
            children: [
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: CircleAvatar(
                  radius: 24,
                  backgroundColor: scheme.surfaceContainerHighest,
                  foregroundImage: maintainer['avatar_url'] is String
                      ? NetworkImage(maintainer['avatar_url'] as String)
                      : null,
                  child: const Icon(Icons.person_outline),
                ),
                title: Text(
                  '${maintainer['name'] ?? maintainer['login'] ?? _repoOwner}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: maintainer['bio'] == null
                    ? null
                    : Text(
                        '${maintainer['bio']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: maintainer['html_url'] is String
                    ? () => _launch(maintainer['html_url'] as String)
                    : null,
              ),
            ],
          ),
        SettingsGroup(
          title: 'Links',
          children: [
            SettingsTile(
              icon: Icons.code_rounded,
              title: 'View on GitHub',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => _launch('https://github.com/$_repoOwner/$_repoName'),
            ),
            SettingsTile(
              icon: Icons.bug_report_outlined,
              title: 'Report an issue',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () =>
                  _launch('https://github.com/$_repoOwner/$_repoName/issues'),
            ),
            SettingsTile(
              icon: Icons.description_outlined,
              title: 'Open source licences',
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'MovieDex',
                applicationVersion: _version,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GitHubStat extends StatelessWidget {
  final IconData icon;
  final String count;
  final String label;
  final Color color;

  const _GitHubStat({
    required this.icon,
    required this.count,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color),
        ),
        const SizedBox(height: 8),
        Text(count,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        Text(label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
