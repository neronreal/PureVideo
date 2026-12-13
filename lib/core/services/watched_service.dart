import 'dart:async';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/adapters.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';

enum WatchedMediaType { movie, series, anime }

class WatchedStats {
  final int movies;
  final int series;
  final int anime;
  final int episodes;

  const WatchedStats({
    required this.movies,
    required this.series,
    required this.anime,
    required this.episodes,
  });

  int get totalTitles => movies + series + anime;
}

class WatchHistoryEntry {
  final WatchedMovieModel watchedMovie;
  final WatchedSeasonEpisode? seasonEpisode;
  final DateTime watchedAt;
  final int watchedTime;
  final double progress;
  final WatchedMediaType mediaType;

  const WatchHistoryEntry({
    required this.watchedMovie,
    required this.seasonEpisode,
    required this.watchedAt,
    required this.watchedTime,
    required this.progress,
    required this.mediaType,
  });
}

class WatchedService {
  static const int maxHistoryEntries = 500;
  static const int minProgressSaveSeconds = 60;
  static const int minSessionPlaySeconds = 25;
  static const int minCleanupTestSeconds = 30;

  late final Box<WatchedMovieModel> box;
  Box<int>? _durationBox;
  Box<bool>? _hiddenContinueBox;
  final StreamController<List<WatchedMovieModel>> _watchedController =
      StreamController<List<WatchedMovieModel>>.broadcast();

  final Map<String, WatchedMovieModel> _urlCache = {};

  bool _initialized = false;
  List<WatchedMovieModel> _cachedList = [];

  Stream<List<WatchedMovieModel>> get watchedStream => _getInitializedStream();

  Stream<List<WatchedMovieModel>> _getInitializedStream() {
    if (_initialized) {
      return Stream<List<WatchedMovieModel>>.multi((controller) {
        controller.add(_cachedList);

        final subscription = _watchedController.stream.listen(
          (data) => controller.add(data),
          onError: (error) => controller.addError(error),
          onDone: () => controller.close(),
        );

        controller.onCancel = subscription.cancel;
      });
    }
    return _watchedController.stream;
  }

  Future<void> init() async {
    try {
      box = await Hive.openBox<WatchedMovieModel>('watched');
    } catch (e) {
      await Hive.deleteBoxFromDisk('watched');
      box = await Hive.openBox<WatchedMovieModel>('watched');
    }
    try {
      _durationBox = await Hive.openBox<int>('watched_durations');
    } catch (e) {
      try {
        await Hive.deleteBoxFromDisk('watched_durations');
        _durationBox = await Hive.openBox<int>('watched_durations');
      } catch (_) {}
    }
    try {
      _hiddenContinueBox = await Hive.openBox<bool>('continue_hidden');
    } catch (e) {
      try {
        await Hive.deleteBoxFromDisk('continue_hidden');
        _hiddenContinueBox = await Hive.openBox<bool>('continue_hidden');
      } catch (_) {}
    }
    await _cleanupInvalidEntries();
    _rebuildCache();
    _enforceHistoryLimit();
    _cachedList = getAll();
    _notifyListeners();
    _initialized = true;
  }

  Future<void> _cleanupInvalidEntries() async {
    try {
      final settings = getIt.isRegistered<SettingsService>()
          ? getIt<SettingsService>()
          : null;
      final keysToDelete = <dynamic>[];
      final entriesToUpdate = <dynamic, WatchedMovieModel>{};

      for (final entry in box.toMap().entries) {
        final w = entry.value;
        final validServices = w.movie.services
            .where((s) =>
                
                s.url.trim().isNotEmpty &&
                s.title.trim().isNotEmpty &&
                s.title.trim() != 'Brak tytułu' &&
                s.title.trim() != 'Brak danych')
            .toList();

        if (validServices.isEmpty) {
          keysToDelete.add(entry.key);
          continue;
        }

        final explicitStatus = settings?.getExplicitWatchStatus(
          _detailsToMovieModel(w.movie),
        );
        final keepShort = explicitStatus == WatchStatus.completed ||
            explicitStatus == WatchStatus.watching;

        var current = (validServices.length != w.movie.services.length ||
                w.movie.filmwebInfo != null ||
                w.movie.directUrls != null)
            ? w.copyWith(movie: _sanitizeMovie(w.movie))
            : w;
        var changed = !identical(current, w);

        if (!keepShort) {
          final eps = current.episodes;
          if (eps != null && eps.isNotEmpty) {
            final hasRealEp = eps.any(
              (se) => se.watchedEpisode.watchedTime >= minCleanupTestSeconds,
            );
            if (!hasRealEp) {
              keysToDelete.add(entry.key);
              continue;
            }
          } else if (current.watchedTime > 0 &&
              current.watchedTime < minCleanupTestSeconds) {
            keysToDelete.add(entry.key);
            continue;
          }
        }

        if (changed) {
          entriesToUpdate[entry.key] = current;
        }
      }

      for (final k in keysToDelete) {
        await box.delete(k);
      }
      for (final e in entriesToUpdate.entries) {
        await box.put(e.key, e.value);
      }
    } catch (e) {
      debugPrint('Error cleaning watched box: $e');
    }
  }

