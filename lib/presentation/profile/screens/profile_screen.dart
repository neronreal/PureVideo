import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/core/services/watched_service.dart';
import 'package:purevideo/core/utils/device_utils.dart';
import 'package:purevideo/data/models/watched_model.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/global/widgets/tv_focusable.dart';
import 'package:purevideo/presentation/profile/widgets/profile_avatar.dart';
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

  _ProfileVideoFilter _filter = _ProfileVideoFilter.all;
  bool _pickingAvatar = false;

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
    final controller = TextEditingController(text: _settingsService.profileName);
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

  List<WatchedMovieModel> _applyFilter(List<WatchedMovieModel> items) {
    if (_filter == _ProfileVideoFilter.all) return items;
    return items.where((item) {
      final type = WatchedService.classifyMediaType(item.movie);
      return switch (_filter) {
        _ProfileVideoFilter.movies => type == WatchedMediaType.movie,
        _ProfileVideoFilter.series => type == WatchedMediaType.series,
        _ProfileVideoFilter.anime => type == WatchedMediaType.anime,
        _ProfileVideoFilter.all => true,
      };
    }).toList();
  }

  String _mediaTypeBadge(WatchedMediaType type) {
    return switch (type) {
      WatchedMediaType.anime => 'ANIME',
      WatchedMediaType.series => 'SERIAL',
      WatchedMediaType.movie => 'FILM',
    };
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final bool isWide = DeviceUtils.isWideLayout(context);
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
          IconButton(
            tooltip: 'Konta serwisów',
            icon: const Icon(Icons.switch_account_outlined,
                color: Colors.white),
            onPressed: () => context.pushNamed('accounts'),
          ),
        ],
      ),
      body: SettingsListenable(
        builder: (context, _, __) {
          final myList = _settingsService.getMyList();
          final profileName = _settingsService.profileName;
          return StreamBuilder<List<WatchedMovieModel>>(
            stream: _watchedService.watchedStream,
            builder: (context, snapshot) {
              final allWatched =
                  (snapshot.data ?? _watchedService.getAll()).toList()
                    ..sort((a, b) => b.watchedAt.compareTo(a.watchedAt));
              final stats = _watchedService.getStats(allWatched);
              final filteredWatched = _applyFilter(allWatched);

              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 32 : 16,
                        16,
                        isWide ? 32 : 16,
                        8,
                      ),
                      child: _ProfileHeaderCard(
                        profileName: profileName,
                        stats: stats,
                        myListCount: myList.length,
                        pickingAvatar: _pickingAvatar,
                        onTapAvatar: _showAvatarOptions,
                        onEditName: _editProfileName,
                        onPickGallery: _pickAvatarFromGallery,
                        onOpenAccounts: () => context.pushNamed('accounts'),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 32 : 16,
                        12,
                        isWide ? 32 : 16,
                        4,
                      ),
                      child: _StatsSection(stats: stats),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 32 : 16,
                        20,
                        isWide ? 32 : 16,
                        10,
                      ),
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
                  if (myList.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: isWide ? 32 : 16),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF141419),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withAlpha(18),
                            ),
                          ),
                          child: const Text(
                            'Brak zapisanych tytułów na Mojej liście.',
                            style:
                                TextStyle(color: Colors.white54, fontSize: 13),
                          ),
                        ),
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 170,
                        child: ListView.separated(
                          padding: EdgeInsets.symmetric(
                              horizontal: isWide ? 32 : 16),
                          scrollDirection: Axis.horizontal,
                          itemCount: myList.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final m = myList[index];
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
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 32 : 16,
                        22,
                        isWide ? 32 : 16,
                        10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Wszystkie obejrzane',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _CountBadge(count: filteredWatched.length),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _FilterChipButton(
                                  label: 'Wszystkie (${allWatched.length})',
                                  selected: _filter == _ProfileVideoFilter.all,
                                  onTap: () => setState(
                                      () => _filter = _ProfileVideoFilter.all),
                                ),
                                const SizedBox(width: 8),
                                _FilterChipButton(
                                  label: 'Filmy (${stats.movies})',
                                  selected:
                                      _filter == _ProfileVideoFilter.movies,
                                  onTap: () => setState(() =>
                                      _filter = _ProfileVideoFilter.movies),
                                ),
                                const SizedBox(width: 8),
                                _FilterChipButton(
                                  label: 'Seriale (${stats.series})',
                                  selected:
                                      _filter == _ProfileVideoFilter.series,
                                  onTap: () => setState(() =>
                                      _filter = _ProfileVideoFilter.series),
                                ),
                                const SizedBox(width: 8),
                                _FilterChipButton(
                                  label: 'Anime (${stats.anime})',
                                  selected:
                                      _filter == _ProfileVideoFilter.anime,
                                  onTap: () => setState(() =>
                                      _filter = _ProfileVideoFilter.anime),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (filteredWatched.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: isWide ? 32 : 16, vertical: 16),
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
                            'Brak obejrzanych wideo w tej kategorii.',
                            style:
                                TextStyle(color: Colors.white54, fontSize: 13),
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                          horizontal: isWide ? 32 : 16),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          childAspectRatio: 0.67,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 12,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final item = filteredWatched[index];
                            final movie = item.toMovieModel();
                            final mediaType =
                                WatchedService.classifyMediaType(item.movie);
                            final lastEp = item.lastWatchedEpisode;
                            final int watchedSec = lastEp != null
                                ? lastEp.watchedEpisode.watchedTime
                                : item.watchedTime;
                            final double progress =
                                _watchedService.getProgress(item);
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
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          _mediaTypeBadge(mediaType),
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.4,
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
                                          borderRadius:
                                              BorderRadius.circular(4),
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
                            );
                          },
                          childCount: filteredWatched.length,
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  final String profileName;
  final WatchedStats stats;
  final int myListCount;
  final bool pickingAvatar;
  final VoidCallback onTapAvatar;
  final VoidCallback onEditName;
  final VoidCallback onPickGallery;
  final VoidCallback onOpenAccounts;

  const _ProfileHeaderCard({
    required this.profileName,
    required this.stats,
    required this.myListCount,
    required this.pickingAvatar,
    required this.onTapAvatar,
    required this.onEditName,
    required this.onPickGallery,
    required this.onOpenAccounts,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A1416), Color(0xFF121217)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withAlpha(24)),
      ),
      child: Row(
        children: [
          TvFocusable(
            borderRadius: BorderRadius.circular(999),
            onTap: onTapAvatar,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ProfileAvatar(
                  size: 76,
                  border: Border.all(
                    color: Colors.white.withAlpha(45),
                    width: 2,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 26,
                    height: 26,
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
                            size: 13,
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: onEditName,
                      borderRadius: BorderRadius.circular(999),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: Colors.white60,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${stats.totalTitles} tytułów • ${stats.episodes} odc. • $myListCount na liście',
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TvFocusable(
                      borderRadius: BorderRadius.circular(999),
                      onTap: onPickGallery,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: kPureVideoRed.withAlpha(220),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_library_outlined,
                                color: Colors.white, size: 15),
                            SizedBox(width: 6),
                            Text(
                              'Zmień avatar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    TvFocusable(
                      borderRadius: BorderRadius.circular(999),
                      onTap: onOpenAccounts,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withAlpha(28),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.switch_account_outlined,
                                color: Colors.white, size: 15),
                            SizedBox(width: 6),
                            Text(
                              'Konta serwisów',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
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
    );
  }
}

class _StatsSection extends StatelessWidget {
  final WatchedStats stats;

  const _StatsSection({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.movie_outlined,
            label: 'Filmy',
            value: stats.movies,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.tv_rounded,
            label: 'Seriale',
            value: stats.series,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.auto_awesome_outlined,
            label: 'Anime',
            value: stats.anime,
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

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
              color: Colors.white60,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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
