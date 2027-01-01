import 'package:flutter/material.dart';
import 'package:moviedex/services/list_service.dart';
import 'package:moviedex/widgets/poster_grid_page.dart';

class MyListPage extends StatelessWidget {
  const MyListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PosterGridPage(
      title: 'My List',
      heroScope: 'mylist',
      emptyIcon: Icons.playlist_add,
      emptyText: 'No items in your list yet',
      loadItems: () => ListService.instance.getList(),
    );
  }
}
