import 'package:appwrite/models.dart' as appwrite;
import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:hive/hive.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/info_page.dart';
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
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/widgets/motion.dart';
import 'package:moviedex/widgets/poster_card.dart';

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
  late Future<appwrite.User?> _userFuture = _getCurrentUser();

  @override
  bool get wantKeepAlive => true; // Keep page state alive

  @override
  void initState() {
    super.initState();
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    await SettingsService.instance.init();
    await WatchHistoryService.instance.init().then((_) {
      WatchHistoryService.instance.syncWithAppwrite();
    });
    await ListService.instance.init().then((_) {
      ListService.instance.syncWithAppwrite();
    });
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

  Future<void> _initSettings() async {
    final settingsBox = await Hive.openBox('settings');
    final value = settingsBox.get('incognitoMode', defaultValue: false);
    if (!mounted) return;
    setState(() => _isIncognito = value == true);
  }

  @override
  void dispose() {
    _incognitoSub?.cancel();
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
    await WatchHistoryService.instance.syncWithAppwrite();
    if (!mounted) return;
    setState(() => _userFuture = _getCurrentUser());
    _listUpdateController.add(null);
    _watchHistoryController.add(null);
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

  void _openInfo(ListItem item, String heroTag) {
    _pushAndRefresh(Infopage(
      id: item.contentId,
      type: item.type,
      title: item.title,
      posterUrl: item.poster,
      heroTag: heroTag,
    ));
  }

  Future<void> _handleWatchHistoryItemTap(ListItem item,
      {String? heroTag}) async {
    try {
      if (mounted) {
        await _pushAndRefresh(Infopage(
          id: item.contentId,
          type: item.type,
          title: item.title,
          posterUrl: item.poster,
          heroTag: heroTag,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    final pad = Responsive.pagePadding(context);
    return FutureBuilder<appwrite.User?>(
      future: _userFuture,
      builder: (context, snapshot) {
        final appwrite.User? currentUser = snapshot.data;

        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          appBar: AppBar(
            title: const Text("Profile"),
            backgroundColor: Colors.transparent,
            elevation: 0,
            titleSpacing: pad,
            actions: [
              IconButton(
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => _pushAndRefresh(const SettingsPage()),
                tooltip: 'Settings',
                color: Colors.white,
              ),
              SizedBox(width: (pad - 12).clamp(4.0, 40.0)),
            ],
          ),
          body: Column(
            children: [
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
                        top: 8,
                        bottom: 24,
                        sliver: SliverList.list(
                          children: [
                            FadeInUp(
                              child: _buildProfileHeader(
                                currentUser,
                                loading: snapshot.connectionState ==
                                    ConnectionState.waiting,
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
          ),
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
    }
    return null;
  }

  Widget _buildIncognitoBanner() {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            const Icon(Icons.person_off_rounded, color: Colors.white),
            const Text(
              'Incognito Mode',
              style: TextStyle(color: Colors.white),
            ),
            TextButton(
              onPressed: _exitIncognitoMode,
              child: const Text('Exit'),
            ),
          ],
        ),
      ),
    );
  }

  static String _initial(appwrite.User user) {
    final source = user.name.trim().isNotEmpty ? user.name : user.email;
    final trimmed = source.trim();
    return trimmed.isEmpty ? 'U' : trimmed.substring(0, 1).toUpperCase();
  }

  Widget _buildProfileHeader(appwrite.User? user, {bool loading = false}) {
    final wide = !Responsive.isCompact(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.2),
                  Colors.white.withValues(alpha: 0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.2),
                width: 1.5,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: wide ? 32 : 20, vertical: wide ? 28 : 24),
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.medium),
                child: loading
                    ? const SizedBox(
                        key: ValueKey('loading'),
                        height: 120,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : KeyedSubtree(
                        key: ValueKey(user?.$id ?? 'guest'),
                        child: user != null
                            ? _buildUserHeader(user, wide)
                            : _buildGuestHeader(),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserHeader(appwrite.User user, bool wide) {
    final avatar = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.5),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: CircleAvatar(
        radius: wide ? 44 : 40,
        backgroundColor:
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
        child: Text(
          _initial(user),
          style: const TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment:
          wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          user.name.trim().isNotEmpty ? user.name : 'User',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          user.email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
    final logout = OutlinedButton(
      onPressed: () => _handleLogout(context),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      ),
      child: const Text('Logout', style: TextStyle(color: Colors.white)),
    );

    if (wide) {
      return Row(
        children: [
          avatar,
          const SizedBox(width: 24),
          Expanded(child: details),
          const SizedBox(width: 16),
          logout,
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        avatar,
        const SizedBox(height: 16),
        details,
        const SizedBox(height: 16),
        logout,
      ],
    );
  }

  Widget _buildGuestHeader() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.2),
                  width: 2,
                ),
              ),
              child: const CircleAvatar(
                radius: 50,
                backgroundColor: Colors.transparent,
                child: Icon(
                  Icons.person_outline,
                  size: 50,
                  color: Colors.white70,
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  "Guest User",
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          "Login to sync across all devices",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            color: Colors.white.withValues(alpha: 0.8),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            ElevatedButton(
              onPressed: () => _pushAndRefresh(const LoginPage()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 12,
                ),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.login),
                  SizedBox(width: 8),
                  Text(
                    "Login",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _pushAndRefresh(const SignupPage()),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_add),
                  SizedBox(width: 8),
                  Text(
                    "Sign Up",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _handleLogout(BuildContext context) async {
    try {
      await AppwriteService.instance.deleteCurrentSession();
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
    void Function(ListItem item)? onLongPressItem,
    VoidCallback? onHeaderLongPress,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.1),
                  Colors.white.withValues(alpha: 0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  leading: Icon(icon, color: Colors.white),
                  title: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  trailing:
                      const Icon(Icons.chevron_right, color: Colors.white),
                  onTap: onOpen,
                  onLongPress: onHeaderLongPress,
                ),
                AnimatedSize(
                  duration: Motion.of(context, Motion.medium),
                  curve: Motion.emphasized,
                  alignment: Alignment.topCenter,
                  child: items.isEmpty
                      ? _buildEmptySection(emptyIcon, emptyText)
                      : _buildPosterStrip(items, heroScope, onLongPressItem),
                ),
              ],
            ),
          ),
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
          Icon(icon, size: 48, color: Colors.white.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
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
    void Function(ListItem item)? onLongPressItem,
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
                    onLongPress: onLongPressItem == null
                        ? null
                        : () => onLongPressItem(item),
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
      icon: Icons.history_rounded,
      emptyIcon: Icons.history_rounded,
      emptyText: "No Watch History yet",
      heroScope: 'profile-history',
      items: watchHistory,
      onOpen: () => _pushAndRefresh(const WatchHistoryPage()),
      onLongPressItem: _showHistoryItemOptions,
      onHeaderLongPress: _showClearHistoryDialog,
    );
  }

  void _showHistoryItemOptions(ListItem item) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('Remove from History'),
              onTap: () async {
                Navigator.pop(context);
                await WatchHistoryService.instance
                    .removeFromHistory(item.contentId.toString());
                if (!_watchHistoryController.isClosed) {
                  _watchHistoryController.add(null); // Refresh list
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('Play'),
              onTap: () {
                Navigator.pop(context);
                _handleWatchHistoryItemTap(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('View Details'),
              onTap: () {
                Navigator.pop(context);
                _handleWatchHistoryItemTap(item);
              },
            ),
          ],
        ),
      ),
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
            style: TextButton.styleFrom(foregroundColor: Colors.red),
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
      icon: Icons.playlist_add_check_rounded,
      emptyIcon: Icons.playlist_add,
      emptyText: "No items in your list yet",
      heroScope: 'profile-mylist',
      items: ListService.instance.getList(),
      onOpen: () => _pushAndRefresh(const MyListPage()),
    );
  }
}