  MovieDetailsModel _sanitizeMovie(MovieDetailsModel movie) {
    final fallbackTitle = movie.filmwebInfo?.title.trim() ?? '';
    final fallbackPoster = movie.filmwebInfo?.posterUrl.trim() ?? '';

    final sanitizedServices = movie.services
        .where((s) =>
             s.url.trim().isNotEmpty)
        .map((s) {
          final cleanTitle =
              (s.title.trim().isEmpty || s.title.trim() == 'Brak tytułu') &&
                      fallbackTitle.isNotEmpty
                  ? fallbackTitle
                  : s.title.trim();
          final cleanImage =
              s.imageUrl.trim().isEmpty && fallbackPoster.isNotEmpty
                  ? fallbackPoster
                  : s.imageUrl.trim();
          final cleanSeasons = s.seasons
              ?.map((season) => SeasonModel(
                    number: season.number,
                    episodes: season.episodes
                        .map((ep) => EpisodeModel(
                              title: ep.title,
                              number: ep.number,
                              url: ep.url,
                              videoUrls: ep.videoUrls,
                              directUrls: null,
                            ))
                        .toList(),
                  ))
              .toList();
          return ServiceMovieDetailsModel(
            service: s.service,
            url: s.url.trim(),
            title: cleanTitle,
            description: s.description,
            imageUrl: cleanImage,
            isSeries: s.isSeries,
            videoUrls: s.videoUrls,
            seasons: cleanSeasons,
          );
        })
        .toList();

    return MovieDetailsModel(
      services: sanitizedServices,
      filmwebInfo: null,
      directUrls: null,
    );
  }

  void _rebuildCache() {
    _urlCache.clear();
    for (final watched in box.values) {
      for (final service in watched.movie.services) {
        _urlCache[service.url] = watched;
      }
    }
  }

  void _removeFromCache(MovieDetailsModel movie) {
    for (final service in movie.services) {
      _urlCache.remove(service.url);
    }
  }

  void _addToCache(WatchedMovieModel watched) {
    for (final service in watched.movie.services) {
      _urlCache[service.url] = watched;
    }
  }

  void _notifyListeners() {
    _cachedList = getAll();
    _watchedController.add(_cachedList);
  }

  void dispose() {
    _watchedController.close();
  }

  List<WatchedMovieModel> getAll() {
    return box.values
        .where((w) =>
            w.movie.services.isNotEmpty &&
            w.movie.services.first.url.trim().isNotEmpty &&
            w.movie.services.first.title.trim().isNotEmpty)
        .toList();
  }

  WatchedMovieModel? getByMovie(MovieDetailsModel movie) {
    final movieServiceUrls =
        movie.services.map((service) => service.url.trim()).toSet();

    for (final url in movieServiceUrls) {
      if (_urlCache.containsKey(url)) {
        return _urlCache[url];
      }
    }

    return box.values.firstWhereOrNull((boxElement) {
      final boxServiceUrls =
          boxElement.movie.services.map((service) => service.url.trim()).toSet();
      return movieServiceUrls.intersection(boxServiceUrls).isNotEmpty ||
          boxElement.movie.title.toLowerCase().trim() ==
              movie.title.toLowerCase().trim();
    });
  }

  dynamic getKeyByMovie(MovieDetailsModel movie) {
    final movieServiceUrls =
        movie.services.map((service) => service.url.trim()).toSet();
    for (final entry in box.toMap().entries) {
      final boxUrls = entry.value.movie.services
          .map((service) => service.url.trim())
          .toSet();
      if (movieServiceUrls.intersection(boxUrls).isNotEmpty ||
          entry.value.movie.title.toLowerCase().trim() ==
              movie.title.toLowerCase().trim()) {
        return entry.key;
      }
    }
    return null;
  }

  WatchedEpisodeModel? getByEpisode(
      MovieDetailsModel movie, EpisodeModel episode) {
    final watchedMovie = getByMovie(movie);
    return watchedMovie?.getEpisodeByUrl(episode.url);
  }

  Iterable<String> _continueKeysForMovie(MovieDetailsModel movie) sync* {
    for (final service in movie.services) {
      final url = service.url.trim();
      if (url.isNotEmpty) yield url;
    }
    final normalizedTitle = movie.title.toLowerCase().trim();
    if (normalizedTitle.isNotEmpty) {
      yield 'title:$normalizedTitle';
    }
  }

