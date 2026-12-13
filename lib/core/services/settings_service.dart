import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/adapters.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/repositories/video_source_repository.dart';

enum WatchStatus { watching, completed, onHold }

extension WatchStatusExtension on WatchStatus {
  String get label => switch (this) {
        WatchStatus.watching => 'Oglądane',
        WatchStatus.completed => 'Ukończone',
        WatchStatus.onHold => 'Wstrzymane',
      };
}

class WatchStatusEntry {
  final MovieModel movie;
  final WatchStatus status;
  final DateTime updatedAt;

  const WatchStatusEntry({
    required this.movie,
    required this.status,
    required this.updatedAt,
  });
}

class SettingsService {
  static const String _isDeveloperModeKey = 'isDeveloperMode';
  static const String _isDebugVisibleKey = 'isDebugVisible';
  static const String _isDarkModeKey = 'isDarkMode';
  static const String _isSystemBrightnessKey = 'isSystemBrightness';
  static const String _myListKey = 'myListJson';
  static const String _favoritesKey = 'favoritesJson';
  static const String _watchStatusesKey = 'watchStatusesJson';
  static const String _clearedWatchStatusesKey = 'clearedWatchStatusesJson';
  static const String _cachedHomeMoviesKey = 'cachedHomeMoviesJson_v11';
  static const String _extraSourcesEnabledKey = 'extraSourcesEnabled';
  static const String _remoteSourcesKey = 'remoteExtraSourcesJson';
  static const String _localSourcesKey = 'localExtraSourcesJson';
  static const String _remoteMediaKey = 'remoteExtraMediaJson';
  static const String _localMediaKey = 'localExtraMediaJson';
  static const String _extraSourcesVersionKey = 'extraSourcesVersion';
  static const String _linklessUrlsKey = 'linklessUrlsJson_v1';
  static const String _verifiedUrlsKey = 'verifiedUrlsJson_v1';
  static const String _uiStyleKey = 'uiStyle'; // 'netflix' or 'original'
  static const String _appIconKey = 'appIcon'; // 'default' or 'netflix'
  static const String _showPlayerSideSlidersKey = 'showPlayerSideSliders';
  static const String _showPlayerSeekButtonsKey = 'showPlayerSeekButtons';
  static const String _showNextEpisodeButtonKey = 'showNextEpisodeButton';
  static const String _showLowQualitySourcesKey = 'showLowQualitySources';
  static const String _profileNameKey = 'profileName';
  static const String _profileAvatarPathKey = 'profileAvatarPath';

  static const MethodChannel _iconChannel = MethodChannel('purevideo/app_icon');

  late final Box box;

  Future<void> init() async {
    try {
      box = await Hive.openBox('settings');
    } catch (e) {
      await Hive.deleteBoxFromDisk('settings');
      box = await Hive.openBox('settings');
    }
    try {
      await box.delete(_linklessUrlsKey);
      await box.delete(_verifiedUrlsKey);
    } catch (_) {}
  }

  bool isUrlLinkless(String url) => false;

  bool isUrlVerified(String url) => true;

  void markUrlVerified(String url) {}

  void markUrlLinkless(String url) {}

