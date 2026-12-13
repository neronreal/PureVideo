import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final WatchedService _watchedService = getIt<WatchedService>();

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final day = DateTime(date.year, date.month, date.day);
    final hh = date.hour.toString().padLeft(2, '0');
    final mm = date.minute.toString().padLeft(2, '0');

    if (day == today) return 'Dzisiaj, $hh:$mm';
    if (day == yesterday) return 'Wczoraj, $hh:$mm';
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d.$m.${date.year} $hh:$mm';
  }

  String _mediaLabel(WatchedMediaType type) {
    return switch (type) {
      WatchedMediaType.anime => 'Anime',
      WatchedMediaType.series => 'Serial',
      WatchedMediaType.movie => 'Film',
    };
  }

  String _episodeSubtitle(WatchHistoryEntry entry) {
    final se = entry.seasonEpisode;
    final mins = entry.watchedTime ~/ 60;
    final timeStr = mins > 0 ? '$mins min' : '< 1 min';
    if (se == null) {
      return 'Obejrzano: $timeStr';
    }
    return 'Sezon ${se.season.number} • Odcinek ${se.watchedEpisode.episode.number} • $timeStr';
  }

  Future<void> _confirmRemoveEntry(WatchHistoryEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16161C),
        title: const Text(
          'Usunąć z historii?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          entry.seasonEpisode != null
              ? 'Usunąć odcinek S${entry.seasonEpisode!.season.number}:E${entry.seasonEpisode!.watchedEpisode.episode.number} tytułu „${entry.watchedMovie.movie.title}” z historii i statystyk?'
              : 'Usunąć „${entry.watchedMovie.movie.title}” z historii i statystyk?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anuluj'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kPureVideoRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      _watchedService.removeHistoryEntry(entry);
    }
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16161C),
        title: const Text(
          'Wyczyścić całą historię?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Usunie to wszystkie zapisane postępy oglądania, historię odcinków oraz statystyki na profilu.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anuluj'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kPureVideoRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Wyczyść'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      _watchedService.clearAllHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isWide = DeviceUtils.isWideLayout(context);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0D),
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'Historia oglądania',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 21,
          ),
        ),
        actions: [
          StreamBuilder<List<WatchedMovieModel>>(
            stream: _watchedService.watchedStream,
            builder: (context, snapshot) {
              final hasAny =
                  (snapshot.data ?? _watchedService.getAll()).isNotEmpty;
              if (!hasAny) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Wyczyść historię',
                icon: const Icon(Icons.delete_sweep_outlined,
                    color: Colors.white70),
                onPressed: _confirmClearAll,
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<List<WatchedMovieModel>>(
          stream: _watchedService.watchedStream,
          builder: (context, snapshot) {
            final entries = _watchedService.getWatchHistoryEntries(
                snapshot.data ?? _watchedService.getAll());

            if (entries.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      color: Colors.white38,
                      size: 64,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Historia oglądania jest pusta',
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ostatnio odtwarzane filmy i odcinki pojawią się tutaj.',
                      style: TextStyle(
                        color: Colors.white.withAlpha(120),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              );
            }

            return ListView.separated(
              padding: EdgeInsets.fromLTRB(
                isWide ? 32 : 16,
                16,
                isWide ? 32 : 16,
                24,
              ),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final entry = entries[index];
                final movie = entry.watchedMovie.toMovieModel();
                return TvFocusable(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => context.pushNamed(
                    'movie_details_plain',
                    extra: movie,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141419),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withAlpha(18)),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 66,
                            height: 96,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                PosterImage(
                                  url: movie.imageUrl,
                                  headers: movie.imageHeaders,
                                  fallbacks: movie.fallbackPosterCandidates,
                                  title: movie.title,
                                ),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: LinearProgressIndicator(
                                    value: entry.progress,
                                    minHeight: 3.5,
                                    backgroundColor: Colors.black54,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                            kPureVideoRed),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                entry.watchedMovie.movie.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                _episodeSubtitle(entry),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: kPureVideoRed.withAlpha(42),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: kPureVideoRed.withAlpha(90),
                                      ),
                                    ),
                                    child: Text(
                                      _mediaLabel(entry.mediaType),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      _formatDate(entry.watchedAt),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Usuń z historii',
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white38,
                            size: 19,
                          ),
                          onPressed: () => _confirmRemoveEntry(entry),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