  bool isHiddenFromContinue(WatchedMovieModel watched) {
    final hiddenBox = _hiddenContinueBox;
    if (hiddenBox == null || hiddenBox.isEmpty) return false;
    for (final key in _continueKeysForMovie(watched.movie)) {
      if (hiddenBox.get(key) == true) {
        return true;
      }
    }
    return false;
  }

  List<WatchedMovieModel> getContinueWatching() {
    return getAll().where((w) => !isHiddenFromContinue(w)).toList();
  }

  void hideFromContinueWatching(MovieDetailsModel movie) {
    final hiddenBox = _hiddenContinueBox;
    if (hiddenBox == null) return;
    for (final key in _continueKeysForMovie(movie)) {
      hiddenBox.put(key, true);
    }
    _notifyListeners();
  }

  void _unhideFromContinueWatching(MovieDetailsModel movie) {
    final hiddenBox = _hiddenContinueBox;
    if (hiddenBox == null || hiddenBox.isEmpty) return;
    for (final key in _continueKeysForMovie(movie)) {
      if (hiddenBox.containsKey(key)) {
        hiddenBox.delete(key);
      }
    }
  }

  static WatchedMediaType classifyMediaType(MovieDetailsModel movie) {
    final isAnime = movie.services.any(
      (s) =>
          s.service == SupportedService.docchi ||
          s.url.toLowerCase().contains('/anime'),
    );
    if (isAnime) return WatchedMediaType.anime;
    if (movie.isSeries) return WatchedMediaType.series;
    final looksLikeSeries = movie.services.any((s) {
      final url = s.url.toLowerCase();
      return url.contains('/s/') ||
          url.contains('/serie/') ||
          url.contains('serial');
    });
    return looksLikeSeries ? WatchedMediaType.series : WatchedMediaType.movie;
  }

  static WatchedMediaType classifyMovieModel(MovieModel movie) {
    final isAnime = movie.services.any((s) {
      final cat = (s.category ?? '').toLowerCase();
      final url = s.url.toLowerCase();
      return s.service == SupportedService.docchi ||
          cat.contains('anime') ||
          url.contains('/anime');
    });
    if (isAnime) return WatchedMediaType.anime;
    final isSeries = movie.services.any((s) {
      final cat = (s.category ?? '').toLowerCase();
      final url = s.url.toLowerCase();
      return cat.contains('serial') ||
          url.contains('/s/') ||
          url.contains('/serie/') ||
          url.contains('serial');
    });
    return isSeries ? WatchedMediaType.series : WatchedMediaType.movie;
  }

  WatchedStats getStats([List<WatchedMovieModel>? source]) {
    final list = source ?? getAll();
    int movies = 0;
    int series = 0;
    int anime = 0;
    int episodes = 0;

    for (final item in list) {
      final type = classifyMediaType(item.movie);
      switch (type) {
        case WatchedMediaType.anime:
          anime++;
        case WatchedMediaType.series:
          series++;
        case WatchedMediaType.movie:
          movies++;
      }
      if (item.episodes != null && item.episodes!.isNotEmpty) {
        episodes += item.episodes!.length;
      }
    }

    return WatchedStats(
      movies: movies,
      series: series,
      anime: anime,
      episodes: episodes,
    );
  }

  int _getMovieDenom(MovieDetailsModel movie) {
    if (movie.services.isNotEmpty) {
      final saved = _durationBox?.get('m:${movie.services.first.url}');
      if (saved != null && saved > 0) return saved;
    }
    return 5700;
  }

  bool _isCompletedSeconds(int watchedSec, int denom) {
    if (watchedSec <= 0 || denom <= 0) return false;
    return watchedSec >= (denom * 0.85).round() || (denom - watchedSec) <= 120;
  }

  bool isEpisodeCompleted(MovieDetailsModel movie, WatchedSeasonEpisode se) {
    final denom = _getEpisodeDenom(movie, se.watchedEpisode.episode.url);
    return _isCompletedSeconds(se.watchedEpisode.watchedTime, denom);
  }

  bool isMovieCompleted(WatchedMovieModel watched) {
    if (watched.movie.isSeries ||
        (watched.episodes != null && watched.episodes!.isNotEmpty)) {
      return completedEpisodesCount(watched) > 0;
    }
    final denom = _getMovieDenom(watched.movie);
    return _isCompletedSeconds(watched.watchedTime, denom);
  }

  int completedEpisodesCount(WatchedMovieModel watched) {
    final eps = watched.episodes;
    if (eps == null || eps.isEmpty) return 0;
    return eps.where((se) => isEpisodeCompleted(watched.movie, se)).length;
  }

  bool hasAtLeastOneCompleted(WatchedMovieModel watched) {
    if (watched.movie.isSeries ||
        (watched.episodes != null && watched.episodes!.isNotEmpty)) {
      return completedEpisodesCount(watched) > 0;
    }
    return isMovieCompleted(watched);
  }

