import 'package:flutter/material.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/models/watched_model.dart';

class ProfileLibraryEntry {
  final MovieModel movie;
  final WatchedMediaType mediaType;
  final WatchStatus status;
  final double progress;
  final String? episodeOrTimeLabel;
  final DateTime updatedAt;

  const ProfileLibraryEntry({
    required this.movie,
    required this.mediaType,
    required this.status,
    required this.progress,
    required this.episodeOrTimeLabel,
    required this.updatedAt,
  });
}

bool sameProfileMovie(MovieModel a, MovieModel b) {
  final urlsA =
      a.services.map((s) => s.url.trim()).where((u) => u.isNotEmpty).toSet();
  final urlsB =
      b.services.map((s) => s.url.trim()).where((u) => u.isNotEmpty).toSet();
  if (urlsA.intersection(urlsB).isNotEmpty) return true;
  final titleA = a.title.toLowerCase().trim();
  final titleB = b.title.toLowerCase().trim();
  return titleA.isNotEmpty && titleA == titleB;
}

List<ProfileLibraryEntry> buildProfileLibrary({
  required List<WatchedMovieModel> allWatched,
  required SettingsService settingsService,
  required WatchedService watchedService,
}) {
  final entries = <ProfileLibraryEntry>[];

  for (final watched in allWatched) {
    final movie = watched.toMovieModel();
    final mediaType = WatchedService.classifyMediaType(watched.movie);
    final status =
        settingsService.getExplicitWatchStatus(movie) ?? WatchStatus.watching;
    final lastEp = watched.lastWatchedEpisode;
    final int watchedSec = lastEp != null
        ? lastEp.watchedEpisode.watchedTime
        : watched.watchedTime;
    final String label = lastEp != null
        ? 'S${lastEp.season.number}:E${lastEp.watchedEpisode.episode.number}'
        : '${(watchedSec ~/ 60) > 0 ? (watchedSec ~/ 60) : 1} min';
    entries.add(
      ProfileLibraryEntry(
        movie: movie,
        mediaType: mediaType,
        status: status,
        progress: watchedService.getProgress(watched),
        episodeOrTimeLabel: label,
        updatedAt: watched.watchedAt,
      ),
    );
  }

  for (final statusEntry in settingsService.getWatchStatusEntries()) {
    final alreadyIncluded =
        entries.any((e) => sameProfileMovie(e.movie, statusEntry.movie));
    if (alreadyIncluded) continue;
    entries.add(
      ProfileLibraryEntry(
        movie: statusEntry.movie,
        mediaType: WatchedService.classifyMovieModel(statusEntry.movie),
        status: statusEntry.status,
        progress: statusEntry.status == WatchStatus.completed ? 1.0 : 0.0,
        episodeOrTimeLabel: null,
        updatedAt: statusEntry.updatedAt,
      ),
    );
  }

  entries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  return entries;
}

Color watchStatusColor(WatchStatus status) => switch (status) {
      WatchStatus.watching => const Color(0xFF42A5F5),
      WatchStatus.completed => const Color(0xFF66BB6A),
      WatchStatus.onHold => const Color(0xFFFFCA28),
    };

class WatchStatusBadge extends StatelessWidget {
  final WatchStatus status;

  const WatchStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = watchStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(210),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withAlpha(150), width: 0.8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class WatchStatusFilterMenu extends StatelessWidget {
  final WatchStatus? selectedStatus;
  final ValueChanged<WatchStatus?> onSelected;

  const WatchStatusFilterMenu({
    super.key,
    required this.selectedStatus,
    required this.onSelected,
  });

  String get _currentLabel => selectedStatus?.label ?? 'Wszystkie';

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      color: const Color(0xFF1A1A22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (value) {
        final next = switch (value) {
          'watching' => WatchStatus.watching,
          'completed' => WatchStatus.completed,
          'onHold' => WatchStatus.onHold,
          _ => null,
        };
        onSelected(next);
      },
      itemBuilder: (_) => [
        _item('all', 'Wszystkie', selectedStatus == null),
        _item('watching', 'Oglądane', selectedStatus == WatchStatus.watching),
        _item('completed', 'Ukończone', selectedStatus == WatchStatus.completed),
        _item('onHold', 'Wstrzymane', selectedStatus == WatchStatus.onHold),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF18181E),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withAlpha(26)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _currentLabel,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Colors.white70,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _item(String value, String label, bool selected) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (selected)
            const Icon(Icons.check, color: Colors.white, size: 17),
        ],
      ),
    );
  }
}
