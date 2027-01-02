import 'package:flutter/material.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/motion.dart';

/// The signed-in account, as shown on the [ProfileCard].
class ProfileAccount {
  final String id;
  final String name;
  final String email;
  final DateTime? memberSince;

  const ProfileAccount({
    required this.id,
    required this.name,
    required this.email,
    this.memberSince,
  });

  String get displayName => name.trim().isNotEmpty ? name.trim() : 'User';

  String get initial {
    final source = name.trim().isNotEmpty ? name.trim() : email.trim();
    return source.isEmpty ? 'U' : source.characters.first.toUpperCase();
  }
}

/// A count on the [ProfileCard] that opens the page it counts.
class ProfileStat {
  final int value;
  final String label;
  final VoidCallback onTap;
  const ProfileStat(
      {required this.value, required this.label, required this.onTap});
}

/// Who is signed in, what they have saved, and the account actions.
/// A null [account] is a guest.
class ProfileCard extends StatelessWidget {
  final ProfileAccount? account;
  final bool loading;
  final List<ProfileStat> stats;
  final VoidCallback onLogin;
  final VoidCallback onSignup;
  final VoidCallback onLogout;

  const ProfileCard({
    super.key,
    required this.account,
    this.loading = false,
    required this.stats,
    required this.onLogin,
    required this.onSignup,
    required this.onLogout,
  });

  static const _wideMin = 640.0;
  static const _pad = 18.0;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideMin;
          return AnimatedSize(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.emphasized,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(_pad),
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, Motion.medium),
                    child: KeyedSubtree(
                      key: ValueKey(
                          loading ? 'loading' : account?.id ?? 'guest'),
                      child: loading
                          ? const _LoadingIdentity()
                          : _header(context, wide),
                    ),
                  ),
                ),
                const Divider(height: 1, thickness: 1, color: Colors.white10),
                _StatsRow(stats),
                if (!loading && !wide && account != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(_pad, 4, _pad, _pad),
                    child: _logoutButton(expand: true),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final identity = _Identity(account);
    if (wide) {
      return Row(
        children: [
          Expanded(child: identity),
          const SizedBox(width: 20),
          if (account != null)
            _logoutButton()
          else ...[
            _signupButton(),
            const SizedBox(width: 10),
            _loginButton(),
          ],
        ],
      );
    }
    if (account != null) return identity;
    return Column(
      children: [
        identity,
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: _loginButton(expand: true)),
            const SizedBox(width: 10),
            Expanded(child: _signupButton(expand: true)),
          ],
        ),
      ],
    );
  }

  Widget _loginButton({bool expand = false}) => GlassButton(
      primary: true, label: 'Log in', expand: expand, onPressed: onLogin);

  Widget _signupButton({bool expand = false}) =>
      GlassButton(label: 'Sign up', expand: expand, onPressed: onSignup);

  Widget _logoutButton({bool expand = false}) =>
      GlassButton(label: 'Log out', expand: expand, onPressed: onLogout);
}

class _Identity extends StatelessWidget {
  final ProfileAccount? account;
  const _Identity(this.account);

  @override
  Widget build(BuildContext context) {
    final account = this.account;
    final scheme = Theme.of(context).colorScheme;
    final secondary = TextStyle(color: scheme.onSurfaceVariant, fontSize: 14);
    final since = account?.memberSince;
    return Row(
      children: [
        _Avatar(account),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                account?.displayName ?? 'Guest',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  height: 1.15,
                  letterSpacing: -0.4,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                account?.email ?? 'Log in to sync your list and history',
                maxLines: account == null ? 3 : 1,
                overflow: TextOverflow.ellipsis,
                style: secondary,
              ),
              if (since != null) ...[
                const SizedBox(height: 2),
                Text('Member since ${since.year}', style: secondary),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The account's initial on the accent colour; a neutral icon for guests.
class _Avatar extends StatelessWidget {
  final ProfileAccount? account;
  const _Avatar(this.account);

  static const size = 68.0;

  @override
  Widget build(BuildContext context) {
    final account = this.account;
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color:
              account == null ? scheme.surfaceContainerHighest : scheme.primary,
        ),
        child: account == null
            ? Icon(AppIcons.person, size: 34, color: scheme.onSurfaceVariant)
            : Text(
                account.initial,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 30,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

/// Same shape as [_Identity], so the card doesn't jump once it is known.
class _LoadingIdentity extends StatelessWidget {
  const _LoadingIdentity();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(6)),
        );
    return Semantics(
      label: 'Loading account',
      child: Row(
        children: [
          Container(
            width: _Avatar.size,
            height: _Avatar.size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(120, 20),
                const SizedBox(height: 10),
                bar(170, 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final List<ProfileStat> stats;
  const _StatsRow(this.stats);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final stat in stats)
          Expanded(
            child: Semantics(
              button: true,
              label: '${stat.label}, ${stat.value}',
              excludeSemantics: true,
              onTap: stat.onTap,
              child: InkWell(
                onTap: stat.onTap,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
                  child: Column(
                    children: [
                      _fit(
                        '${stat.value}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      _fit(
                        stat.label,
                        TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static Widget _fit(String text, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: style));
}
