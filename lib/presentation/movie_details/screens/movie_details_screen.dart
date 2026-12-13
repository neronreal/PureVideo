import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/extra_sources_service.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/filmweb_model.dart';
import 'package:purevideo/data/models/link_model.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/data/repositories/movie_repository.dart';
import 'package:purevideo/data/repositories/video_source_repository.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/error_view.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';
import 'package:purevideo/presentation/movie_details/bloc/movie_details_bloc.dart';
import 'package:purevideo/presentation/movie_details/bloc/movie_details_event.dart';
import 'package:purevideo/presentation/movie_details/bloc/movie_details_state.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';

const Color _kNetflixRed = Color(0xFFE50914);

class MovieDetailsScreen extends StatelessWidget {
  final MovieModel? movie;
  final FilmwebPreviewModel? filmwebData;

  const MovieDetailsScreen({
    super.key,
    this.movie,
    this.filmwebData,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => MovieDetailsBloc()
        ..add(
          movie != null
              ? LoadMovieDetails(movie: movie!)
              : LoadFilmwebMovieDetails(movie: filmwebData!),
        ),
      child: const MovieDetailsView(),
    );
  }
}

class MovieDetailsView extends StatefulWidget {
  const MovieDetailsView({super.key});

  @override
  State<MovieDetailsView> createState() => _MovieDetailsViewState();
}

class _MovieDetailsViewState extends State<MovieDetailsView> {
  final WatchedService _watchedService = getIt<WatchedService>();
  final SettingsService _settingsService = getIt<SettingsService>();
  StreamSubscription? _watchedSubscription;
  final Map<int, int> _selectedChunkBySeason = {};
  bool _didAutoSelectChunk = false;

  @override
  void initState() {
    super.initState();
    _setupWatchedListener();
  }

  @override
  void dispose() {
    _watchedSubscription?.cancel();
    super.dispose();
  }

