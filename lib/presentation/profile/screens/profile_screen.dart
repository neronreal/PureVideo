import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:purevideo/core/services/backup_service.dart';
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

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SettingsService _settingsService = getIt<SettingsService>();
  final WatchedService _watchedService = getIt<WatchedService>();
  final BackupService _backupService = BackupService();
  final ImagePicker _imagePicker = ImagePicker();

  WatchStatus? _statusFilter;
  bool _pickingAvatar = false;
  bool _backupBusy = false;

  String _pl(int n, String one, String few, String many) {
    if (n == 1) return '$n $one';
    final mod10 = n % 10;
    final mod100 = n % 100;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return '$n $few';
    }
    return '$n $many';
  }

  Future<void> _exportBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final jsonStr = await _backupService.exportBackupJson();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';

      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Zapisz kopię zapasową PureVideo',
        fileName: 'purevideo_backup_$stamp.json',
        bytes: bytes,
      );

      if (savedPath != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Zapisano kopię zapasową.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Nie udało się wyeksportować kopii zapasowej.')),
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      Uint8List? bytes = picked.bytes;
      if (bytes == null && picked.path != null) {
        bytes = await File(picked.path!).readAsBytes();
      }
      if (bytes == null) {
        throw const FormatException('Nie można odczytać pliku.');
      }

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF16161C),
          title: const Text(
            'Przywrócić kopię zapasową?',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'Zastąpi obecny avatar, nick, ustawienia, statystyki oraz historię danymi z wybranego pliku.',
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
              child: const Text('Przywróć'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      final rawJson = utf8.decode(bytes);
      final restored = await _backupService.importBackupJson(rawJson);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Przywrócono kopię: ${_pl(restored.titlesCount, 'tytuł', 'tytuły', 'tytułów')}, ${_pl(restored.episodesCount, 'odcinek', 'odcinki', 'odcinków')}.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nieprawidłowy plik kopii zapasowej.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  void _showBackupSheet() {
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
              'Kopia zapasowa',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            ListTile(
              leading:
                  const Icon(Icons.upload_file_rounded, color: Colors.white),
              title: const Text(
                'Eksportuj dane do pliku',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Avatar, nick, statystyki, historia, listy i ustawienia',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportBackup();
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.download_rounded, color: Colors.white),
              title: const Text(
                'Importuj dane z pliku',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Przywraca zapisaną wcześniej kopię JSON',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _importBackup();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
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

  List<ProfileLibraryEntry> _applyStatusFilter(
      List<ProfileLibraryEntry> items) {
    if (_statusFilter == null) return items;
    return items.where((item) => item.status == _statusFilter).toList();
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
            tooltip: 'Kopia zapasowa',
            icon: _backupBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.import_export_rounded, color: Colors.white),
            onPressed: _backupBusy ? null : _showBackupSheet,
          ),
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
            final plannedList = _settingsService.getMyList();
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
                for (final e in library) {
                  switch (e.mediaType) {
                    case WatchedMediaType.movie:
                      moviesCount++;
                    case WatchedMediaType.series:
                      seriesCount++;
                    case WatchedMediaType.anime:
                      animeCount++;
                  }
                }
                int episodesCount = 0;
                for (final w in allWatched) {
                  episodesCount += w.episodes?.length ?? 0;
                }
                final summaryText =
                    '${_pl(library.length, 'tytuł', 'tytuły', 'tytułów')} • ${_pl(episodesCount, 'odcinek', 'odcinki', 'odcinków')} • ${_pl(plannedList.length, 'planowany', 'planowane', 'planowanych')}';
                final filteredLibrary = _applyStatusFilter(library);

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
                              'Planowane',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _CountBadge(count: plannedList.length),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: _HorizontalMovieStrip(
                        movies: plannedList,
                        horizontalPadding: hPad,
                        emptyText: 'Brak planowanych tytułów.',
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 12),
                        child: Row(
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
                            const Spacer(),
                            WatchStatusFilterMenu(
                              selectedStatus: _statusFilter,
                              onSelected: (next) =>
                                  setState(() => _statusFilter = next),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (filteredLibrary.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: hPad, vertical: 8),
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
                              'Brak tytułów w wybranym filtrze.',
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
