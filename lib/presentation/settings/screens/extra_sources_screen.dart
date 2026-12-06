import 'package:flutter/material.dart';
import 'package:purevideo/core/services/extra_sources_service.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/poster_image.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';

class ExtraSourcesScreen extends StatefulWidget {
  const ExtraSourcesScreen({super.key});

  @override
  State<ExtraSourcesScreen> createState() => _ExtraSourcesScreenState();
}

class _ExtraSourcesScreenState extends State<ExtraSourcesScreen> {
  static const Color _kNetflixRed = Color(0xFFE50914);

  final SettingsService _settings = getIt<SettingsService>();
  final ExtraSourcesService _extraSources = getIt<ExtraSourcesService>();

  Future<void> _showEditEntryDialog(ExtraMediaEntry entry) async {
    final savedSlots = <({int season, int episode, String url, String quality})>[];
    if (!entry.isSeries) {
      for (final l in entry.links) {
        savedSlots.add((season: 1, episode: 1, url: l.url, quality: l.quality));
      }
    } else {
      for (final s in entry.seasons) {
        for (final ep in s.episodes) {
          for (final l in ep.links) {
            savedSlots.add((
              season: s.number,
              episode: ep.number,
              url: l.url,
              quality: l.quality,
            ));
          }
        }
      }
    }

    var activeSlotIdx = 0;
    final initial = savedSlots.isNotEmpty
        ? savedSlots.first
        : (season: 1, episode: 1, url: '', quality: 'HEVC');

    final urlCtrl = TextEditingController(text: initial.url);
    final seasonCtrl = TextEditingController(text: initial.season.toString());
    final episodeCtrl = TextEditingController(text: initial.episode.toString());
    var selectedQuality = initial.quality.isNotEmpty ? initial.quality : 'HEVC';
    String? errMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final qualityItems = <String>[
            if (!const ['HEVC', '1080p', '720p', '480p']
                .contains(selectedQuality))
              selectedQuality,
            'HEVC',
            '1080p',
            '720p',
            '480p',
          ];
          return AlertDialog(
            backgroundColor: const Color(0xFF1A1A1A),
            title: Text(
              entry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (savedSlots.length > 1) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(savedSlots.length, (i) {
                        final slot = savedSlots[i];
                        final label = entry.isSeries
                            ? 'S${slot.season}E${slot.episode} (${slot.quality})'
                            : '${slot.quality} #${i + 1}';
                        return ChoiceChip(
                          label: Text(
                            label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          selected: i == activeSlotIdx,
                          selectedColor: _kNetflixRed,
                          onSelected: (_) {
                            setDlgState(() {
                              activeSlotIdx = i;
                              urlCtrl.text = slot.url;
                              seasonCtrl.text = slot.season.toString();
                              episodeCtrl.text = slot.episode.toString();
                              selectedQuality = slot.quality.isNotEmpty
                                  ? slot.quality
                                  : 'HEVC';
                              errMsg = null;
                            });
                          },
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                  ],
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
                    items: qualityItems
                        .map((q) => DropdownMenuItem(value: q, child: Text(q)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDlgState(() => selectedQuality = v);
                      }
                    },
                  ),
                  if (entry.isSeries) ...[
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
                      style:
                          const TextStyle(color: _kNetflixRed, fontSize: 12.5),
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
                onPressed: () async {
                  final rawUrl = urlCtrl.text.trim();
                  final err = ExtraSourcesService.validateVideoLinkUrl(rawUrl);
                  if (err != null) {
                    setDlgState(() => errMsg = err);
                    return;
                  }
                  final sNum = int.tryParse(seasonCtrl.text.trim()) ?? 1;
                  final eNum = int.tryParse(episodeCtrl.text.trim()) ?? 1;
                  final oldSlot = savedSlots.isNotEmpty
                      ? savedSlots[activeSlotIdx]
                      : null;
                  await _extraSources.updateLocalMediaLink(
                    entry: entry,
                    oldUrl: oldSlot?.url,
                    newUrl: rawUrl,
                    quality: selectedQuality,
                    oldSeasonNumber: oldSlot?.season ?? 1,
                    oldEpisodeNumber: oldSlot?.episode ?? 1,
                    newSeasonNumber: sNum < 1 ? 1 : sNum,
                    newEpisodeNumber: eNum < 1 ? 1 : eNum,
                  );
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Zapisano link ($selectedQuality)'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
                child: const Text('Zapisz'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteEntry(ExtraMediaEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Usunąć dodane źródło?'),
        content: Text(
          'Czy chcesz usunąć własne linki dla „${entry.title}”?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _extraSources.removeLocalMedia(entry.id);
    }
  }

  String _describeEntry(ExtraMediaEntry m) {
    if (!m.isSeries) {
      if (m.links.isEmpty) return 'Brak linków';
      return m.links.map((l) => '${l.quality} • ${l.hostBadge}').join(', ');
    }
    final parts = <String>[];
    for (final s in m.seasons) {
      for (final ep in s.episodes) {
        final quals = ep.links.map((l) => l.quality).join('/');
        parts.add('S${s.number}E${ep.number}${quals.isNotEmpty ? " ($quals)" : ""}');
      }
    }
    return parts.isEmpty ? 'Serial • brak odcinków' : parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Źródła dodatkowe'),
        centerTitle: true,
      ),
      body: SettingsListenable(
        builder: (context, _, __) {
          final enabled = _settings.extraSourcesEnabled;
          final localMedia = _extraSources.getLocalMedia();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: colorScheme.surfaceContainerHighest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SwitchListTile(
                  value: enabled,
                  title: const Text(
                    'Włącz Źródła dodatkowe',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Własne linki z cda.pl oraz vider.info dodawane przez „+” na stronie filmu lub serialu.',
                  ),
                  secondary: const Icon(Icons.extension_outlined),
                  onChanged: (val) {
                    _settings.setExtraSourcesEnabled(val);
                    _extraSources.notifyChanged();
                  },
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Dodane filmy i seriale (${localMedia.length})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 8),
              if (localMedia.isEmpty)
                Card(
                  color: colorScheme.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const ListTile(
                    leading: Icon(Icons.add_circle_outline),
                    title: Text('Brak dodanych filmów lub seriali'),
                    subtitle: Text(
                      'Wejdź w dowolny film lub serial i kliknij „+” w prawym górnym rogu, aby dodać link cda.pl lub vider.info.',
                    ),
                  ),
                )
              else
                ...localMedia.map((m) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: colorScheme.surfaceContainerHighest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      onTap: () => _showEditEntryDialog(m),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 44,
                          height: 62,
                          child: m.posterUrl.isNotEmpty
                              ? PosterImage(
                                  url: m.posterUrl,
                                  title: m.title,
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  color: Colors.black26,
                                  child: const Icon(Icons.movie_outlined),
                                ),
                        ),
                      ),
                      title: Text(
                        m.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        _describeEntry(m),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Usuń',
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                        ),
                        onPressed: () => _confirmDeleteEntry(m),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
