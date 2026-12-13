import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';
import 'package:purevideo/presentation/profile/widgets/profile_avatar.dart';
import 'package:purevideo/presentation/profile/widgets/profile_library_helper.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';

enum _ProfileVideoFilter { all, movies, series, anime }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SettingsService _settingsService = getIt<SettingsService>();
  final WatchedService _watchedService = getIt<WatchedService>();
  final ImagePicker _imagePicker = ImagePicker();

  _ProfileVideoFilter _typeFilter = _ProfileVideoFilter.all;
  WatchStatus? _statusFilter;
  bool _pickingAvatar = false;

  String _pl(int n, String one, String few, String many) {
    if (n == 1) return '$n $one';
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return '$n $few';
    }
    return '$n $many';
  }

  Future<void> _pickAvatarFromGallery() async {
    if (_pickingAvatar) return;
    setState(() => _pickingAvatar = true);
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 88,
      );
      if (picked == null) return;

      final docsDir = await getApplicationDocumentsDirectory();
      final ext = picked.path.contains('.')
          ? picked.path.split('.').last.toLowerCase()
          : 'jpg';
      final safeExt = (ext.length <= 5 && ext.isNotEmpty) ? ext : 'jpg';
      final targetPath =
          '${docsDir.path}/profile_avatar_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      await File(picked.path).copy(targetPath);
      await _settingsService.setProfileAvatarPath(targetPath);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nie udało się wybrać zdjęcia z galerii.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _pickingAvatar = false);
      }
    }
  }

  Future<void> _resetAvatar() async {
    await _settingsService.setProfileAvatarPath(null);
  }

  Future<void> _editProfileName() async {
    final controller =
        TextEditingController(text: _settingsService.profileName);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16161C),
        title: const Text(
          'Nazwa profilu',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 28,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Wpisz nazwę profilu',
            hintStyle: const TextStyle(color: Colors.white38),
            counterStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0xFF0E0E12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
          onSubmitted: (val) => Navigator.of(ctx).pop(val),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Anuluj'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kPureVideoRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Zapisz'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null) {
      _settingsService.setProfileName(result);
    }
  }

  void _showAvatarOptions() {
    final hasCustomAvatar = _settingsService.profileAvatarPath != null;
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
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: Colors.white),
              title: const Text(
                'Wybierz zdjęcie z galerii',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAvatarFromGallery();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: Colors.white),
              title: const Text(
                'Zmień nazwę profilu',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _editProfileName();
              },
            ),
            if (hasCustomAvatar)
              ListTile(
                leading: const Icon(Icons.restore_rounded,
                    color: Colors.redAccent),
                title: const Text(
                  'Przywróć domyślną ikonę',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _resetAvatar();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  List<ProfileLibraryEntry> _applyFilters(List<ProfileLibraryEntry> items) {
    return items.where((item) {
      if (_statusFilter != null && item.status != _statusFilter) {
        return false;
      }
      return switch (_typeFilter) {
        _ProfileVideoFilter.movies => item.mediaType == WatchedMediaType.movie,
        _ProfileVideoFilter.series => item.mediaType == WatchedMediaType.series,
        _ProfileVideoFilter.anime => item.mediaType == WatchedMediaType.anime,
        _ProfileVideoFilter.all => true,
      };
    }).toList();
  }

  void _openCategory(String typeParam) {
    context.pushNamed(
      'profile_category',
      pathParameters: {'type': typeParam},
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final bool isWide = DeviceUtils.isWideLayout(context);
    final double hPad = isWide ? 32 : 16;
    final int crossAxisCount =
        width > 1100 ? 6 : (width > 760 ? 5 : (width > 560 ? 4 : 3));

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0D),
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'Profil',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 21,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Historia oglądania',
            icon: const Icon(Icons.history_rounded, color: Colors.white),
            onPressed: () => context.pushNamed('history'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SettingsListenable(
          builder: (context, _, __) {
            final favorites = _settingsService.getFavorites();
            final myList = _settingsService.getMyList();
            final profileName = _settingsService.profileName;
            return StreamBuilder<List<WatchedMovieModel>>(
              stream: _watchedService.watchedStream,
              builder: (context, snapshot) {
                final allWatched = snapshot.data ?? _watchedService.getAll();
                final library = buildProfileLibrary(
                  allWatched: allWatched,
                  settingsService: _settingsService,
                  watchedService: _watchedService,
                );
                int moviesCount = 0;
                int seriesCount = 0;
                int animeCount = 0;
                int watchingCount = 0;
                int completedCount = 0;
                int onHoldCount = 0;
                for (final e in library) {
                  switch (e.mediaType) {
                    case WatchedMediaType.movie:
                      moviesCount++;
                    case WatchedMediaType.series:
                      seriesCount++;
                    case WatchedMediaType.anime:
                      animeCount++;
                  }
                  switch (e.status) {
                    case WatchStatus.watching:
                      watchingCount++;
                    case WatchStatus.completed:
                      completedCount++;
                    case WatchStatus.onHold:
                      onHoldCount++;
                  }
                }
                int episodesCount = 0;
                for (final w in allWatched) {
                  episodesCount += w.episodes?.length ?? 0;
                }
                final summaryText =
                    '${_pl(library.length, 'tytuł', 'tytuły', 'tytułów')} • ${_pl(episodesCount, 'odcinek', 'odcinki', 'odcinków')} • ${myList.length} na liście';
                final filteredLibrary = _applyFilters(library);

                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 8),
                        child: _ProfileHeaderCard(
                          profileName: profileName,
                          summaryText: summaryText,
                          pickingAvatar: _pickingAvatar,
                          onTapAvatar: _showAvatarOptions,
                          onEditName: _editProfileName,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 4),
                        child: _StatsSection(
                          moviesCount: moviesCount,
                          seriesCount: seriesCount,
                          animeCount: animeCount,
                          onTapMovies: () => _openCategory('movies'),
                          onTapSeries: () => _openCategory('series'),
                          onTapAnime: () => _openCategory('anime'),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 10),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.favorite,
                              color: kPureVideoRed,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Ulubione',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _CountBadge(count: favorites.length),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: _HorizontalMovieStrip(
                        movies: favorites,
                        horizontalPadding: hPad,
                        emptyText:
                            'Kliknij serduszko przy filmie lub serialu, aby dodać go do ulubionych.',
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 10),
                        child: Row(
                          children: [
                            const Text(
                              'Moja lista',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _CountBadge(count: myList.length),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: _HorizontalMovieStrip(
                        movies: myList,
                        horizontalPadding: hPad,
                        emptyText: 'Brak zapisanych tytułów na Mojej liście.',
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'Biblioteka',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _CountBadge(count: filteredLibrary.length),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _FilterChipButton(
                                    label: 'Wszystkie (${library.length})',
                                    selected: _statusFilter == null,
                                    onTap: () =>
                                        setState(() => _statusFilter = null),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChipButton(
                                    label: 'Oglądane ($watchingCount)',
                                    selected:
                                        _statusFilter == WatchStatus.watching,
                                    onTap: () => setState(() =>
                                        _statusFilter = WatchStatus.watching),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChipButton(
                                    label: 'Ukończone ($completedCount)',
                                    selected:
                                        _statusFilter == WatchStatus.completed,
                                    onTap: () => setState(() =>
                                        _statusFilter = WatchStatus.completed),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChipButton(
                                    label: 'Wstrzymane ($onHoldCount)',
                                    selected:
                                        _statusFilter == WatchStatus.onHold,
                                    onTap: () => setState(() =>
                                        _statusFilter = WatchStatus.onHold),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _FilterChipButton(
                                    label: 'Wszystkie',
                                    selected:
                                        _typeFilter == _ProfileVideoFilter.all,
                                    onTap: () => setState(() =>
                                        _typeFilter = _ProfileVideoFilter.all),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChipButton(
                                    label: 'Filmy',
                                    selected: _typeFilter ==
                                        _ProfileVideoFilter.movies,
                                    onTap: () => setState(() => _typeFilter =
                                        _ProfileVideoFilter.movies),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChipButton(
                                    label: 'Seriale',
                                    selected: _typeFilter ==
                                        _ProfileVideoFilter.series,
                                    onTap: () => setState(() => _typeFilter =
                                        _ProfileVideoFilter.series),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChipButton(
                                    label: 'Anime',
                                    selected: _typeFilter ==
                                        _ProfileVideoFilter.anime,
                                    onTap: () => setState(() => _typeFilter =
                                        _ProfileVideoFilter.anime),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (filteredLibrary.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: hPad, vertical: 12),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF141419),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withAlpha(18),
                              ),
                            ),
                            child: const Text(
                              'Brak tytułów pasujących do wybranych filtrów.',
                              style: TextStyle(
                                  color: Colors.white54, fontSize: 13),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: hPad),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            childAspectRatio: 0.67,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 12,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = filteredLibrary[index];
                              final movie = item.movie;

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
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.black87,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              item.episodeOrTimeLabel!,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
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
                                            backgroundColor: Colors.black54,
                                            valueColor:
                                                const AlwaysStoppedAnimation<
                                                    Color>(kPureVideoRed),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                            childCount: filteredLibrary.length,
                          ),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  final String profileName;
  final String summaryText;
  final bool pickingAvatar;
  final VoidCallback onTapAvatar;
  final VoidCallback onEditName;

  const _ProfileHeaderCard({
    required this.profileName,
    required this.summaryText,
    required this.pickingAvatar,
    required this.onTapAvatar,
    required this.onEditName,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A1416), Color(0xFF121217)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withAlpha(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TvFocusable(
            borderRadius: BorderRadius.circular(999),
            onTap: onTapAvatar,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ProfileAvatar(
                  size: 88,
                  border: Border.all(
                    color: Colors.white.withAlpha(45),
                    width: 2,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: kPureVideoRed,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF121217),
                        width: 2,
                      ),
                    ),
                    child: pickingAvatar
                        ? const Padding(
                            padding: EdgeInsets.all(5),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.camera_alt_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: onEditName,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      profileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: Colors.white54,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            summaryText,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsSection extends StatelessWidget {
  final int moviesCount;
  final int seriesCount;
  final int animeCount;
  final VoidCallback onTapMovies;
  final VoidCallback onTapSeries;
  final VoidCallback onTapAnime;

  const _StatsSection({
    required this.moviesCount,
    required this.seriesCount,
    required this.animeCount,
    required this.onTapMovies,
    required this.onTapSeries,
    required this.onTapAnime,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.movie_outlined,
            label: 'Filmy',
            value: moviesCount,
            onTap: onTapMovies,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.tv_rounded,
            label: 'Seriale',
            value: seriesCount,
            onTap: onTapSeries,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.auto_awesome_outlined,
            label: 'Anime',
            value: animeCount,
            onTap: onTapAnime,
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  final VoidCallback onTap;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF141419),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withAlpha(20)),
        ),
        child: Column(
          children: [
            Icon(icon, color: kPureVideoRed, size: 22),
            const SizedBox(height: 6),
            Text(
              '$value',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HorizontalMovieStrip extends StatelessWidget {
  final List<MovieModel> movies;
  final double horizontalPadding;
  final String emptyText;

  const _HorizontalMovieStrip({
    required this.movies,
    required this.horizontalPadding,
    required this.emptyText,
  });

  @override
  Widget build(BuildContext context) {
    if (movies.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF141419),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withAlpha(18)),
          ),
          child: Text(
            emptyText,
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
      );
    }

    return SizedBox(
      height: 170,
      child: ListView.separated(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        scrollDirection: Axis.horizontal,
        itemCount: movies.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final m = movies[index];
          return SizedBox(
            width: 114,
            child: TvFocusable(
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.pushNamed(
                'movie_details_plain',
                extra: m,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: PosterImage(
                  url: m.imageUrl,
                  headers: m.imageHeaders,
                  fallbacks: m.fallbackPosterCandidates,
                  title: m.title,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;

  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipButton({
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