  static const int autoWatchingMinSeconds = 600;

  bool hasAutoWatchingStatus(WatchedMovieModel? watched) {
    if (watched == null) return false;
    if (hasAtLeastOneCompleted(watched)) return true;
    final eps = watched.episodes;
    if (eps != null && eps.isNotEmpty) {
      int totalSec = 0;
      for (final se in eps) {
        totalSec += se.watchedEpisode.watchedTime;
        if (totalSec >= autoWatchingMinSeconds) return true;
      }
      return false;
    }
    return watched.watchedTime >= autoWatchingMinSeconds;
  }

  List<WatchHistoryEntry> getWatchHistoryEntries(
      [List<WatchedMovieModel>? source]) {
    final list = source ?? getAll();
    final entries = <WatchHistoryEntry>[];

    for (final item in list) {
      final mediaType = classifyMediaType(item.movie);
      final eps = item.episodes;
      if (eps != null && eps.isNotEmpty) {
        for (final se in eps) {
          if (!isEpisodeCompleted(item.movie, se)) continue;
          final watchedSec = se.watchedEpisode.watchedTime;
          final denom =
              _getEpisodeDenom(item.movie, se.watchedEpisode.episode.url);
          final progress =
              watchedSec > 0 ? (watchedSec / denom).clamp(0.06, 0.99) : 0.0;
          entries.add(
            WatchHistoryEntry(
              watchedMovie: item,
              seasonEpisode: se,
              watchedAt: se.watchedEpisode.watchedAt ?? item.watchedAt,
              watchedTime: watchedSec,
              progress: progress,
              mediaType: mediaType,
            ),
          );
        }
      } else if (isMovieCompleted(item)) {
        entries.add(
          WatchHistoryEntry(
            watchedMovie: item,
            seasonEpisode: null,
            watchedAt: item.watchedAt,
            watchedTime: item.watchedTime,
            progress: getProgress(item),
            mediaType: mediaType,
          ),
        );
      }
    }

    entries.sort((a, b) {
      final dateCmp = b.watchedAt.compareTo(a.watchedAt);
      if (dateCmp != 0) return dateCmp;
      final seA = a.seasonEpisode;
      final seB = b.seasonEpisode;
      if (seA != null && seB != null) {
        final seasonCmp = seB.season.number.compareTo(seA.season.number);
        if (seasonCmp != 0) return seasonCmp;
        return seB.watchedEpisode.episode.number
            .compareTo(seA.watchedEpisode.episode.number);
      }
      return 0;
    });
    return entries;
  }

  void removeHistoryEntry(WatchHistoryEntry entry) {
    try {
      final se = entry.seasonEpisode;
      if (se == null) {
        removeMovie(entry.watchedMovie.movie);
        return;
      }

      final existingKey = getKeyByMovie(entry.watchedMovie.movie);
      if (existingKey == null) return;
      final existing = box.get(existingKey);
      if (existing == null) return;

      final remainingEpisodes = (existing.episodes ?? const <WatchedSeasonEpisode>[])
          .where((e) =>
              e.watchedEpisode.episode.url != se.watchedEpisode.episode.url)
          .toList();

      if (remainingEpisodes.isEmpty) {
        removeMovie(existing.movie);
        return;
      }

      remainingEpisodes.sort((a, b) {
        final aDate = a.watchedEpisode.watchedAt ?? existing.watchedAt;
        final bDate = b.watchedEpisode.watchedAt ?? existing.watchedAt;
        return bDate.compareTo(aDate);
      });

      final latest = remainingEpisodes.first;
      final updated = WatchedMovieModel(
        movie: existing.movie,
        watchedTime: latest.watchedEpisode.watchedTime,
        watchedAt: latest.watchedEpisode.watchedAt ?? existing.watchedAt,
        episodes: remainingEpisodes,
      );
      box.put(existingKey, updated);
      _addToCache(updated);
      _notifyListeners();
    } catch (e) {
      debugPrint('Error removing history entry: $e');
    }
  }

