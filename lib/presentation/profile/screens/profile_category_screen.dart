import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';
import 'package:purevideo/presentation/profile/widgets/profile_library_helper.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';

class ProfileCategoryScreen extends StatefulWidget {
  final WatchedMediaType mediaType;

  const ProfileCategoryScreen({
    super.key,
    required this.mediaType,
  });

  @override
  State<ProfileCategoryScreen> createState() => _ProfileCategoryScreenState();
}

class _ProfileCategoryScreenState extends State<ProfileCategoryScreen> {
  WatchStatus? _statusFilter;

  String get _title => switch (widget.mediaType) {
        WatchedMediaType.movie => 'Filmy',
        WatchedMediaType.series => 'Seriale',
        WatchedMediaType.anime => 'Anime',
      };

  IconData get _emptyIcon => switch (widget.mediaType) {
        WatchedMediaType.movie => Icons.movie_outlined,
        WatchedMediaType.series => Icons.tv_rounded,
        WatchedMediaType.anime => Icons.auto_awesome_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final watchedService = getIt<WatchedService>();
    final settingsService = getIt<SettingsService>();
    final width = MediaQuery.sizeOf(context).width;
    final bool isWide = DeviceUtils.isWideLayout(context);
    final double hPad = isWide ? 32 : 16;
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
        child: SettingsListenable(
          builder: (context, _, __) => StreamBuilder<List<WatchedMovieModel>>(
            stream: watchedService.watchedStream,
            builder: (context, snapshot) {
              final allInCategory = buildProfileLibrary(
                allWatched: snapshot.data ?? watchedService.getAll(),
                settingsService: settingsService,
                watchedService: watchedService,
              ).where((e) => e.mediaType == widget.mediaType).toList();

              final items = _statusFilter == null
                  ? allInCategory
                  : allInCategory
                      .where((e) => e.status == _statusFilter)
                      .toList();

              if (allInCategory.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_emptyIcon, color: Colors.white38, size: 60),
                      const SizedBox(height: 12),
                      Text(
                        'Brak tytułów w kategorii $_title',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 15.5),
                      ),
                    ],
                  ),
                );
              }

              final watchingCount = allInCategory
                  .where((e) => e.status == WatchStatus.watching)
                  .length;
              final completedCount = allInCategory
                  .where((e) => e.status == WatchStatus.completed)
                  .length;
              final onHoldCount = allInCategory
                  .where((e) => e.status == WatchStatus.onHold)
                  .length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 6),
                    child: Row(
                      children: [
                        _StatusChip(
                          label: 'Wszystkie (${allInCategory.length})',
                          selected: _statusFilter == null,
                          onTap: () => setState(() => _statusFilter = null),
                        ),
                        const SizedBox(width: 8),
                        _StatusChip(
                          label: 'Oglądane ($watchingCount)',
                          selected: _statusFilter == WatchStatus.watching,
                          onTap: () => setState(
                              () => _statusFilter = WatchStatus.watching),
                        ),
                        const SizedBox(width: 8),
                        _StatusChip(
                          label: 'Ukończone ($completedCount)',
                          selected: _statusFilter == WatchStatus.completed,
                          onTap: () => setState(
                              () => _statusFilter = WatchStatus.completed),
                        ),
                        const SizedBox(width: 8),
                        _StatusChip(
                          label: 'Wstrzymane ($onHoldCount)',
                          selected: _statusFilter == WatchStatus.onHold,
                          onTap: () => setState(
                              () => _statusFilter = WatchStatus.onHold),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: items.isEmpty
                        ? Center(
                            child: Text(
                              'Brak tytułów ze statusem „${_statusFilter?.label ?? ''}”',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 14),
                            ),
                          )
                        : GridView.builder(
                            padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 24),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              childAspectRatio: 0.62,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 12,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              final movie = item.movie;

                              return TvFocusable(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => context.pushNamed(
                                  'movie_details_plain',
                                  extra: movie,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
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
                                              fallbacks:
                                                  movie.fallbackPosterCandidates,
                                              title: movie.title,
                                            ),
                                            Container(color: Colors.black26),
                                            Positioned(
                                              top: 6,
                                              left: 6,
                                              child: WatchStatusBadge(
                                                  status: item.status),
                                            ),
                                            if (item.episodeOrTimeLabel != null)
                                              Positioned(
                                                left: 6,
                                                bottom: 10,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                          horizontal: 6,
                                                          vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black87,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4),
                                                  ),
                                                  child: Text(
                                                    item.episodeOrTimeLabel!,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (item.progress > 0)
                                              Positioned(
                                                left: 0,
                                                right: 0,
                                                bottom: 0,
                                                child: LinearProgressIndicator(
                                                  value: item.progress,
                                                  minHeight: 4,
                                                  backgroundColor:
                                                      Colors.black54,
                                                  valueColor:
                                                      const AlwaysStoppedAnimation<
                                                          Color>(kPureVideoRed),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      movie.title,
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
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
    required this.selected,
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
          color: selected ? kPureVideoRed : const Color(0xFF18181E),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? kPureVideoRed : Colors.white.withAlpha(24),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white70,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
