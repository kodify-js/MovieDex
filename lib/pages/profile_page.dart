import 'package:appwrite/models.dart' as appwrite;
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/models/downloads_manager.dart';
import 'package:moviedex/pages/downloads_page.dart';
import 'package:moviedex/pages/info_page.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/pages/settings_page.dart';
import 'package:moviedex/pages/auth/login_page.dart'; // Add this import
import 'package:moviedex/pages/auth/signup_page.dart'; // Add this import
import 'package:moviedex/services/watch_history_service.dart';
import 'package:moviedex/utils/error_handlers.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/pages/my_list_page.dart';
import 'package:moviedex/pages/watch_history_page.dart';
import 'package:moviedex/services/settings_service.dart';
import 'dart:async';
import 'package:moviedex/components/downloads_list.dart';
import 'package:moviedex/services/appwrite_service.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/saved_title_options.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/page_header.dart';
import 'package:moviedex/widgets/poster_card.dart';
import 'package:moviedex/widgets/profile_card.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with AutomaticKeepAliveClientMixin {
  // Add StreamController for list updates
  final _listUpdateController = StreamController<void>.broadcast();
  final _watchHistoryController = StreamController<void>.broadcast();

  bool _isIncognito = false;
  StreamSubscription<bool>? _incognitoSub;
  Listenable? _savedTitles;
  late Future<appwrite.User?> _userFuture = _getCurrentUser();

  /// Later refreshes keep showing the known account instead of a placeholder.
  bool _userLoaded = false;

  @override
  bool get wantKeepAlive => true; // Keep page state alive

  @override
  void initState() {
    super.initState();
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    await SettingsService.instance.init();
    await WatchHistoryService.instance.init();
    await ListService.instance.init();
    if (!mounted) return;
    _savedTitles = Listenable.merge(
        [SavedTitles.myList.changes, SavedTitles.history.changes])
      ..addListener(_refreshLists);
    unawaited(_syncLists());
    await _initSettings();
    if (!mounted) return;

    // Listen to incognito mode changes
    _incognitoSub = SettingsService.instance.incognitoStream.listen((value) {
      if (mounted) {
        setState(() => _isIncognito = value);
        // Refresh lists when incognito mode changes
        _listUpdateController.add(null);
        _watchHistoryController.add(null);
      }
    });
  }

  void _refreshLists() {
    _listUpdateController.add(null);
    _watchHistoryController.add(null);
  }

  /// Merges cloud data, then shows it.
  Future<void> _syncLists() async {
    try {
      await Future.wait([
        WatchHistoryService.instance.syncWithAppwrite(),
        WatchHistoryService.instance.syncContinueWatching(),
        ListService.instance.syncWithAppwrite(),
      ]);
    } catch (e) {
      debugPrint('ProfilePage: sync failed: $e');
    }
    if (!mounted) return;
    _listUpdateController.add(null);
    _watchHistoryController.add(null);
  }

  Future<void> _initSettings() async {
    final settingsBox = await Hive.openBox('settings');
    final value = settingsBox.get('incognitoMode', defaultValue: false);
    if (!mounted) return;
    setState(() => _isIncognito = value == true);
  }

  @override
  void dispose() {
    _incognitoSub?.cancel();
    _savedTitles?.removeListener(_refreshLists);
    _listUpdateController.close();
    _watchHistoryController.close();
    super.dispose();
  }

  Future<void> _exitIncognitoMode() async {
    final settingsService = SettingsService.instance;
    await settingsService.setIncognitoMode(false);

    // Update local state
    if (!mounted) return;
    setState(() => _isIncognito = false);

    // Refresh lists
    await _handleRefresh();
  }

  Future<void> _handleRefresh() async {
    // Sync data when manually refreshing
    await _syncLists();
    if (!mounted) return;
    setState(() => _userFuture = _getCurrentUser());
  }

  /// Push [page] and refresh lists/user when coming back (e.g. after login
  /// or after adding something to My List).
  Future<void> _pushAndRefresh(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => page),
    );
    if (!mounted) return;
    setState(() => _userFuture = _getCurrentUser());
    _listUpdateController.add(null);
    _watchHistoryController.add(null);
  }

  /// Login and sign-up: also fetch the account's lists afterwards.
  Future<void> _openAuth(Widget page) async {
    await _pushAndRefresh(page);
    await _syncLists();
  }

  void _openInfo(ListItem item, String heroTag) {
    _pushAndRefresh(Infopage(
      id: item.contentId,
      type: item.type,
      title: item.title,
      posterUrl: item.poster,
      heroTag: heroTag,
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    return FutureBuilder<appwrite.User?>(
      future: _userFuture,
      builder: (context, snapshot) {
        final appwrite.User? currentUser = snapshot.data;

        return Column(
          children: [
            PageHeader(
              title: 'Profile',
              actions: [
                GlassIconButton(
                  icon: AppIcons.settings,
                  tooltip: 'Settings',
                  onPressed: () => _pushAndRefresh(const SettingsPage()),
                ),
              ],
            ),
            AnimatedSize(
              duration: Motion.of(context, Motion.medium),
              curve: Motion.emphasized,
              child: _isIncognito
                  ? _buildIncognitoBanner()
                  : const SizedBox(width: double.infinity),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverMaxWidth(
                      maxWidth: Responsive.maxContentWidth,
                      top: 4,
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                      sliver: SliverList.list(
                        children: [
                          FadeInUp(
                            // Every list change is also sent to this stream.
                            child: StreamBuilder<void>(
                              stream: _watchHistoryController.stream,
                              builder: (context, _) => _buildProfileCard(
                                currentUser,
                                loading: !_userLoaded,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // My List section with StreamBuilder
                          StreamBuilder<void>(
                            stream: _listUpdateController.stream,
                            builder: (context, _) => _buildMyList(),
                          ),
                          // Watch History with StreamBuilder
                          StreamBuilder<void>(
                            stream: _watchHistoryController.stream,
                            builder: (context, _) => _buildWatchHistory(),
                          ),
                          const SizedBox(height: 16),
                          const DownloadsList(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<appwrite.User?> _getCurrentUser() async {
    try {
      if (await AppwriteService.instance.isLoggedIn()) {
        return await AppwriteService.instance.getCurrentUser();
      }
    } catch (e) {
      debugPrint('Error getting current user: $e');
    } finally {
      _userLoaded = true;
    }
    return null;
  }

  Widget _buildIncognitoBanner() {
    return Padding(
      padding: EdgeInsets.fromLTRB(Responsive.pagePadding(context), 0,
          Responsive.pagePadding(context), 10),
      child: Glass(
        radius: 24,
        shadow: false,
        padding: const EdgeInsets.fromLTRB(18, 2, 8, 2),
        child: Row(
          children: [
            const Icon(AppIcons.incognito, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Incognito mode is on',
                  style: TextStyle(color: Colors.white)),
            ),
            TextButton(
              onPressed: _exitIncognitoMode,
              child: const Text('Turn off'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCard(appwrite.User? user, {required bool loading}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListenableBuilder(
        listenable: DownloadsManager.instance,
        builder: (context, _) => ProfileCard(
          loading: loading,
          account: user == null
              ? null
              : ProfileAccount(
                  id: user.$id,
                  name: user.name,
                  email: user.email,
                  memberSince: DateTime.tryParse(user.registration)?.toLocal(),
                ),
          stats: [
            ProfileStat(
              value: ListService.instance.getList().length,
              label: 'My List',
              onTap: () => _pushAndRefresh(const MyListPage()),
            ),
            ProfileStat(
              value: WatchHistoryService.instance.getWatchHistory().length,
              label: 'Watched',
              onTap: () => _pushAndRefresh(const WatchHistoryPage()),
            ),
            ProfileStat(
              value: DownloadsManager.instance.getDownloads().length,
              label: 'Downloads',
              onTap: () => _pushAndRefresh(const DownloadsPage()),
            ),
          ],
          onLogin: () => _openAuth(const LoginPage()),
          onSignup: () => _openAuth(const SignupPage()),
          onLogout: () => _handleLogout(context),
        ),
      ),
    );
  }

  Future<void> _handleLogout(BuildContext context) async {
    try {
      await AppwriteService.instance.deleteCurrentSession();
      await WatchHistoryService.instance.setProgressAccount(null);
      if (!mounted || !context.mounted) return;
      setState(() => _userFuture = _getCurrentUser());
      ErrorHandlers.showSuccessSnackbar(context, 'Successfully logged out');
    } catch (e) {
      if (mounted && context.mounted) {
        ErrorHandlers.showErrorSnackbar(context, e);
      }
    }
  }

  /// Frosted card used by the "My List" and "Watch History" sections.
  Widget _buildSection({
    required String title,
    required IconData icon,
    required IconData emptyIcon,
    required String emptyText,
    required VoidCallback onOpen,
    required List<ListItem> items,
    required String heroScope,
    required SavedTitles list,
    VoidCallback? onHeaderLongPress,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              leading: Icon(icon, color: Colors.white),
              title:
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
              trailing: const Icon(AppIcons.chevronRight,
                  color: Colors.white70, size: 18),
              onTap: onOpen,
              onLongPress: onHeaderLongPress,
            ),
            AnimatedSize(
              duration: Motion.of(context, Motion.medium),
              curve: Motion.emphasized,
              alignment: Alignment.topCenter,
              child: items.isEmpty
                  ? _buildEmptySection(emptyIcon, emptyText)
                  : _buildPosterStrip(items, heroScope, list),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptySection(IconData icon, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Icon(icon, size: 32, color: Colors.white.withValues(alpha: 0.5)),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPosterStrip(
    List<ListItem> items,
    String heroScope,
    SavedTitles list,
  ) {
    final width = Responsive.posterWidth(context);
    const vPad = 12.0;
    return SizedBox(
      height: width * 1.5 + vPad * 2,
      child: ScrollConfiguration(
        behavior: const DragScrollBehavior(),
        child: AnimationLimiter(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: vPad),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = items[index];
              final tag = '$heroScope-${item.type}-${item.contentId}-$index';
              return StaggeredEntrance(
                index: index,
                horizontal: true,
                child: SizedBox(
                  width: width,
                  child: PosterCard(
                    imageUrl: item.poster,
                    width: width,
                    heroTag: tag,
                    title: item.title,
                    onTap: () => _openInfo(item, tag),
                    onMore: () =>
                        showSavedTitleOptions(this.context, list, item),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWatchHistory() {
    final watchHistory = WatchHistoryService.instance.getWatchHistory();
    return _buildSection(
      title: "Watch History",
      icon: AppIcons.history,
      emptyIcon: AppIcons.history,
      emptyText: "No Watch History yet",
      heroScope: 'profile-history',
      items: watchHistory,
      onOpen: () => _pushAndRefresh(const WatchHistoryPage()),
      list: SavedTitles.history,
      onHeaderLongPress: _showClearHistoryDialog,
    );
  }

  void _showClearHistoryDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear Watch History?'),
        content:
            const Text('This will remove all items from your watch history. '
                'This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await WatchHistoryService.instance.clearAllHistory();
              if (!mounted) return;
              _watchHistoryController.add(null); // Refresh list
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Watch history cleared')),
              );
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }

  Widget _buildMyList() {
    return _buildSection(
      title: "My List",
      icon: AppIcons.bookmark,
      emptyIcon: AppIcons.bookmark,
      emptyText: "No items in your list yet",
      heroScope: 'profile-mylist',
      list: SavedTitles.myList,
      items: ListService.instance.getList(),
      onOpen: () => _pushAndRefresh(const MyListPage()),
    );
  }
}
