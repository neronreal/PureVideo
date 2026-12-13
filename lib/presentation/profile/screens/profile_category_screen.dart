import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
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
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: WatchStatusFilterMenu(
                selectedStatus: _statusFilter,
                onSelected: (next) => setState(() => _statusFilter = next),
              ),
            ),
          ),
        ],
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

              if (items.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_emptyIcon, color: Colors.white38, size: 60),
                      const SizedBox(height: 12),
                      Text(
                        _statusFilter == null
                            ? 'Brak tytułów w kategorii $_title'
                            : 'Brak tytułów ze statusem „${_statusFilter!.label}”',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 15.5),
                      ),
                    ],
                  ),
                );
              }

              return GridView.builder(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 24),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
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
                                  top: 6,
                                  left: 6,
                                  child: WatchStatusBadge(status: item.status),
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
              );
            },
          ),
        ),
      ),
    );
  }
}