  List<MovieModel> getCachedHomeMovies() {
    try {
      final raw = box.get(_cachedHomeMoviesKey) as String?;
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List;
      return list
          .map((item) {
            final services = ((item['services'] as List?) ?? [])
                .map((s) {
                  final sName = s['service']?.toString() ?? '';

                  final url = s['url']?.toString().trim() ?? '';
                  final title = s['title']?.toString().trim() ?? '';
                  final imageUrl = s['imageUrl']?.toString().trim() ?? '';
                  if (sName == 'filman' ||
                      (sName == 'bajeczki' && url.startsWith('/bajeczki/')) ||
                      url.isEmpty ||
                      title.isEmpty ||
                      title == 'Brak danych') {
                    return null;
                  }
                  return ServiceMovieModel(
                    service: SupportedService.values.firstWhere(
                      (e) => e.name == sName,
                      orElse: () => SupportedService.obejrzyjto,
                    ),
                    url: url,
                    title: title,
                    imageUrl: imageUrl,
                    category: s['category']?.toString(),
                  );
                })
                .whereType<ServiceMovieModel>()
                .toList();
            return services.isEmpty ? null : MovieModel(services: services);
          })
          .whereType<MovieModel>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  void setCachedHomeMovies(List<MovieModel> movies) {
    try {
      final encoded = jsonEncode(movies.take(180)
          .map((m) => {
                'services': m.services
                    
                    .map((s) => {
                          'service': s.service.name,
                          'url': s.url,
                          'title': s.title,
                          'imageUrl': s.imageUrl,
                          'category': s.category,
                        })
                    .toList(),
              })
          .where((m) => (m['services'] as List).isNotEmpty)
          .toList());
      box.put(_cachedHomeMoviesKey, encoded);
    } catch (_) {}
  }

  String get uiStyle => 'netflix';

  bool get isNetflixStyle => true;

  void setUiStyle(String style) {
    box.put(_uiStyleKey, 'netflix');
  }

  String get appIcon {
    final val = (box.get(_appIconKey) as String?) ?? 'default';
    if (val != 'default' && val != 'netflix') return 'default';
    return val;
  }

  Future<void> setAppIcon(String iconKey) async {
    final normalized = (iconKey == 'netflix') ? 'netflix' : 'default';
    await box.put(_appIconKey, normalized);
    try {
      await _iconChannel.invokeMethod('setIcon', {'icon': normalized});
    } catch (e) {
      debugPrint('Failed to change launcher icon: $e');
    }
  }

  MovieModel? _decodeMovieMap(Map<dynamic, dynamic> item) {
    final services = ((item['services'] as List?) ?? [])
        .map((s) {
          final sName = s['service']?.toString() ?? '';
          final url = s['url']?.toString() ?? '';
          if (sName == 'filman' ||
              (sName == 'bajeczki' && url.startsWith('/bajeczki/'))) {
            return null;
          }

          return ServiceMovieModel(
            service: SupportedService.values.firstWhere(
              (e) => e.name == sName,
              orElse: () => SupportedService.obejrzyjto,
            ),
            url: url,
            title: s['title']?.toString() ?? '',
            imageUrl: s['imageUrl']?.toString() ?? '',
            category: s['category']?.toString(),
          );
        })
        .whereType<ServiceMovieModel>()
        .toList();
    return services.isEmpty ? null : MovieModel(services: services);
  }

  Map<String, dynamic> _encodeMovieMap(MovieModel m) => {
        'services': m.services
            .map((s) => {
                  'service': s.service.name,
                  'url': s.url,
                  'title': s.title,
                  'imageUrl': s.imageUrl,
                  'category': s.category,
                })
            .toList(),
      };

  bool _sameMovie(MovieModel a, MovieModel b) {
    final urlsA = a.services.map((s) => s.url.trim()).where((u) => u.isNotEmpty).toSet();
    final urlsB = b.services.map((s) => s.url.trim()).where((u) => u.isNotEmpty).toSet();
    if (urlsA.intersection(urlsB).isNotEmpty) return true;
    final titleA = a.title.toLowerCase().trim();
    final titleB = b.title.toLowerCase().trim();
    return titleA.isNotEmpty && titleA == titleB;
  }

  List<MovieModel> _getMovieList(String key) {
    try {
      final raw = box.get(key) as String?;
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map(_decodeMovieMap)
          .whereType<MovieModel>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  bool _isInMovieList(String key, MovieModel movie) {
    return _getMovieList(key).any((m) => _sameMovie(m, movie));
  }

  void _toggleMovieInList(String key, MovieModel movie) {
    final current = _getMovieList(key);
    final idx = current.indexWhere((m) => _sameMovie(m, movie));
    if (idx != -1) {
      current.removeAt(idx);
    } else {
      current.insert(0, movie);
    }
    box.put(key, jsonEncode(current.map(_encodeMovieMap).toList()));
  }

  List<MovieModel> getMyList() => _getMovieList(_myListKey);

  bool isInMyList(MovieModel movie) => _isInMovieList(_myListKey, movie);

  void toggleMyList(MovieModel movie) => _toggleMovieInList(_myListKey, movie);

  List<MovieModel> getFavorites() => _getMovieList(_favoritesKey);

  bool isFavorite(MovieModel movie) => _isInMovieList(_favoritesKey, movie);

  void toggleFavorite(MovieModel movie) =>
      _toggleMovieInList(_favoritesKey, movie);

  List<WatchStatusEntry> getWatchStatusEntries() {
    try {
      final raw = box.get(_watchStatusesKey) as String?;
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List;
      final entries = <WatchStatusEntry>[];
      for (final item in list) {
        if (item is! Map) continue;
        final movieMap = item['movie'];
        if (movieMap is! Map) continue;
        final movie = _decodeMovieMap(movieMap);
        if (movie == null) continue;
        final statusName = item['status']?.toString();
        final status = WatchStatus.values.firstWhere(
          (e) => e.name == statusName,
          orElse: () => WatchStatus.watching,
        );
        final updatedAt =
            DateTime.tryParse(item['updatedAt']?.toString() ?? '') ??
                DateTime.now();
        entries.add(WatchStatusEntry(
          movie: movie,
          status: status,
          updatedAt: updatedAt,
        ));
      }
      return entries;
    } catch (_) {
      return const [];
    }
  }

  WatchStatus? getExplicitWatchStatus(MovieModel movie) {
    for (final entry in getWatchStatusEntries()) {
      if (_sameMovie(entry.movie, movie)) {
        return entry.status;
      }
    }
    return null;
  }

  Set<String> _getClearedWatchStatusKeys() {
    try {
      final raw = box.get(_clearedWatchStatusesKey) as String?;
      if (raw == null || raw.isEmpty) return <String>{};
      return (jsonDecode(raw) as List)
          .map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Iterable<String> _movieStatusKeys(MovieModel movie) sync* {
    for (final s in movie.services) {
      final url = s.url.trim();
      if (url.isNotEmpty) yield url;
    }
    final title = movie.title.toLowerCase().trim();
    if (title.isNotEmpty) yield 'title:$title';
  }

  bool isWatchStatusCleared(MovieModel movie) {
    final cleared = _getClearedWatchStatusKeys();
    if (cleared.isEmpty) return false;
    for (final k in _movieStatusKeys(movie)) {
      if (cleared.contains(k)) return true;
    }
    return false;
  }

  void setWatchStatus(MovieModel movie, WatchStatus? status) {
    final current = getWatchStatusEntries().toList()
      ..removeWhere((e) => _sameMovie(e.movie, movie));
    final cleared = _getClearedWatchStatusKeys();
    if (status != null) {
      current.insert(
        0,
        WatchStatusEntry(
          movie: movie,
          status: status,
          updatedAt: DateTime.now(),
        ),
      );
      for (final k in _movieStatusKeys(movie)) {
        cleared.remove(k);
      }
    } else {
      for (final k in _movieStatusKeys(movie)) {
        cleared.add(k);
      }
    }
    box.put(_clearedWatchStatusesKey, jsonEncode(cleared.toList()));
    final encoded = jsonEncode(current
        .map((e) => {
              'status': e.status.name,
              'updatedAt': e.updatedAt.toIso8601String(),
              'movie': _encodeMovieMap(e.movie),
            })
        .toList());
    box.put(_watchStatusesKey, encoded);
  }


  bool get extraSourcesEnabled =>
      bool.parse(box.get(_extraSourcesEnabledKey) ?? 'false');

  void setExtraSourcesEnabled(bool value) {
    box.put(_extraSourcesEnabledKey, value.toString());
  }

  bool isBuiltinExtraEnabled(SupportedService service) {
    if (!service.isExtraSource || service == SupportedService.custom) return true;
    return bool.parse(box.get('extraBuiltin_${service.name}') ?? 'true');
  }

  void setBuiltinExtraEnabled(SupportedService service, bool value) {
    box.put('extraBuiltin_${service.name}', value.toString());
  }

  bool isServiceEnabled(SupportedService service) {
    if (!service.isExtraSource) return true;
    if (!extraSourcesEnabled) return false;
    if (service == SupportedService.custom) return true;
    return isBuiltinExtraEnabled(service);
  }

  void bumpExtraSourcesVersion() {
    final cur = (box.get(_extraSourcesVersionKey) as int?) ?? 0;
    box.put(_extraSourcesVersionKey, cur + 1);
  }

  List<Map<String, dynamic>> getRemoteSourcesMaps() {
    try {
      final raw = box.get(_remoteSourcesKey) as String?;
      if (raw == null || raw.isEmpty) return const [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setRemoteSourcesMaps(List<Map<String, dynamic>> list) {
    box.put(_remoteSourcesKey, jsonEncode(list));
  }

  List<Map<String, dynamic>> getLocalSourcesMaps() {
    try {
      final raw = box.get(_localSourcesKey) as String?;
      if (raw == null || raw.isEmpty) return const [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setLocalSourcesMaps(List<Map<String, dynamic>> list) {
    box.put(_localSourcesKey, jsonEncode(list));
  }

  List<Map<String, dynamic>> getRemoteMediaMaps() {
    try {
      final raw = box.get(_remoteMediaKey) as String?;
      if (raw == null || raw.isEmpty) return const [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setRemoteMediaMaps(List<Map<String, dynamic>> list) {
    box.put(_remoteMediaKey, jsonEncode(list));
  }

  List<Map<String, dynamic>> getLocalMediaMaps() {
    try {
      final raw = box.get(_localMediaKey) as String?;
      if (raw == null || raw.isEmpty) return const [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void setLocalMediaMaps(List<Map<String, dynamic>> list) {
    box.put(_localMediaKey, jsonEncode(list));
  }

  bool get isDeveloperMode =>
      bool.parse(box.get(_isDeveloperModeKey) ?? 'false');

  void setDeveloperMode(bool value) {
    box.put(_isDeveloperModeKey, value.toString());
  }

  bool get isDebugVisible => bool.parse(box.get(_isDebugVisibleKey) ?? 'false');

  void setDebugVisible(bool value) {
    box.put(_isDebugVisibleKey, value.toString());
  }

  bool get isDarkMode => bool.parse(box.get(_isDarkModeKey) ?? 'true');

  void setDarkMode(bool value) {
    box.put(_isDarkModeKey, value.toString());
  }

  bool get isSystemBrightness =>
      bool.parse(box.get(_isSystemBrightnessKey) ?? 'false');

  void setSystemBrightness(bool value) {
    box.put(_isSystemBrightnessKey, value.toString());
  }

  bool get showPlayerSideSliders =>
      (box.get(_showPlayerSideSlidersKey) as String?) == 'true';

  void setShowPlayerSideSliders(bool value) {
    box.put(_showPlayerSideSlidersKey, value.toString());
  }

  bool get showPlayerSeekButtons =>
      (box.get(_showPlayerSeekButtonsKey) as String?) != 'false';

  void setShowPlayerSeekButtons(bool value) {
    box.put(_showPlayerSeekButtonsKey, value.toString());
  }

  bool get showNextEpisodeButton =>
      (box.get(_showNextEpisodeButtonKey) as String?) != 'false';

  void setShowNextEpisodeButton(bool value) {
    box.put(_showNextEpisodeButtonKey, value.toString());
  }

  bool get showLowQualitySources =>
      (box.get(_showLowQualitySourcesKey) as String?) == 'true';

  void setShowLowQualitySources(bool value) {
    box.put(_showLowQualitySourcesKey, value.toString());
  }

  List<VideoSource> filterSourcesByQuality(List<VideoSource> sources) {
    if (showLowQualitySources || sources.isEmpty) return sources;
    final filtered = sources.where((s) => !s.isLowQuality).toList();
    return filtered.isNotEmpty ? filtered : sources;
  }

  String get profileName {
    final raw = (box.get(_profileNameKey) as String?)?.trim();
    if (raw == null || raw.isEmpty) return 'Mój profil';
    return raw;
  }

  void setProfileName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      box.delete(_profileNameKey);
    } else {
      box.put(_profileNameKey, trimmed);
    }
  }

  String? get profileAvatarPath {
    final raw = (box.get(_profileAvatarPathKey) as String?)?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  Future<void> setProfileAvatarPath(String? path) async {
    final previous = profileAvatarPath;
    if (path == null || path.trim().isEmpty) {
      await box.delete(_profileAvatarPathKey);
    } else {
      await box.put(_profileAvatarPathKey, path.trim());
    }
    if (previous != null && previous != path) {
      try {
        final prevFile = File(previous);
        if (await prevFile.exists()) {
          await prevFile.delete();
        }
      } catch (_) {}
    }
  }

  ThemeMode get theme {
    if (isNetflixStyle) {
      return ThemeMode.dark;
    }
    if (isSystemBrightness) {
      return ThemeMode.system;
    } else if (isDarkMode) {
      return ThemeMode.dark;
    } else {
      return ThemeMode.light;
    }
  }
}
