import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/merg_service.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/core/utils/tv_nav_controller.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';
import 'package:purevideo/presentation/movies/widgets/tv_expandable_movie_row.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';

const Color _kNetflixRed = kPureVideoRed;

class WatchedMoviesScreen extends StatefulWidget {
  const WatchedMoviesScreen({super.key});

  @override
  State<WatchedMoviesScreen> createState() => _WatchedMoviesScreenState();
}

class _WatchedMoviesScreenState extends State<WatchedMoviesScreen> {
  final WatchedService _watchedService = getIt<WatchedService>();
  final SettingsService _settingsService = getIt<SettingsService>();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final bool isWide = DeviceUtils.isWideLayout(context);
    final int crossAxisCount =
        width > 1100 ? 6 : (width > 760 ? 5 : (width > 560 ? 4 : 3));

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0D),
      appBar: isWide
          ? null
          : AppBar(
              backgroundColor: Colors.black,
              title: const Text(
                'Moje PureVideo',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
              actions: [
                IconButton(
                  tooltip: 'Historia oglądania',
                  focusColor: Colors.white24,
                  icon: const Icon(Icons.history_rounded, color: Colors.white),
                  onPressed: () => context.pushNamed('history'),
                ),
                IconButton(
                  tooltip: 'Profil',
                  focusColor: Colors.white24,
                  icon: const Icon(Icons.manage_accounts_outlined,
                      color: Colors.white),
                  onPressed: () => context.pushNamed('profile'),
                ),
              ],
            ),
      body: SettingsListenable(
        builder: (context, _, __) => StreamBuilder<List<WatchedMovieModel>>(
          stream: _watchedService.watchedStream,
          builder: (context, snapshot) {
            final allWatched = snapshot.data ?? _watchedService.getAll();
            final continueList = allWatched.where((w) {
              if (_watchedService.isHiddenFromContinue(w)) return false;
              final status =
                  _settingsService.getExplicitWatchStatus(w.toMovieModel());
              return status != WatchStatus.completed &&
                  status != WatchStatus.onHold;
            }).toList()
              ..sort((a, b) => b.watchedAt.compareTo(a.watchedAt));

          if (continueList.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_circle_outline_rounded,
                      color: Colors.white38,
                      size: 64,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Brak filmów do kontynuowania',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Rozpocznij oglądanie filmu lub serialu, aby wrócić do niego tutaj.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withAlpha(120),
                        fontSize: 13,
                      ),
                    ),
                    if (allWatched.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      TvFocusable(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => context.pushNamed('history'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 9),
                          decoration: BoxDecoration(
                            color: Colors.white.withAlpha(20),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withAlpha(32),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.history_rounded,
                                  color: Colors.white, size: 17),
                              SizedBox(width: 8),
                              Text(
                                'Zobacz historię oglądania',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          if (isWide) {
            final watchedItems = continueList.map((w) {
              final m = w.toMovieModel();
              final lastEp = w.lastWatchedEpisode;
              final int watchedSec = lastEp != null
                  ? lastEp.watchedEpisode.watchedTime
                  : w.watchedTime;
              final double progress = _watchedService.getProgress(w);
              final String subtitle = lastEp != null
                  ? 'S${lastEp.season.number}:E${lastEp.watchedEpisode.episode.number}'
                  : '${(watchedSec ~/ 60) > 0 ? (watchedSec ~/ 60) : 1} min';
              return TvExpandableRowItem(
                movie: m,
                progress: progress,
                episodeLabel: subtitle,
                subtitleOverride: lastEp != null
                    ? 'Kontynuuj odtwarzanie ($subtitle)'
                    : 'Obejrzano: $subtitle',
              );
            }).toList();

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 14, 32, 6),
                    child: Row(
                      children: [
                        _TvQuickActionPill(
                          icon: Icons.history_rounded,
                          label: 'Historia',
                          onTap: () => context.pushNamed('history'),
                        ),
                        const SizedBox(width: 10),
                        _TvQuickActionPill(
                          icon: Icons.manage_accounts_outlined,
                          label: 'Profil',
                          onTap: () => context.pushNamed('profile'),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: TvExpandableMovieRow(
                    title: 'Kontynuuj oglądanie',
                    firstItemFocusNode: TvNavController.instance.myListFirstNode,
                    autofocusFirst: true,
                    items: watchedItems,
                    onItemLongPress: (rowItem) {
                      final found = continueList.firstWhere(
                        (w) =>
                            MergeService.normalizeTitle(w.movie.title) ==
                            MergeService.normalizeTitle(rowItem.movie.title),
                        orElse: () => continueList.first,
                      );
                      _watchedService.hideFromContinueWatching(found.movie);
                    },
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 60)),
              ],
            );
          }

          return CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
                  child: Text(
                    'Kontynuuj oglądanie',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    childAspectRatio: 0.67,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = continueList[index];
                      final movie = item.toMovieModel();
                      final lastEp = item.lastWatchedEpisode;
                      final int watchedSec = lastEp != null
                          ? lastEp.watchedEpisode.watchedTime
                          : item.watchedTime;
                      final double progress = _watchedService.getProgress(item);
                      final String subtitle = lastEp != null
                          ? 'S${lastEp.season.number}:E${lastEp.watchedEpisode.episode.number}'
                          : '${(watchedSec ~/ 60) > 0 ? (watchedSec ~/ 60) : 1} min';
                      return TvFocusable(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => context.pushNamed(
                          'movie_details_plain',
                          extra: movie,
                        ),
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
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () => _watchedService
                                      .hideFromContinueWatching(item.movie),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: Colors.black87,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      color: Colors.white70,
                                      size: 14,
                                    ),
                                  ),
                                ),
                              ),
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
                                          _kNetflixRed),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: continueList.length,
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          );
        },
        ),
      ),
    );
  }
}

class _TvQuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _TvQuickActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(18),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withAlpha(28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
