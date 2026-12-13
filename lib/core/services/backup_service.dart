import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/link_model.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';

class BackupRestoreResult {
  final int titlesCount;
  final int episodesCount;
  final bool restoredAvatar;

  const BackupRestoreResult({
    required this.titlesCount,
    required this.episodesCount,
    required this.restoredAvatar,
  });
}

class BackupService {
  static const int _backupVersion = 1;
  static const Set<String> _excludedSettingsKeys = {
    'cachedHomeMoviesJson_v11',
    'profileAvatarPath',
  };

  final SettingsService _settingsService = getIt<SettingsService>();
  final WatchedService _watchedService = getIt<WatchedService>();

  Future<String> exportBackupJson() async {
    final settingsMap = <String, dynamic>{};
    for (final entry in _settingsService.box.toMap().entries) {
      final key = entry.key.toString();
      if (_excludedSettingsKeys.contains(key)) continue;
      settingsMap[key] = entry.value;
    }

    String? avatarBase64;
    String? avatarExt;
    final avatarPath = _settingsService.profileAvatarPath;
    if (avatarPath != null && avatarPath.isNotEmpty) {
      final file = File(avatarPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        avatarBase64 = base64Encode(bytes);
        final dot = avatarPath.lastIndexOf('.');
        if (dot != -1 && dot < avatarPath.length - 1) {
          avatarExt = avatarPath.substring(dot + 1).toLowerCase();
        }
      }
    }

    final watchedList = _watchedService.getAll().map(_encodeWatchedMovie).toList();

    final payload = <String, dynamic>{
      'app': 'PureVideo-Continued',
      'version': _backupVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'profile': {
        'name': _settingsService.profileName,
        'avatarExt': avatarExt,
        'avatarBase64': avatarBase64,
      },
      'settings': settingsMap,
      'watched': watchedList,
      'watchedDurations': _watchedService.exportDurations(),
      'continueHidden': _watchedService.exportHiddenContinue(),
    };

    return jsonEncode(payload);
  }

