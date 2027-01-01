/**
 * MovieDex Content Provider Manager
 * 
 * Central manager for all streaming providers that:
 * - Aggregates multiple stream sources
 * - Manages provider instantiation
 * - Handles provider selection
 * - Provides unified access to streams
 * 
 * Part of MovieDex - MIT Licensed
 * Copyright (c) 2024 MovieDex Contributors
 */

import 'dart:convert';

import 'package:moviedex/api/api.dart';
import 'package:moviedex/api/class/stream_class.dart';
import 'package:moviedex/api/contentproviders/anime_providers/shonen.dart';
import 'package:moviedex/api/contentproviders/rive_providers/rive.dart';

abstract class Provider {
  String? get name;
  Future<List<StreamClass>> getStream();
}

/// Manages and coordinates multiple streaming providers
class ContentProvider {
  /// Content identifier

  final String title;
  final int id;

  /// Content type (movie/tv)
  final String type;

  /// Episode number for TV shows
  final int? episodeNumber;

  /// Season number for TV shows
  final int? seasonNumber;

  final List? animeEpisode;

  final bool? isAnime;

  final String? airDate;

  /// Release year of the movie or season, to tell remakes apart.
  final int? year;

  /// First release of the movie or show.
  final String? releaseDate;

  final bool? isDownloadMode;
  List<Rive> riveProviders = [];

  static bool isLowerPriorityRiveServer(String name) =>
      const {'nomis', 'faya', 'faye'}.contains(name.trim().toLowerCase());
  ContentProvider(
      {required this.id,
      required this.type,
      required this.title,
      this.isAnime = false,
      this.episodeNumber,
      this.airDate,
      this.year,
      this.releaseDate,
      this.seasonNumber,
      this.animeEpisode,
      this.isDownloadMode = false});
  Future<void> loadRiveProviders() async {
    try {
      final response = await Rive.requestApi('/api/providers',
          timeout: const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw StateError(
            'Rive provider lookup returned HTTP ${response.statusCode}');
      }
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final names = (payload['data'] as List<dynamic>).cast<String>().toList();
      riveProviders = [
        for (final name in [
          ...names.where((name) => !isLowerPriorityRiveServer(name)),
          ...names.where(isLowerPriorityRiveServer),
        ])
          Rive(
            id: id,
            type: type,
            episodeNumber: episodeNumber,
            seasonNumber: seasonNumber,
            name: name,
          ),
      ];
    } catch (e) {
      print("Error loading Rive providers: $e");
      riveProviders = [];
    }
  }

  /// Default server for anime.
  late final Shonen? _shonen = isAnime == true
      ? Shonen(
          title: title,
          type: type,
          episodeNumber: episodeNumber,
          seasonNumber: seasonNumber,
          year: year,
          releaseDate: releaseDate,
          loadEpisodeOrder: () => Api()
              .getEpisodeOrder(id: id, throughSeason: seasonNumber ?? 1),
        )
      : null;

  /// Servers in automatic playback and download order.
  List<Provider> get providers => [
        if (_shonen case final shonen?) shonen,
        ...riveProviders,
      ];
}