  void _setupWatchedListener() {
    _watchedSubscription = _watchedService.watchedStream.listen((watchedList) {
      if (mounted) {
        final bloc = context.read<MovieDetailsBloc>();
        if (bloc.state.movie != null) {
          final watched = _watchedService.getByMovie(bloc.state.movie!);
          bloc.add(UpdateWatchedStatus(watched: watched));
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MovieDetailsBloc, MovieDetailsState>(
      builder: (context, state) {
        if (state.movie != null) {
          return _buildMovieDetails(context, state);
        } else if (state.errorMessage != null) {
          return _buildErrorView(
              context, state.errorMessage ?? 'Nieznany błąd');
        } else {
          return _buildLoadingView(context);
        }
      },
    );
  }

  Widget _buildLoadingView(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: _kNetflixRed),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
              ),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              label: const Text('Anuluj'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(BuildContext context, String errorMessage) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: BackButton(
          color: Colors.white,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ErrorView(
        message: 'Wystąpił błąd: $errorMessage',
        onRetry: () {
          Navigator.of(context).pop();
        },
      ),
    );
  }

  MovieModel _asMovieModel(MovieDetailsModel details) {
    return MovieModel(
      services: details.services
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

  void _showWatchStatusPicker(
    BuildContext context,
    MovieModel movieModel,
    WatchStatus? currentStatus,
    bool hasExplicitStatus,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF16161C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Status oglądania',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            _buildStatusOptionTile(
              ctx: ctx,
              icon: Icons.play_circle_outline_rounded,
              color: const Color(0xFF42A5F5),
              label: 'Oglądane',
              selected: currentStatus == WatchStatus.watching,
              onTap: () {
                _settingsService.setWatchStatus(
                    movieModel, WatchStatus.watching);
                Navigator.of(ctx).pop();
              },
            ),
            _buildStatusOptionTile(
              ctx: ctx,
              icon: Icons.check_circle_outline_rounded,
              color: const Color(0xFF66BB6A),
              label: 'Ukończone',
              selected: currentStatus == WatchStatus.completed,
              onTap: () {
                _settingsService.setWatchStatus(
                    movieModel, WatchStatus.completed);
                Navigator.of(ctx).pop();
              },
            ),
            _buildStatusOptionTile(
              ctx: ctx,
              icon: Icons.pause_circle_outline_rounded,
              color: const Color(0xFFFFCA28),
              label: 'Wstrzymane',
              selected: currentStatus == WatchStatus.onHold,
              onTap: () {
                _settingsService.setWatchStatus(
                    movieModel, WatchStatus.onHold);
                Navigator.of(ctx).pop();
              },
            ),
            if (hasExplicitStatus)
              ListTile(
                leading: const Icon(Icons.close_rounded, color: Colors.white54),
                title: const Text(
                  'Wyczyść ręczny status',
                  style: TextStyle(color: Colors.white70),
                ),
                onTap: () {
                  _settingsService.setWatchStatus(movieModel, null);
                  Navigator.of(ctx).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusOptionTile({
    required BuildContext ctx,
    required IconData icon,
    required Color color,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      trailing:
          selected ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
      onTap: onTap,
    );
  }

  IconData _statusIcon(WatchStatus? status) => switch (status) {
        WatchStatus.watching => Icons.play_circle_outline_rounded,
        WatchStatus.completed => Icons.check_circle_outline_rounded,
        WatchStatus.onHold => Icons.pause_circle_outline_rounded,
        null => Icons.bookmark_border_rounded,
      };

  Color _statusColor(WatchStatus? status) => switch (status) {
        WatchStatus.watching => const Color(0xFF42A5F5),
        WatchStatus.completed => const Color(0xFF66BB6A),
        WatchStatus.onHold => const Color(0xFFFFCA28),
        null => Colors.white,
      };

  Future<void> _confirmMarkAllAsWatched(
    BuildContext context,
    MovieDetailsModel movie,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16161C),
        title: const Text(
          'Oznaczyć jako obejrzane?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          movie.isSeries
              ? 'Oznaczy wszystkie odcinki tytułu „${movie.title}” jako obejrzane oraz ustawi status na Ukończone.'
              : 'Oznaczy film „${movie.title}” jako obejrzany oraz ustawi status na Ukończone.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anuluj'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kNetflixRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Oznacz'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      _watchedService.markAllAsWatched(movie);
    }
  }

  bool _hasNoSources(MovieDetailsState state) {
    final movie = state.movie;
    if (movie == null || !state.isLoaded) return false;
    return movie.isSeries
        ? state.episodes.isEmpty
        : (movie.directUrls == null || movie.directUrls!.isEmpty);
  }

  void _openPlayer(
    BuildContext context,
    MovieDetailsState state, {
    int? sourceIndex,
  }) {
    final movie = state.movie!;
    if (!state.isLoaded || _hasNoSources(state)) return;
    if (movie.isSeries) {
      int epIdx = 0;
      final lastWatched = state.watched?.lastWatchedEpisode;
      final lastWatchedEpNum = lastWatched?.watchedEpisode.episode.number;
      final sameSeason = lastWatched == null ||
          state.currentSeason == null ||
          lastWatched.season.number == state.currentSeason!.number;
      if (sameSeason &&
          lastWatchedEpNum != null &&
          state.episodes.isNotEmpty) {
        final found =
            state.episodes.indexWhere((e) => e.number == lastWatchedEpNum);
        if (found >= 0) epIdx = found;
      }
      if (sourceIndex == null) {
        _showEpisodeLinksBottomSheet(context, state, epIdx);
        return;
      }
      final qp = <String, String>{
        'season': state.selectedSeasonIndex.toString(),
        'episode': epIdx.toString(),
        'source': sourceIndex.toString(),
      };
      context.pushNamed(
        'player',
        extra: movie,
        queryParameters: qp,
      );
    } else {
      if (sourceIndex == null) {
        _showMovieLinksBottomSheet(context, state);
        return;
      }
      context.pushNamed(
        'player',
        extra: movie,
        queryParameters: {'source': sourceIndex.toString()},
      );
    }
  }

  Future<void> _showAddCustomLinkDialog(
    BuildContext context,
    MovieDetailsState state,
  ) async {
    final movie = state.movie;
    if (movie == null) return;

    final bloc = context.read<MovieDetailsBloc>();
    final urlCtrl = TextEditingController();
    final seasonCtrl = TextEditingController(
      text: (state.currentSeason?.number ?? 1).toString(),
    );
    final epNum = state.watched?.lastWatchedEpisode?.watchedEpisode.episode.number ??
        (state.episodes.isNotEmpty ? state.episodes.first.number : 1);
    final episodeCtrl = TextEditingController(text: epNum.toString());
    String selectedQuality = 'HEVC';
    String? errMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          title: const Text(
            'Dodaj własny link',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: urlCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'URL filmu (cda.pl lub vider.info)',
                    hintText: 'https://vider.info/... lub https://cda.pl/...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedQuality,
                  dropdownColor: const Color(0xFF262626),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Jakość',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const ['HEVC', '1080p', '720p', '480p']
                      .map((q) => DropdownMenuItem(value: q, child: Text(q)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDlgState(() => selectedQuality = v);
                    }
                  },
                ),
                if (movie.isSeries) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: seasonCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Sezon',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: episodeCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            labelText: 'Odcinek',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (errMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errMsg!,
                    style: const TextStyle(color: _kNetflixRed, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _kNetflixRed),
              onPressed: () {
                final rawUrl = urlCtrl.text.trim();
                final err = ExtraSourcesService.validateVideoLinkUrl(rawUrl);
                if (err != null) {
                  setDlgState(() => errMsg = err);
                  return;
                }
                final sNum = int.tryParse(seasonCtrl.text.trim()) ?? 1;
                final eNum = int.tryParse(episodeCtrl.text.trim()) ?? 1;
                bloc.add(AddCustomVideoLink(
                  url: rawUrl,
                  quality: selectedQuality,
                  seasonNumber: sNum < 1 ? 1 : sNum,
                  episodeNumber: eNum < 1 ? 1 : eNum,
                ));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Dodano link ($selectedQuality)'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: const Text('Dodaj'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceBadge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildSourceMeta(
    String lang,
    String? qual,
    bool isWeb, {
    String webLabel = 'Odtwarzacz Web',
    String nativeLabel = 'Odtwarzacz natywny',
  }) {
    final secondaryChips = <Widget>[
      if (qual != null)
        _buildSourceBadge(
          qual,
          const Color(0xFF263238),
          const Color(0xFF81C784),
        ),
      _buildSourceBadge(
        isWeb ? webLabel : nativeLabel,
        isWeb ? const Color(0xFF1A2736) : const Color(0xFF1B3320),
        isWeb ? const Color(0xFF90CAF9) : const Color(0xFF69F0AE),
      ),
    ];

    final splitLine = lang.contains('•') || lang.length > 14;
    if (splitLine) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSourceBadge(lang, Colors.white12, Colors.white),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: secondaryChips,
          ),
        ],
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        _buildSourceBadge(lang, Colors.white12, Colors.white),
        ...secondaryChips,
      ],
    );
  }

  void _showMovieLinksBottomSheet(
      BuildContext context, MovieDetailsState state) {
    final sources = _settingsService.filterSourcesByQuality(
      (state.movie?.directUrls ?? const <VideoSource>[])
          .where((s) => !s.host.contains('(Web)'))
          .toList(),
    );
    if (sources.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141414),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
                  child: Row(
                    children: [
                      const Icon(Icons.dns_rounded,
                          color: _kNetflixRed, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Wybierz link wideo',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Dostępne źródła: ${sources.length}',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Colors.white12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(14),
                    itemCount: sources.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final s = sources[idx];
                      final isWeb = s.host.contains('(Web)');
                      final lang = s.lang.trim().isEmpty ? 'PL' : s.lang.trim();
                      final qual = s.knownQuality;

                      return Material(
                        color: const Color(0xFF1F1F1F),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            _openPlayer(context, state, sourceIndex: idx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: idx == 0
                                    ? _kNetflixRed.withAlpha(160)
                                    : Colors.white12,
                                width: idx == 0 ? 1.4 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: isWeb
                                        ? const Color(0xFF1E3A5F)
                                        : _kNetflixRed.withAlpha(40),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isWeb
                                        ? Icons.language_rounded
                                        : Icons.bolt_rounded,
                                    color: isWeb
                                        ? const Color(0xFF64B5F6)
                                        : _kNetflixRed,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.formatPickerTitle(idx),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      _buildSourceMeta(lang, qual, isWeb),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.play_circle_fill_rounded,
                                  color: Colors.white,
                                  size: 32,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEpisodeLinksBottomSheet(
    BuildContext context,
    MovieDetailsState state,
    int episodeIndex,
  ) async {
    final movie = state.movie!;
    final seasonIdx = state.selectedSeasonIndex;
    final episode = state.episodes[episodeIndex];
    final movieRepositories = getIt<Map<SupportedService, MovieRepository>>();
    final videoSourceRepository = getIt<VideoSourceRepository>();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141414),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return FutureBuilder<List<VideoSource>>(
          future: () async {
            final targetSeasonNum =
                (movie.seasons != null && seasonIdx < movie.seasons!.length)
                    ? movie.seasons![seasonIdx].number
                    : (seasonIdx + 1);
            final targetEpNum = episode.number;
            final cached = videoSourceRepository.getCachedEpisodeSources(
              movie.title,
              targetSeasonNum,
              targetEpNum,
            );
            if (cached != null && cached.isNotEmpty) {
              return _settingsService.filterSourcesByQuality(cached);
            }

            final hostFutures = <Future<EpisodeModel?>>[];
            for (final service in movie.services) {
              final repo = movieRepositories[service.service];
              if (repo == null) continue;
              final svcSeasons = service.seasons;
              if (svcSeasons == null || svcSeasons.isEmpty) continue;
              SeasonModel? season;
              for (final s in svcSeasons) {
                if (s.number == targetSeasonNum) {
                  season = s;
                  break;
                }
              }
              if (season == null || season.episodes.isEmpty) continue;
              EpisodeModel? ep;
              for (final e in season.episodes) {
                if (e.number == targetEpNum) {
                  ep = e;
                  break;
                }
              }
              if (ep == null) continue;
              final targetEp = ep;
              final srcName = service.service.sourceLabel;
              hostFutures.add(() async {
                try {
                  final withHosts = await repo.getEpisodeHosts(targetEp);
                  final tagged = (withHosts.videoUrls ?? const <HostLink>[])
                      .map((l) => l.sourceName != null
                          ? l
                          : l.copyWith(sourceName: srcName))
                      .toList();
                  return withHosts.copyWith(videoUrls: tagged);
                } catch (_) {
                  return null;
                }
              }());
            }
            final eps = (await Future.wait(hostFutures))
                .whereType<EpisodeModel>()
                .toList();
            final tempModel = MovieDetailsModel(
              services: [
                ServiceMovieDetailsModel(
                  service: SupportedService.values.first,
                  url: '',
                  title: '',
                  description: '',
                  imageUrl: '',
                  isSeries: true,
                  videoUrls:
                      eps.expand((e) => e.videoUrls!).toList(),
                ),
              ],
            );
            final resolved =
                await videoSourceRepository.scrapeVideoUrls(tempModel);
            final rawSources = resolved.directUrls ?? const <VideoSource>[];
            videoSourceRepository.cacheEpisodeSources(
              movie.title,
              targetSeasonNum,
              targetEpNum,
              rawSources,
            );
            return _settingsService.filterSourcesByQuality(rawSources);
          }(),
          builder: (ctx, snapshot) {
            final sources = snapshot.data ?? const <VideoSource>[];
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.72,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
                      child: Row(
                        children: [
                          const Icon(Icons.dns_rounded,
                              color: _kNetflixRed, size: 24),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Odcinek ${episode.number}: ${episode.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  snapshot.connectionState ==
                                          ConnectionState.waiting
                                      ? 'Pobieranie dostępnych linków...'
                                      : 'Dostępne źródła: ${sources.length}',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon:
                                const Icon(Icons.close, color: Colors.white70),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Colors.white12),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Padding(
                        padding: EdgeInsets.all(36),
                        child: Center(
                          child: CircularProgressIndicator(color: _kNetflixRed),
                        ),
                      )
                    else if (sources.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Brak dostępnych linków dla tego odcinka',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(14),
                          itemCount: sources.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final s = sources[idx];
                            final isWeb = s.host.contains('(Web)');
                            final lang =
                                s.lang.trim().isEmpty ? 'PL' : s.lang.trim();
                            final qual = s.knownQuality;

                            return Material(
                              color: const Color(0xFF1F1F1F),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                autofocus: idx == 0 && DeviceUtils.isTv,
                                focusColor: Colors.white.withAlpha(36),
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  context.pushNamed(
                                    'player',
                                    extra: movie,
                                    queryParameters: {
                                      'season': seasonIdx.toString(),
                                      'episode': episodeIndex.toString(),
                                      'source': idx.toString(),
                                    },
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: idx == 0
                                          ? _kNetflixRed.withAlpha(160)
                                          : Colors.white12,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: isWeb
                                              ? const Color(0xFF1E3A5F)
                                              : _kNetflixRed.withAlpha(40),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          isWeb
                                              ? Icons.language_rounded
                                              : Icons.bolt_rounded,
                                          color: isWeb
                                              ? const Color(0xFF64B5F6)
                                              : _kNetflixRed,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.formatPickerTitle(idx),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 5),
                                            _buildSourceMeta(
                                              lang,
                                              qual,
                                              isWeb,
                                              webLabel: 'Web',
                                              nativeLabel: 'Natywny',
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(
                                        Icons.play_circle_fill_rounded,
                                        color: Colors.white,
                                        size: 30,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMovieDetails(BuildContext context, MovieDetailsState state) {
    final movie = state.movie!;
    final movieModel = _asMovieModel(movie);
    final watched = state.watched;
    final lastEp = watched?.lastWatchedEpisode;
    final int watchedSec = lastEp != null
        ? lastEp.watchedEpisode.watchedTime
        : (watched?.watchedTime ?? 0);
    final int denom = _watchedService.getProgressDenom(movie, watched);
    final double progress =
        watchedSec > 0 ? (watchedSec / denom).clamp(0.05, 0.99) : 0.0;

    final directSources = _settingsService.filterSourcesByQuality(
      (movie.directUrls ?? const <VideoSource>[])
          .where((s) => !s.host.contains('(Web)'))
          .toList(),
    );

    final bool isWide = DeviceUtils.isWideLayout(context);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SettingsListenable(
        builder: (context, box, _) {
          final inMyList = _settingsService.isInMyList(movieModel);
          final isFavorite = _settingsService.isFavorite(movieModel);
          final explicitStatus =
              _settingsService.getExplicitWatchStatus(movieModel);
          final effectiveStatus =
              explicitStatus ?? (watched != null ? WatchStatus.watching : null);
          return CustomScrollView(
            slivers: [
              if (isWide)
                SliverToBoxAdapter(
                  child: Stack(
                    children: [
                      SizedBox(
                        height: 390,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRect(
                              child: ImageFiltered(
                                imageFilter:
                                    ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                                child: PosterImage(
                                  url: movie.imageUrl,
                                  headers: movie.imageHeaders,
                                  fallbacks: movie.fallbackPosterCandidates,
                                  decodeWidth: 640,
                                  title: movie.title,
                                ),
                              ),
                            ),
                            Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x99000000),
                                    Color(0x66000000),
                                    Color(0xE6000000),
                                    Colors.black,
                                  ],
                                ),
                              ),
                            ),
                            Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    Color(0xEE000000),
                                    Color(0xAA000000),
                                    Color(0x44000000),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  CircleAvatar(
                                    backgroundColor: Colors.black54,
                                    child: IconButton(
                                      focusColor: Colors.white24,
                                      icon: const Icon(Icons.arrow_back,
                                          color: Colors.white),
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                    ),
                                  ),
                                  CircleAvatar(
                                    backgroundColor: Colors.black54,
                                    child: IconButton(
                                      focusColor: Colors.white24,
                                      tooltip: 'Dodaj własny link',
                                      icon: const Icon(Icons.add,
                                          color: Colors.white),
                                      onPressed: () =>
                                          _showAddCustomLinkDialog(
                                              context, state),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 175,
                                      height: 262,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          PosterImage(
                                            url: movie.imageUrl,
                                            headers: movie.imageHeaders,
                                            fallbacks: movie.fallbackPosterCandidates,
                                            decodeWidth: 500,
                                            title: movie.title,
                                          ),
                                          if (progress > 0)
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom: 0,
                                              child: LinearProgressIndicator(
                                                value: progress,
                                                minHeight: 4,
                                                backgroundColor: Colors.white24,
                                                valueColor:
                                                    const AlwaysStoppedAnimation<
                                                        Color>(_kNetflixRed),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 24),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const PureVideoMark(size: 16),
                                            const SizedBox(width: 6),
                                            Text(
                                              movie.isSeries
                                                  ? 'S E R I A L'
                                                  : 'F I L M',
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 2.0,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          movie.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 28,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            const Text(
                                              '98% trafności',
                                              style: TextStyle(
                                                color: Color(0xFF46D369),
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 1),
                                              decoration: BoxDecoration(
                                                color: Colors.white24,
                                                borderRadius:
                                                    BorderRadius.circular(3),
                                              ),
                                              child: const Text(
                                                'HD',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                movie.services
                                                    .map((s) =>
                                                        s.service.displayName)
                                                    .join(' • '),
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        if (movie.description.trim().isNotEmpty)
                                          Text(
                                            movie.description,
                                            maxLines: 4,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 14,
                                              height: 1.4,
                                            ),
                                          ),
                                        const SizedBox(height: 16),
                                        Wrap(
                                          spacing: 12,
                                          runSpacing: 10,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            SizedBox(
                                              width: 220,
                                              child: _buildPlayButton(
                                                context,
                                                state,
                                                autofocus: DeviceUtils.isTv,
                                              ),
                                            ),
                                            if (!movie.isSeries &&
                                                state.isLoaded &&
                                                directSources.isNotEmpty)
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    _showMovieLinksBottomSheet(
                                                        context, state),
                                                style: OutlinedButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFF1E1E1E),
                                                  foregroundColor: Colors.white,
                                                  side: const BorderSide(
                                                      color: Colors.white24),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      vertical: 12,
                                                      horizontal: 16),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                ),
                                                icon: const Icon(
                                                    Icons.dns_rounded,
                                                    color: _kNetflixRed,
                                                    size: 20),
                                                label: Text(
                                                  'Linki (${directSources.length})',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ),
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _settingsService.toggleMyList(
                                                      movieModel),
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF1E1E1E),
                                                foregroundColor: Colors.white,
                                                side: const BorderSide(
                                                    color: Colors.white24),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 12,
                                                        horizontal: 16),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                              ),
                                              icon: Icon(
                                                inMyList
                                                    ? Icons.check
                                                    : Icons.add,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                              label: Text(
                                                inMyList
                                                    ? 'Na liście'
                                                    : 'Moja lista',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _settingsService
                                                      .toggleFavorite(
                                                          movieModel),
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF1E1E1E),
                                                foregroundColor: Colors.white,
                                                side: const BorderSide(
                                                    color: Colors.white24),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 12,
                                                        horizontal: 16),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                              ),
                                              icon: Icon(
                                                isFavorite
                                                    ? Icons.favorite
                                                    : Icons.favorite_border,
                                                color: isFavorite
                                                    ? _kNetflixRed
                                                    : Colors.white,
                                                size: 20,
                                              ),
                                              label: const Text(
                                                'Ulubione',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _showWatchStatusPicker(
                                                context,
                                                movieModel,
                                                effectiveStatus,
                                                explicitStatus != null,
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF1E1E1E),
                                                foregroundColor: Colors.white,
                                                side: const BorderSide(
                                                    color: Colors.white24),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 12,
                                                        horizontal: 16),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                              ),
                                              icon: Icon(
                                                _statusIcon(effectiveStatus),
                                                color: _statusColor(
                                                    effectiveStatus),
                                                size: 20,
                                              ),
                                              label: Text(
                                                effectiveStatus?.label ??
                                                    'Status',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  _confirmMarkAllAsWatched(
                                                      context, movie),
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xFF1E1E1E),
                                                foregroundColor: Colors.white,
                                                side: const BorderSide(
                                                    color: Colors.white24),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 12,
                                                        horizontal: 16),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                              ),
                                              icon: Icon(
                                                Icons.done_all_rounded,
                                                color: effectiveStatus ==
                                                        WatchStatus.completed
                                                    ? const Color(0xFF66BB6A)
                                                    : Colors.white,
                                                size: 20,
                                              ),
                                              label: const Text(
                                                'Obejrzane',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Stack(
                    children: [
                      SizedBox(
                        height: 290,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            PosterImage(
                              url: movie.imageUrl,
                              headers: movie.imageHeaders,
                              fallbacks: movie.fallbackPosterCandidates,
                              decodeWidth: 640,
                              title: movie.title,
                            ),
                            Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x99000000),
                                    Color(0x22000000),
                                    Color(0xEB000000),
                                    Colors.black,
                                  ],
                                ),
                              ),
                            ),
                            Center(
                              child: Builder(
                                builder: (context) {
                                  final noSources = _hasNoSources(state);
                                  return TvFocusable(
                                    borderRadius: BorderRadius.circular(32),
                                    onTap: noSources
                                        ? null
                                        : () => _openPlayer(context, state),
                                    child: Container(
                                      width: 62,
                                      height: 62,
                                      decoration: BoxDecoration(
                                        color: Colors.black.withAlpha(150),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: noSources
                                              ? Colors.white24
                                              : _kNetflixRed,
                                          width: 2.2,
                                        ),
                                      ),
                                      child: Icon(
                                        !state.isLoaded
                                            ? Icons.hourglass_top
                                            : (noSources
                                                ? Icons.play_disabled_rounded
                                                : Icons.play_arrow),
                                        color: noSources
                                            ? Colors.white38
                                            : Colors.white,
                                        size: 36,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.black54,
                                child: IconButton(
                                  icon: const Icon(Icons.arrow_back,
                                      color: Colors.white),
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                              ),
                              CircleAvatar(
                                backgroundColor: Colors.black54,
                                child: IconButton(
                                  tooltip: 'Dodaj własny link',
                                  icon: const Icon(Icons.add,
                                      color: Colors.white),
                                  onPressed: () =>
                                      _showAddCustomLinkDialog(context, state),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (progress > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3.5,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                _kNetflixRed),
                          ),
                        ),
                    ],
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'P',
                              style: TextStyle(
                                color: _kNetflixRed,
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              movie.isSeries ? 'S E R I A L' : 'F I L M',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2.0,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          movie.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Text(
                              '98% trafności',
                              style: TextStyle(
                                color: Color(0xFF46D369),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.white24,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'HD',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                movie.services
                                    .map((s) => s.service.displayName)
                                    .join(' • '),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildPlayButton(context, state),
                        if (!movie.isSeries &&
                            state.isLoaded &&
                            directSources.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showMovieLinksBottomSheet(context, state),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: const Color(0xFF1E1E1E),
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white24),
                              padding: const EdgeInsets.symmetric(
                                  vertical: 11, horizontal: 14),
                              minimumSize: const Size(double.infinity, 0),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.dns_rounded,
                                color: _kNetflixRed, size: 20),
                            label: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Wybierz link / serwer (${directSources.length})',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.keyboard_arrow_down_rounded,
                                    color: Colors.white70, size: 20),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          movie.description,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Expanded(
                              child: _buildActionIcon(
                                icon: inMyList ? Icons.check : Icons.add,
                                label: 'Moja lista',
                                onTap: () =>
                                    _settingsService.toggleMyList(movieModel),
                              ),
                            ),
                            if (!movie.isSeries && directSources.isNotEmpty)
                              Expanded(
                                child: _buildActionIcon(
                                  icon: Icons.dns_rounded,
                                  label: 'Linki (${directSources.length})',
                                  onTap: () => _showMovieLinksBottomSheet(
                                      context, state),
                                ),
                              ),
                            Expanded(
                              child: _buildActionIcon(
                                icon: isFavorite
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                iconColor:
                                    isFavorite ? _kNetflixRed : Colors.white,
                                label: 'Ulubione',
                                onTap: () =>
                                    _settingsService.toggleFavorite(movieModel),
                              ),
                            ),
                            Expanded(
                              child: _buildActionIcon(
                                icon: _statusIcon(effectiveStatus),
                                iconColor: _statusColor(effectiveStatus),
                                label: effectiveStatus?.label ?? 'Status',
                                onTap: () => _showWatchStatusPicker(
                                  context,
                                  movieModel,
                                  effectiveStatus,
                                  explicitStatus != null,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _buildActionIcon(
                                icon: Icons.done_all_rounded,
                                iconColor:
                                    effectiveStatus == WatchStatus.completed
                                        ? const Color(0xFF66BB6A)
                                        : Colors.white,
                                label: 'Obejrzane',
                                onTap: () =>
                                    _confirmMarkAllAsWatched(context, movie),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(color: Colors.white12, height: 1),
                      ],
                    ),
                  ),
                ),
              ],
              if (state.isSeries && state.seasons.isNotEmpty)
                ..._buildSeriesSlivers(context, state, isWide),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + 24,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActionIcon({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color iconColor = Colors.white,
  }) {
    return TvFocusable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      focusScale: 1.04,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: iconColor, size: 24),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayButton(
    BuildContext context,
    MovieDetailsState state, {
    bool autofocus = false,
  }) {
    final noSources = _hasNoSources(state);
    return ElevatedButton.icon(
      autofocus: autofocus,
      onPressed: noSources ? null : () => _openPlayer(context, state),
      icon: !state.isLoaded
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.black,
              ),
            )
          : Icon(
              noSources ? Icons.play_disabled_rounded : Icons.play_arrow,
              color: noSources ? Colors.white54 : Colors.black,
              size: noSources ? 22 : 26,
            ),
      label: Text(
        !state.isLoaded
            ? 'Wczytywanie źródeł...'
            : (noSources ? 'Brak dostępnych źródeł' : watchedText(state)),
        style: TextStyle(
          color: noSources ? Colors.white54 : Colors.black,
          fontWeight: FontWeight.w800,
          fontSize: 15.5,
        ),
      ),
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(
          noSources ? const Color(0xFF3A3A3A) : Colors.white,
        ),
        foregroundColor: WidgetStatePropertyAll(
          noSources ? Colors.white54 : Colors.black,
        ),
        overlayColor: WidgetStatePropertyAll(Colors.black.withAlpha(24)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 12, horizontal: 16)),
        minimumSize: const WidgetStatePropertyAll(Size(double.infinity, 0)),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return const BorderSide(color: _kNetflixRed, width: 3.0);
          }
          return BorderSide.none;
        }),
      ),
    );
  }

  String watchedText(MovieDetailsState state) {
    if (state.watched != null) {
      if (state.movie!.isSeries) {
        final lastEp = state.watched!.lastWatchedEpisode;
        final sNum =
            lastEp?.season.number ?? (state.selectedSeasonIndex + 1);
        final eNum = lastEp?.watchedEpisode.episode.number ?? 1;
        return 'Kontynuuj S$sNum:E$eNum';
      } else {
        return 'Wznów odtwarzanie';
      }
    } else {
      if (state.movie!.isSeries) {
        final sNum =
            state.currentSeason?.number ?? (state.selectedSeasonIndex + 1);
        return 'Odtwórz sezon $sNum';
      } else {
        return 'Odtwórz';
      }
    }
  }

  List<Widget> _buildSeriesSlivers(
    BuildContext context,
    MovieDetailsState state,
    bool isWide,
  ) {
    final slices = _buildEpisodeSlices(state.seasons);
    final activeSliceIdx = _resolveActiveSliceIndex(state, slices);
    final activeSlice = slices[activeSliceIdx];
    final sliceEps = state.seasons[activeSlice.seasonIndex].episodes;
    final sliceCount = activeSlice.endIndex - activeSlice.startIndex;
    final watchedByUrl = _buildWatchedMap(state.watched);
    final horizontalPad = isWide ? 24.0 : 16.0;

    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 8),
        sliver: SliverToBoxAdapter(
          child: _buildSeriesHeader(context, state, slices, activeSliceIdx),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPad),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, localIndex) {
              final realIndex = activeSlice.startIndex + localIndex;
              final episode = sliceEps[realIndex];
              final watchedEp = watchedByUrl[episode.url];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (localIndex > 0)
                    const Divider(height: 1, color: Colors.white12),
                  _buildEpisodeTile(
                    context,
                    state,
                    episode,
                    realIndex,
                    watchedEp,
                  ),
                ],
              );
            },
            childCount: sliceCount,
          ),
        ),
      ),
    ];
  }

  List<_EpisodeSlice> _buildEpisodeSlices(List<SeasonModel> seasons) {
    final slices = <_EpisodeSlice>[];
    for (var sIdx = 0; sIdx < seasons.length; sIdx++) {
      final season = seasons[sIdx];
      final eps = season.episodes;
      if (eps.length <= _kEpisodesPerChunk) {
        slices.add(_EpisodeSlice(
          seasonIndex: sIdx,
          seasonNumber: season.number,
          chunkIndex: 0,
          startIndex: 0,
          endIndex: eps.length,
          label: 'Sezon ${season.number}',
        ));
      } else {
        var chunkIdx = 0;
        for (var start = 0; start < eps.length; start += _kEpisodesPerChunk) {
          final end = (start + _kEpisodesPerChunk) < eps.length
              ? (start + _kEpisodesPerChunk)
              : eps.length;
          final firstNum = eps[start].number;
          final lastNum = eps[end - 1].number;
          slices.add(_EpisodeSlice(
            seasonIndex: sIdx,
            seasonNumber: season.number,
            chunkIndex: chunkIdx++,
            startIndex: start,
            endIndex: end,
            label: 'Sezon ${season.number} ($firstNum-$lastNum)',
          ));
        }
      }
    }
    return slices;
  }

  int _resolveActiveSliceIndex(
    MovieDetailsState state,
    List<_EpisodeSlice> slices,
  ) {
    if (!_didAutoSelectChunk && state.isLoaded && slices.isNotEmpty) {
      _didAutoSelectChunk = true;
      final lastWatched = state.watched?.lastWatchedEpisode;
      if (lastWatched != null &&
          lastWatched.season.number == state.currentSeason?.number) {
        final targetEpNum = lastWatched.watchedEpisode.episode.number;
        final seasonEps = state.episodes;
        for (var i = 0; i < slices.length; i++) {
          final s = slices[i];
          if (s.seasonIndex != state.selectedSeasonIndex) continue;
          for (var epIdx = s.startIndex; epIdx < s.endIndex; epIdx++) {
            if (seasonEps[epIdx].number == targetEpNum) {
              _selectedChunkBySeason[state.selectedSeasonIndex] = s.chunkIndex;
              return i;
            }
          }
        }
      }
    }

    final wantedChunk = _selectedChunkBySeason[state.selectedSeasonIndex] ?? 0;
    for (var i = 0; i < slices.length; i++) {
      if (slices[i].seasonIndex == state.selectedSeasonIndex &&
          slices[i].chunkIndex == wantedChunk) {
        return i;
      }
    }
    for (var i = 0; i < slices.length; i++) {
      if (slices[i].seasonIndex == state.selectedSeasonIndex) return i;
    }
    return 0;
  }

  Map<String, WatchedEpisodeModel> _buildWatchedMap(
      WatchedMovieModel? watched) {
    if (watched?.episodes == null || watched!.episodes!.isEmpty) {
      return const {};
    }
    final map = <String, WatchedEpisodeModel>{};
    for (final entry in watched.episodes!) {
      map[entry.watchedEpisode.episode.url] = entry.watchedEpisode;
    }
    return map;
  }

  Widget _buildSeriesHeader(
    BuildContext context,
    MovieDetailsState state,
    List<_EpisodeSlice> slices,
    int activeSliceIdx,
  ) {
    final bloc = context.read<MovieDetailsBloc>();

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text(
          'Odcinki',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (slices.length > 1)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF262626),
              borderRadius: BorderRadius.circular(6),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: activeSliceIdx,
                isDense: true,
                dropdownColor: const Color(0xFF262626),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
                items: slices.asMap().entries.map((entry) {
                  return DropdownMenuItem<int>(
                    value: entry.key,
                    child: Text(entry.value.label),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value == null || value < 0 || value >= slices.length) {
                    return;
                  }
                  final chosen = slices[value];
                  setState(() {
                    _selectedChunkBySeason[chosen.seasonIndex] =
                        chosen.chunkIndex;
                    _didAutoSelectChunk = true;
                  });
                  if (chosen.seasonIndex != state.selectedSeasonIndex) {
                    bloc.add(SelectSeason(seasonIndex: chosen.seasonIndex));
                  }
                },
              ),
            ),
          )
        else if (slices.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: Text(
              slices.first.label,
              style: const TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEpisodeTile(
    BuildContext context,
    MovieDetailsState state,
    EpisodeModel episode,
    int index,
    WatchedEpisodeModel? watchedEp,
  ) {
    final bool isWatched = watchedEp != null && watchedEp.watchedTime > 0;

    return ListTile(
      focusColor: Colors.white.withAlpha(32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      contentPadding: const EdgeInsets.symmetric(
        vertical: 4,
        horizontal: 8,
      ),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isWatched
              ? _kNetflixRed.withAlpha(50)
              : const Color(0xFF262626),
          borderRadius: BorderRadius.circular(6),
          border: isWatched
              ? Border.all(color: _kNetflixRed, width: 1.2)
              : null,
        ),
        child: Text(
          episode.number.toString(),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(
        episode.title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: isWatched
          ? Text(
              'Oglądano • ${(watchedEp.watchedTime ~/ 60)} min',
              style: const TextStyle(
                color: _kNetflixRed,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            focusColor: _kNetflixRed.withAlpha(80),
            tooltip: 'Wybierz link / serwer',
            icon: const Icon(
              Icons.dns_rounded,
              color: Colors.white70,
              size: 21,
            ),
            onPressed: () =>
                _showEpisodeLinksBottomSheet(context, state, index),
          ),
          IconButton(
            focusColor: _kNetflixRed.withAlpha(80),
            tooltip: 'Odtwórz',
            icon: const Icon(
              Icons.play_circle_outline,
              color: Colors.white,
              size: 26,
            ),
            onPressed: () {
              context.pushNamed(
                'player',
                extra: state.movie!,
                queryParameters: {
                  'season': state.selectedSeasonIndex.toString(),
                  'episode': index.toString(),
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

const int _kEpisodesPerChunk = 100;

class _EpisodeSlice {
  final int seasonIndex;
  final int seasonNumber;
  final int chunkIndex;
  final int startIndex;
  final int endIndex;
  final String label;

  const _EpisodeSlice({
    required this.seasonIndex,
    required this.seasonNumber,
    required this.chunkIndex,
    required this.startIndex,
    required this.endIndex,
    required this.label,
  });
}