  int markAllAsWatched(MovieDetailsModel movie, {int? seasonNumber}) {
    try {
      final cleanMovie = _sanitizeMovie(movie);
      if (cleanMovie.services.isEmpty) return 0;

      final existing = getByMovie(cleanMovie);
      final now = DateTime.now();
      int markedCount = 0;

      if (cleanMovie.isSeries &&
          cleanMovie.seasons != null &&
          cleanMovie.seasons!.isNotEmpty) {
        final existingList = existing?.episodes ?? const <WatchedSeasonEpisode>[];
        final existingByUrl = <String, WatchedSeasonEpisode>{};
        for (final e in existingList) {
          existingByUrl[e.watchedEpisode.episode.url] = e;
        }

        final isAnime =
            cleanMovie.services.any((s) => s.service == SupportedService.docchi);
        final fallbackDur = isAnime ? 1440 : 2700;

        final allEpisodes = <WatchedSeasonEpisode>[
          if (seasonNumber != null)
            ...existingList.where((e) => e.season.number != seasonNumber),
        ];

        final targetSeasons = List<SeasonModel>.from(cleanMovie.seasons!)
          ..removeWhere(
              (s) => seasonNumber != null && s.number != seasonNumber)
          ..sort((a, b) => a.number.compareTo(b.number));

        int epOffset = 0;
        for (final season in targetSeasons) {
          final minimalSeason =
              SeasonModel(number: season.number, episodes: const []);
          final sortedEps = List<EpisodeModel>.from(season.episodes)
            ..sort((a, b) => a.number.compareTo(b.number));
          for (final ep in sortedEps) {
            markedCount++;
            final prev = existingByUrl[ep.url];
            if (prev != null && isEpisodeCompleted(cleanMovie, prev)) {
              allEpisodes.add(prev);
            } else {
              final cleanEp = EpisodeModel(
                title: ep.title,
                number: ep.number,
                url: ep.url,
                videoUrls: ep.videoUrls,
                directUrls: null,
              );
              final dur = _durationBox?.get('e:${cleanEp.url}') ?? fallbackDur;
              allEpisodes.add(
                WatchedSeasonEpisode(
                  season: minimalSeason,
                  watchedEpisode: WatchedEpisodeModel(
                    episode: cleanEp,
                    watchedTime: dur,
                    watchedAt: now.add(Duration(milliseconds: epOffset++)),
                  ),
                ),
              );
            }
          }
        }

        final lastTime = allEpisodes.isNotEmpty
            ? allEpisodes.last.watchedEpisode.watchedTime
            : fallbackDur;
        final watchedMovie = WatchedMovieModel(
          movie: cleanMovie,
          watchedTime: lastTime,
          watchedAt: now.add(Duration(milliseconds: epOffset)),
          episodes: allEpisodes,
        );
        final existingKey = getKeyByMovie(cleanMovie);
        if (existingKey != null) {
          box.put(existingKey, watchedMovie);
        } else {
          box.add(watchedMovie);
        }
        _unhideFromContinueWatching(cleanMovie);
        _addToCache(watchedMovie);
      } else {
        final dur = _durationBox?.get('m:${cleanMovie.services.first.url}') ??
            5700;
        final existingTime = existing?.watchedTime ?? 0;
        final time = existingTime >= (dur * 0.85).round() ? existingTime : dur;
        watchMovie(cleanMovie, time, notify: false);
      }

      if (getIt.isRegistered<SettingsService>()) {
        final settings = getIt<SettingsService>();
        settings.setWatchStatus(_detailsToMovieModel(cleanMovie), WatchStatus.completed);
      }

      _enforceHistoryLimit();
      _notifyListeners();
      return markedCount;
    } catch (e) {
      debugPrint('Error in markAllAsWatched: $e');
      return 0;
    }
  }

  Map<String, int> exportDurations() {
    final durBox = _durationBox;
    if (durBox == null) return const {};
    final out = <String, int>{};
    for (final entry in durBox.toMap().entries) {
      out[entry.key.toString()] = entry.value;
    }
    return out;
  }

  Map<String, bool> exportHiddenContinue() {
    final hiddenBox = _hiddenContinueBox;
    if (hiddenBox == null) return const {};
    final out = <String, bool>{};
    for (final entry in hiddenBox.toMap().entries) {
      if (entry.value == true) {
        out[entry.key.toString()] = true;
      }
    }
    return out;
  }

  Future<void> restoreFromBackup({
    required List<WatchedMovieModel> watchedMovies,
    required Map<String, int> durations,
    required Map<String, bool> hiddenContinue,
  }) async {
    await box.clear();
    for (final w in watchedMovies) {
      await box.add(w);
    }

    final durBox = _durationBox;
    if (durBox != null) {
      await durBox.clear();
      for (final entry in durations.entries) {
        await durBox.put(entry.key, entry.value);
      }
    }

    final hiddenBox = _hiddenContinueBox;
    if (hiddenBox != null) {
      await hiddenBox.clear();
      for (final entry in hiddenContinue.entries) {
        if (entry.value) {
          await hiddenBox.put(entry.key, true);
        }
      }
    }

    _rebuildCache();
    _enforceHistoryLimit();
    _notifyListeners();
  }

