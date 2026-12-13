import 'package:flutter/material.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/models/watched_model.dart';

class ProfileLibraryEntry {
  final MovieModel movie;
  final WatchedMediaType mediaType;
  final WatchStatus status;
  final DateTime updatedAt;

  const ProfileLibraryEntry({
    required this.movie,
    required this.mediaType,
    required this.status,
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
    if (settingsService.isWatchStatusCleared(movie)) {
      continue;
    }
    final explicitStatus = settingsService.getExplicitWatchStatus(movie);
    final status = explicitStatus ?? WatchStatus.watching;
    final completedAny = watchedService.hasAtLeastOneCompleted(watched);
    if (!completedAny &&
        explicitStatus != WatchStatus.watching &&
        status != WatchStatus.completed) {
      continue;
    }

    entries.add(
      ProfileLibraryEntry(
        movie: movie,
        mediaType: WatchedService.classifyMediaType(watched.movie),
        status: status,
        updatedAt: watched.watchedAt,
      ),
    );
  }

  for (final statusEntry in settingsService.getWatchStatusEntries()) {
    if (statusEntry.status != WatchStatus.completed &&
        statusEntry.status != WatchStatus.watching) {
      continue;
    }
    final alreadyIncluded =
        entries.any((e) => sameProfileMovie(e.movie, statusEntry.movie));
    if (alreadyIncluded) continue;
    entries.add(
      ProfileLibraryEntry(
        movie: statusEntry.movie,
        mediaType: WatchedService.classifyMovieModel(statusEntry.movie),
        status: statusEntry.status,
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