  Future<BackupRestoreResult> importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Nieprawidłowy plik kopii zapasowej.');
    }
    final data = Map<String, dynamic>.from(decoded);
    if (data['app'] != 'PureVideo-Continued' &&
        !data.containsKey('settings') &&
        !data.containsKey('watched')) {
      throw const FormatException('Ten plik nie jest kopią PureVideo.');
    }

    // 1. Restore settings (keep existing home cache intact)
    final cachedHome = _settingsService.box.get('cachedHomeMoviesJson_v11');
    final rawSettings = data['settings'];
    if (rawSettings is Map) {
      await _settingsService.box.clear();
      if (cachedHome != null) {
        await _settingsService.box.put('cachedHomeMoviesJson_v11', cachedHome);
      }
      for (final entry in rawSettings.entries) {
        final key = entry.key.toString();
        if (_excludedSettingsKeys.contains(key)) continue;
        await _settingsService.box.put(key, entry.value);
      }
    }

    // 2. Restore profile name & avatar image
    bool restoredAvatar = false;
    final rawProfile = data['profile'];
    if (rawProfile is Map) {
      final name = rawProfile['name']?.toString();
      if (name != null) {
        _settingsService.setProfileName(name);
      }
      final avatarBase64 = rawProfile['avatarBase64']?.toString();
      if (avatarBase64 != null && avatarBase64.isNotEmpty) {
        final bytes = base64Decode(avatarBase64);
        final docsDir = await getApplicationDocumentsDirectory();
        final rawExt = rawProfile['avatarExt']?.toString() ?? 'jpg';
        final safeExt =
            (rawExt.isNotEmpty && rawExt.length <= 5) ? rawExt : 'jpg';
        final targetPath =
            '${docsDir.path}/profile_avatar_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
        await File(targetPath).writeAsBytes(bytes, flush: true);
        await _settingsService.setProfileAvatarPath(targetPath);
        restoredAvatar = true;
      } else {
        await _settingsService.setProfileAvatarPath(null);
      }
    }

    // 3. Restore watched history, durations & continue-watching hidden flags
    final rawWatched = data['watched'];
    final watchedMovies = <WatchedMovieModel>[];
    int totalEpisodes = 0;
    if (rawWatched is List) {
      for (final item in rawWatched) {
        if (item is Map) {
          final parsed = _decodeWatchedMovie(Map<String, dynamic>.from(item));
          if (parsed != null) {
            watchedMovies.add(parsed);
            totalEpisodes += parsed.episodes?.length ?? 0;
          }
        }
      }
    }

    final durations = <String, int>{};
    final rawDurations = data['watchedDurations'];
    if (rawDurations is Map) {
      for (final entry in rawDurations.entries) {
        final val = int.tryParse(entry.value.toString());
        if (val != null) durations[entry.key.toString()] = val;
      }
    }

    final hiddenContinue = <String, bool>{};
    final rawHidden = data['continueHidden'];
    if (rawHidden is Map) {
      for (final entry in rawHidden.entries) {
        if (entry.value == true) {
          hiddenContinue[entry.key.toString()] = true;
        }
      }
    }

    await _watchedService.restoreFromBackup(
      watchedMovies: watchedMovies,
      durations: durations,
      hiddenContinue: hiddenContinue,
    );

    return BackupRestoreResult(
      titlesCount: watchedMovies.length,
      episodesCount: totalEpisodes,
      restoredAvatar: restoredAvatar,
    );
  }

  Map<String, dynamic> _encodeHostLink(HostLink link) => {
        'lang': link.lang,
        'quality': link.quality,
        'url': link.url,
        'sourceName': link.sourceName,
      };

  HostLink _decodeHostLink(Map<dynamic, dynamic> map) => HostLink(
        lang: map['lang']?.toString() ?? '',
        quality: map['quality']?.toString() ?? '',
        url: map['url']?.toString() ?? '',
        sourceName: map['sourceName']?.toString(),
      );

  Map<String, dynamic> _encodeEpisode(EpisodeModel ep) => {
        'url': ep.url,
        'number': ep.number,
        'title': ep.title,
        'videoUrls': ep.videoUrls?.map(_encodeHostLink).toList(),
      };

  EpisodeModel _decodeEpisode(Map<dynamic, dynamic> map) => EpisodeModel(
        url: map['url']?.toString() ?? '',
        number: int.tryParse(map['number']?.toString() ?? '') ?? 0,
        title: map['title']?.toString() ?? '',
        videoUrls: (map['videoUrls'] is List)
            ? (map['videoUrls'] as List)
                .whereType<Map>()
                .map(_decodeHostLink)
                .toList()
            : null,
        directUrls: null,
      );

  Map<String, dynamic> _encodeSeason(SeasonModel season) => {
        'number': season.number,
        'episodes': season.episodes.map(_encodeEpisode).toList(),
      };

  SeasonModel _decodeSeason(Map<dynamic, dynamic> map) => SeasonModel(
        number: int.tryParse(map['number']?.toString() ?? '') ?? 1,
        episodes: (map['episodes'] is List)
            ? (map['episodes'] as List)
                .whereType<Map>()
                .map(_decodeEpisode)
                .toList()
            : const [],
      );

  Map<String, dynamic> _encodeWatchedMovie(WatchedMovieModel w) {
    return {
      'watchedTime': w.watchedTime,
      'watchedAt': w.watchedAt.toIso8601String(),
      'services': w.movie.services
          .map((s) => {
                'service': s.service.name,
                'url': s.url,
                'title': s.title,
                'description': s.description,
                'imageUrl': s.imageUrl,
                'isSeries': s.isSeries,
                'videoUrls': s.videoUrls?.map(_encodeHostLink).toList(),
                'seasons': s.seasons?.map(_encodeSeason).toList(),
              })
          .toList(),
      'episodes': w.episodes
          ?.map((e) => {
                'season': _encodeSeason(e.season),
                'episode': _encodeEpisode(e.watchedEpisode.episode),
                'watchedTime': e.watchedEpisode.watchedTime,
                'watchedAt': e.watchedEpisode.watchedAt?.toIso8601String(),
              })
          .toList(),
    };
  }

  WatchedMovieModel? _decodeWatchedMovie(Map<String, dynamic> map) {
    final rawServices = map['services'];
    if (rawServices is! List) return null;

    final services = <ServiceMovieDetailsModel>[];
    for (final rawS in rawServices) {
      if (rawS is! Map) continue;
      final sName = rawS['service']?.toString() ?? '';
      final service = SupportedService.values.firstWhere(
        (e) => e.name == sName,
        orElse: () => SupportedService.obejrzyjto,
      );
      services.add(
        ServiceMovieDetailsModel(
          service: service,
          url: rawS['url']?.toString() ?? '',
          title: rawS['title']?.toString() ?? '',
          description: rawS['description']?.toString() ?? '',
          imageUrl: rawS['imageUrl']?.toString() ?? '',
          isSeries: rawS['isSeries'] == true,
          videoUrls: (rawS['videoUrls'] is List)
              ? (rawS['videoUrls'] as List)
                  .whereType<Map>()
                  .map(_decodeHostLink)
                  .toList()
              : null,
          seasons: (rawS['seasons'] is List)
              ? (rawS['seasons'] as List)
                  .whereType<Map>()
                  .map(_decodeSeason)
                  .toList()
              : null,
        ),
      );
    }

    if (services.isEmpty) return null;

    List<WatchedSeasonEpisode>? episodes;
    final rawEps = map['episodes'];
    if (rawEps is List) {
      episodes = <WatchedSeasonEpisode>[];
      for (final rawE in rawEps) {
        if (rawE is! Map) continue;
        final rawSeason = rawE['season'];
        final rawEpisode = rawE['episode'];
        if (rawSeason is! Map || rawEpisode is! Map) continue;
        episodes.add(
          WatchedSeasonEpisode(
            season: _decodeSeason(rawSeason),
            watchedEpisode: WatchedEpisodeModel(
              episode: _decodeEpisode(rawEpisode),
              watchedTime:
                  int.tryParse(rawE['watchedTime']?.toString() ?? '') ?? 0,
              watchedAt:
                  DateTime.tryParse(rawE['watchedAt']?.toString() ?? ''),
            ),
          ),
        );
      }
    }

    return WatchedMovieModel(
      movie: MovieDetailsModel(services: services),
      watchedTime: int.tryParse(map['watchedTime']?.toString() ?? '') ?? 0,
      watchedAt: DateTime.tryParse(map['watchedAt']?.toString() ?? '') ??
          DateTime.now(),
      episodes: episodes,
    );
  }
}