  void _enforceHistoryLimit() {
    try {
      final completedRefs = <_HistoryEntryRef>[];

      for (final mapEntry in box.toMap().entries) {
        final key = mapEntry.key;
        final w = mapEntry.value;
        if (w.movie.services.isEmpty ||
            w.movie.services.first.url.trim().isEmpty ||
            w.movie.services.first.title.trim().isEmpty) {
          continue;
        }
        final eps = w.episodes;
        if (eps != null && eps.isNotEmpty) {
          for (final se in eps) {
            if (!isEpisodeCompleted(w.movie, se)) continue;
            completedRefs.add(
              _HistoryEntryRef(
                key: key,
                watchedAt: se.watchedEpisode.watchedAt ?? w.watchedAt,
                se: se,
              ),
            );
          }
        } else if (isMovieCompleted(w)) {
          completedRefs.add(
            _HistoryEntryRef(
              key: key,
              watchedAt: w.watchedAt,
              se: null,
            ),
          );
        }
      }

      if (completedRefs.length <= maxHistoryEntries) return;

      completedRefs.sort((a, b) {
        final dateCmp = b.watchedAt.compareTo(a.watchedAt);
        if (dateCmp != 0) return dateCmp;
        final seA = a.se;
        final seB = b.se;
        if (seA != null && seB != null) {
          final seasonCmp = seB.season.number.compareTo(seA.season.number);
          if (seasonCmp != 0) return seasonCmp;
          return seB.watchedEpisode.episode.number
              .compareTo(seA.watchedEpisode.episode.number);
        }
        return 0;
      });

      final keysToDelete = <dynamic>{};
      final epsToDropByKey = <dynamic, Set<WatchedSeasonEpisode>>{};

      for (final ref in completedRefs.skip(maxHistoryEntries)) {
        if (ref.se == null) {
          keysToDelete.add(ref.key);
        } else {
          epsToDropByKey
              .putIfAbsent(ref.key, () => Set<WatchedSeasonEpisode>.identity())
              .add(ref.se!);
        }
      }

      for (final key in keysToDelete) {
        final oldMovie = box.get(key);
        if (oldMovie != null) _removeFromCache(oldMovie.movie);
        box.delete(key);
      }

      for (final entry in epsToDropByKey.entries) {
        if (keysToDelete.contains(entry.key)) continue;
        final existing = box.get(entry.key);
        if (existing == null) continue;
        final remaining = (existing.episodes ?? const <WatchedSeasonEpisode>[])
            .where((e) => !entry.value.contains(e))
            .toList();
        if (remaining.isEmpty) {
          _removeFromCache(existing.movie);
          box.delete(entry.key);
        } else {
          remaining.sort((a, b) {
            final aDate = a.watchedEpisode.watchedAt ?? existing.watchedAt;
            final bDate = b.watchedEpisode.watchedAt ?? existing.watchedAt;
            return bDate.compareTo(aDate);
          });
          final latest = remaining.first;
          final updated = WatchedMovieModel(
            movie: existing.movie,
            watchedTime: latest.watchedEpisode.watchedTime,
            watchedAt: latest.watchedEpisode.watchedAt ?? existing.watchedAt,
            episodes: remaining,
          );
          box.put(entry.key, updated);
          _addToCache(updated);
        }
      }
    } catch (e) {
      debugPrint('Error enforcing history limit: $e');
    }
  }

  void clearAllHistory() {
    try {
      box.clear();
      _urlCache.clear();
      _hiddenContinueBox?.clear();
      _notifyListeners();
    } catch (e) {
      debugPrint('Error clearing watched history: $e');
    }
  }

  void removeMovie(MovieDetailsModel movie) {
    try {
      final existingKey = getKeyByMovie(movie);
      if (existingKey != null) {
        final oldMovie = box.get(existingKey);
        if (oldMovie != null) {
          _removeFromCache(oldMovie.movie);
        }
        box.delete(existingKey);
        _unhideFromContinueWatching(movie);
        _notifyListeners();
      }
    } catch (e) {
      debugPrint('Error removing watched movie: $e');
    }
  }

  MovieModel _detailsToMovieModel(MovieDetailsModel movie) {
    return MovieModel(
      services: movie.services
          .map((s) => ServiceMovieModel(
                service: s.service,
                url: s.url,
                title: s.title,
                imageUrl: s.imageUrl,
                category: s.service == SupportedService.docchi
                    ? (s.isSeries ? 'Anime|Seriale' : 'Anime')
                    : (s.isSeries ? 'Seriale' : null),
              ))
          .toList(),
    );
  }

