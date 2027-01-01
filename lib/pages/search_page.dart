import 'package:flutter/material.dart';
import 'package:flutter_debouncer/flutter_debouncer.dart';
import 'package:moviedex/api/class/title_filters.dart';
import 'package:moviedex/services/settings_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/utils/responsive.dart';
import 'package:moviedex/utils/ui_constants.dart';
import 'package:moviedex/widgets/ambient.dart';
import 'package:moviedex/widgets/glass.dart';
import 'package:moviedex/widgets/title_browser.dart';

/// Search by name, narrowed by filters. Without a text the filters alone
/// decide what is shown.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  /// Follows anime mode until the user changes it for this search.
  TitleFilters _filters =
      TitleFilters(anime: SettingsService.instance.animeMode);
  bool isSearching = false;
  String searchQuery = '';
  final TextEditingController textEditingController = TextEditingController();
  final Debouncer _debouncer = Debouncer();
  final _focusNode = FocusNode();

  void _handleTextFieldChange(String value) {
    _debouncer.debounce(
      duration: const Duration(milliseconds: 500),
      onDebounce: () {
        // The text may have been cleared while waiting.
        if (!mounted || textEditingController.text != value) return;
        setState(() => searchQuery = value.trim());
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() => isSearching = _focusNode.hasFocus);
    });

    textEditingController.addListener(() {
      final text = textEditingController.text;
      if (text.isNotEmpty) {
        if (text != searchQuery) _handleTextFieldChange(text);
      } else if (mounted) {
        _debouncer.cancel();
        setState(() => searchQuery = '');
      }
    });
  }

  @override
  void dispose() {
    _debouncer.cancel();
    textEditingController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AmbientScaffold(
      body: Column(
        children: [
          _buildAppBar(),
          Expanded(
            child: TitleBrowser(
              query: searchQuery,
              filters: _filters,
              onFiltersChanged: (f) => setState(() => _filters = f),
              canChangeAnime: true,
              heroScope: 'search',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    final pad = Responsive.pagePadding(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, 12, pad, 8),
        child: MaxWidthBox(
          maxWidth: Responsive.maxPageWidth,
          child: Row(
            children: [
              GlassIconButton(
                icon: AppIcons.back,
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 12),
              Expanded(child: _buildSearchField()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final accent = Theme.of(context).colorScheme.primary;
    return Glass(
      radius: UIConstants.searchBarHeight / 2,
      tint: isSearching ? accent.withValues(alpha: 0.16) : null,
      child: TextField(
        controller: textEditingController,
        focusNode: _focusNode,
        autofocus: Responsive.hasPointer,
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        decoration: InputDecoration(
          hintText: _filters.anime ? 'Search anime' : 'Search movies and shows',
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          prefixIcon: Icon(AppIcons.search,
              size: 21, color: isSearching ? accent : Colors.white70),
          suffixIcon: textEditingController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(AppIcons.clear, size: 20),
                  tooltip: 'Clear',
                  onPressed: textEditingController.clear,
                )
              : null,
        ),
        // Rebuild so the clear button appears immediately.
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}
