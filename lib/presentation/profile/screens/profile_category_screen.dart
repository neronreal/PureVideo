import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';

class ProfileCategoryScreen extends StatelessWidget {
  final WatchedMediaType mediaType;

  const ProfileCategoryScreen({
    super.key,
    required this.mediaType,
  });

  String get _title => switch (mediaType) {
        WatchedMediaType.movie => 'Filmy',
        WatchedMediaType.series => 'Seriale',
        WatchedMediaType.anime => 'Anime',
      };

  IconData get _emptyIcon => switch (mediaType) {
        WatchedMediaType.movie => Icons.movie_outlined,
        WatchedMediaType.series => Icons.tv_rounded,
        WatchedMediaType.anime => Icons.auto_awesome_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final watchedService = getIt<WatchedService>();
    final width = MediaQuery.sizeOf(context).width;
    final bool isWide = DeviceUtils.isWideLayout(context);
    final int crossAxisCount =
        width > 1100 ? 6 : (width > 760 ? 5 : (width > 560 ? 4 : 3));

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0D),
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          _title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 21,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<List<WatchedMovieModel>>(
          stream: watchedService.watchedStream,
          builder: (context, snapshot) {
            final items = (snapshot.data ?? watchedService.getAll())
                .where(
                    (w) => WatchedService.classifyMediaType(w.movie) == mediaType)
                .toList()
              ..sort((a, b) => b.watchedAt.compareTo(a.watchedAt));

            if (items.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_emptyIcon, color: Colors.white38, size: 60),
                    const SizedBox(height: 12),
                    Text(
                      'Brak obejrzanych w kategorii $_title',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 15.5),
                    ),
                  ],
                ),
              );
            }

            return GridView.builder(
              padding: EdgeInsets.fromLTRB(
                isWide ? 32 : 16,
                16,
                isWide ? 32 : 16,
                24,
              ),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                childAspectRatio: 0.62,
                crossAxisSpacing: 10,
                mainAxisSpacing: 12,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final movie = item.toMovieModel();
                final lastEp = item.lastWatchedEpisode;
                final int watchedSec = lastEp != null
                    ? lastEp.watchedEpisode.watchedTime
                    : item.watchedTime;
                final double progress = watchedService.getProgress(item);
                final String subtitle = lastEp != null
                    ? 'S${lastEp.season.number}:E${lastEp.watchedEpisode.episode.number}'
                    : '${(watchedSec ~/ 60) > 0 ? (watchedSec ~/ 60) : 1} min';

                return TvFocusable(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => context.pushNamed(
                    'movie_details_plain',
                    extra: movie,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              PosterImage(
                                url: movie.imageUrl,
                                headers: movie.imageHeaders,
                                fallbacks: movie.fallbackPosterCandidates,
                                title: movie.title,
                              ),
                              Container(color: Colors.black26),
                              Positioned(
                                left: 6,
                                bottom: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    subtitle,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 4,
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
                      const SizedBox(height: 5),
                      Text(
                        item.movie.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