  bool shouldPersistProgress(
    MovieDetailsModel movie,
    int seconds, {
    EpisodeModel? episode,
    int sessionPlaySeconds = minSessionPlaySeconds,
  }) {
    if (seconds <= 0) return false;
    final existing = getByMovie(movie);
    final inContinueWatching =
        existing != null && !isHiddenFromContinue(existing);

    bool isWatchingOrCompleted = false;
    if (getIt.isRegistered<SettingsService>()) {
      final settings = getIt<SettingsService>();
      final asMovie = _detailsToMovieModel(movie);
      final explicit = settings.getExplicitWatchStatus(asMovie);
      isWatchingOrCompleted = explicit == WatchStatus.watching ||
          explicit == WatchStatus.completed ||
          (!settings.isWatchStatusCleared(asMovie) &&
              hasAutoWatchingStatus(existing));
    }

    if (!isWatchingOrCompleted && !inContinueWatching) {
      return seconds >= minProgressSaveSeconds &&
          sessionPlaySeconds >= minSessionPlaySeconds;
    }

    final prevSavedSec = episode != null
        ? (existing?.getEpisodeByUrl(episode.url)?.watchedTime ?? 0)
        : (existing?.watchedTime ?? 0);
    if (prevSavedSec < minProgressSaveSeconds &&
        seconds < minProgressSaveSeconds) {
      return false;
    }
    return true;
  }

  void _resumeStatusIfOnHold(WatchedMovieModel watchedMovie) {
    if (!getIt.isRegistered<SettingsService>()) return;
    final settings = getIt<SettingsService>();
    final asMovie = watchedMovie.toMovieModel();
    if (settings.getExplicitWatchStatus(asMovie) == WatchStatus.onHold) {
      settings.setWatchStatus(asMovie, WatchStatus.watching);
    }
  }

  int _getEpisodeDenom(MovieDetailsModel movie, String episodeUrl) {
    final saved = _durationBox?.get('e:$episodeUrl');
    if (saved != null && saved > 0) return saved;
    final isAnime =
        movie.services.any((s) => s.service == SupportedService.docchi);
    return isAnime ? 1440 : 2700;
  }

  int getProgressDenom(MovieDetailsModel movie, WatchedMovieModel? watched) {
    final lastEp = watched?.lastWatchedEpisode;
    final durKey = lastEp != null
        ? 'e:${lastEp.watchedEpisode.episode.url}'
        : (movie.services.isNotEmpty ? 'm:${movie.services.first.url}' : null);
    if (durKey != null) {
      final saved = _durationBox?.get(durKey);
      if (saved != null && saved > 0) return saved;
    }
    if (movie.isSeries) {
      final isAnime =
          movie.services.any((s) => s.service == SupportedService.docchi);
      return isAnime ? 1440 : 2700;
    }
    return 5700;
  }

  double getProgress(
    WatchedMovieModel watched, {
    double minClamp = 0.06,
    double maxClamp = 0.99,
  }) {
    final lastEp = watched.lastWatchedEpisode;
    final int watchedSec =
        lastEp != null ? lastEp.watchedEpisode.watchedTime : watched.watchedTime;
    if (watchedSec <= 0) return 0.0;
    final int denom = getProgressDenom(watched.movie, watched);
    return (watchedSec / denom).clamp(minClamp, maxClamp);
  }

  /// Resolves which season/episode to resume on Continue Watching and details CTA.
  /// When the latest episode is already completed (e.g. credits), advances to the next one.
  ({int seasonNumber, int episodeNumber, double progress})? getResumeTarget(
    WatchedMovieModel? watched, {
    List<SeasonModel>? seasonsOverride,
    double minClamp = 0.06,
    double maxClamp = 0.99,
  }) {
    if (watched == null) return null;
    final lastEp = watched.lastWatchedEpisode;
    if (lastEp == null) return null;

    if (!isEpisodeCompleted(watched.movie, lastEp)) {
      return (
        seasonNumber: lastEp.season.number,
        episodeNumber: lastEp.watchedEpisode.episode.number,
        progress: getProgress(watched, minClamp: minClamp, maxClamp: maxClamp),
      );
    }

    final seasons = seasonsOverride ?? watched.movie.seasons;
    if (seasons != null && seasons.isNotEmpty) {
      final sIdx =
          seasons.indexWhere((s) => s.number == lastEp.season.number);
      if (sIdx >= 0) {
        final season = seasons[sIdx];
        final epIdx = season.episodes.indexWhere((e) =>
            e.number == lastEp.watchedEpisode.episode.number ||
            e.url == lastEp.watchedEpisode.episode.url);
        int? nextSeasonNum;
        EpisodeModel? nextEp;
        if (epIdx >= 0 && epIdx + 1 < season.episodes.length) {
          nextSeasonNum = season.number;
          nextEp = season.episodes[epIdx + 1];
        } else if (sIdx + 1 < seasons.length &&
            seasons[sIdx + 1].episodes.isNotEmpty) {
          nextSeasonNum = seasons[sIdx + 1].number;
          nextEp = seasons[sIdx + 1].episodes.first;
        }
        if (nextSeasonNum != null && nextEp != null) {
          final existingNext = watched.getEpisodeByUrl(nextEp.url);
          final nextSec = existingNext?.watchedTime ?? 0;
          final nextProg = nextSec > 0
              ? (nextSec / _getEpisodeDenom(watched.movie, nextEp.url))
                  .clamp(minClamp, maxClamp)
              : 0.0;
          return (
            seasonNumber: nextSeasonNum,
            episodeNumber: nextEp.number,
            progress: nextProg,
          );
        }
      }
    }

    return (
      seasonNumber: lastEp.season.number,
      episodeNumber: lastEp.watchedEpisode.episode.number,
      progress: getProgress(watched, minClamp: minClamp, maxClamp: maxClamp),
    );
  }

