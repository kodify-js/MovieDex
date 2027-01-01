import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moviedex/api/models/list_item_model.dart';
import 'package:moviedex/pages/settings/manage_titles_page.dart';
import 'package:moviedex/services/hive_helper.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/utils/app_icons.dart';
import 'package:moviedex/widgets/poster_grid_page.dart';

class MyListPage extends StatelessWidget {
  const MyListPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const PosterGridPage(title: 'My List', child: MyListView());
}

class MyListView extends StatelessWidget {
  const MyListView({super.key});

  @override
  Widget build(BuildContext context) {
    return PosterGridView(
      heroScope: 'mylist',
      list: SavedTitles.myList,
      emptyIcon: AppIcons.bookmark,
      emptyText: 'No items in your list yet',
      listenable:
          HiveHelper.boxIfOpen<ListItem>(ListService.boxName)?.listenable(),
      loadItems: () => ListService.instance.getList(),
    );
  }
}