  void watchMovie(
    MovieDetailsModel movie,
    int watchedTime, {
    int? totalDuration,
    bool notify = true,
  }) {
    try {
      final cleanMovie = _sanitizeMovie(movie);
      if (cleanMovie.services.isEmpty) return;

      final existing = getByMovie(cleanMovie);
      if (watchedTime <= 0) return;
      final effectiveTime = watchedTime;

      if (totalDuration != null && totalDuration > 0) {
        _durationBox?.put('m:${cleanMovie.services.first.url}', totalDuration);
      }

      final watchedMovie = WatchedMovieModel(
        movie: cleanMovie,
        watchedTime: effectiveTime,
        watchedAt: DateTime.now(),
        episodes: existing?.episodes != null
            ? List<WatchedSeasonEpisode>.from(existing!.episodes!)
            : null,
      );
      final existingKey = getKeyByMovie(cleanMovie);
      if (existingKey != null) {
        box.put(existingKey, watchedMovie);
      } else {
        box.add(watchedMovie);
      }
      _unhideFromContinueWatching(cleanMovie);
      _resumeStatusIfOnHold(watchedMovie);
      _addToCache(watchedMovie);
      _enforceHistoryLimit();
      if (notify) _notifyListeners();
    } catch (e) {
      debugPrint('Error in watchMovie: $e');
    }
  }

  void watchEpisode(
    MovieDetailsModel movie,
    SeasonModel season,
    EpisodeModel episode,
    int watchedTime, {
    int? totalDuration,
    bool preserveZero = false,
    DateTime? watchedAtOverride,
    bool notify = true,
  }) {
    try {
      final cleanMovie = _sanitizeMovie(movie);
      if (cleanMovie.services.isEmpty) return;

      final cleanEpisode = EpisodeModel(
        title: episode.title,
        number: episode.number,
        url: episode.url,
        videoUrls: episode.videoUrls,
        directUrls: null,
      );
      if (totalDuration != null && totalDuration > 0) {
        _durationBox?.put('e:${cleanEpisode.url}', totalDuration);
      }
      final cleanSeason = SeasonModel(
        number: season.number,
        episodes: const [],
      );

      final existing = getByMovie(cleanMovie);
      final prevEp = existing?.getEpisodeByUrl(cleanEpisode.url);
      final int effectiveTime;
      if (watchedTime > 0) {
        effectiveTime = watchedTime;
      } else if (preserveZero) {
        effectiveTime = (prevEp != null && prevEp.watchedTime > 0)
            ? prevEp.watchedTime
            : 0;
      } else {
        return;
      }

      final existingEpisodes = <WatchedSeasonEpisode>[
        ...(existing?.episodes ?? const <WatchedSeasonEpisode>[]),
      ]..removeWhere((e) =>
          e.watchedEpisode.episode.url == cleanEpisode.url ||
          (e.season.number == cleanSeason.number &&
              e.watchedEpisode.episode.number == cleanEpisode.number));

      final savedAt = watchedAtOverride ?? DateTime.now();
      final watchedEpisode = WatchedEpisodeModel(
        episode: cleanEpisode,
        watchedTime: effectiveTime,
        watchedAt: savedAt,
      );

      existingEpisodes.add(
        WatchedSeasonEpisode(
          season: cleanSeason,
          watchedEpisode: watchedEpisode,
        ),
      );

      final watchedMovie = WatchedMovieModel(
        movie: cleanMovie,
        watchedTime: effectiveTime,
        watchedAt: savedAt,
        episodes: existingEpisodes,
      );

      final existingKey = getKeyByMovie(cleanMovie);
      if (existingKey != null) {
        box.put(existingKey, watchedMovie);
      } else {
        box.add(watchedMovie);
      }
      _unhideFromContinueWatching(cleanMovie);
      _resumeStatusIfOnHold(watchedMovie);
      _addToCache(watchedMovie);
      _enforceHistoryLimit();
      if (notify) _notifyListeners();
    } catch (e) {
      debugPrint('Error in watchEpisode: $e');
    }
  }
}

class _HistoryEntryRef {
  final dynamic key;
  final DateTime watchedAt;
  final WatchedSeasonEpisode? se;

  const _HistoryEntryRef({
    required this.key,
    required this.watchedAt,
    required this.se,
  });
}
