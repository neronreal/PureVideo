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

class _ExtraTileSlot {
  final ExtraMediaEntry entry;
  final int season;
  final int episode;
  final ExtraMediaLink? link;

  const _ExtraTileSlot({
    required this.entry,
    required this.season,
    required this.episode,
    required this.link,
  });

  String get displayTitle => entry.isSeries && link != null
      ? '${entry.title} • S${season}E$episode'
      : entry.title;

  String get displaySubtitle => link != null
      ? '${link!.quality} • ${link!.hostBadge}'
      : 'Brak linków';
}

class _ExtraSourcesScreenState extends State<ExtraSourcesScreen> {
  static const Color _kNetflixRed = Color(0xFFE50914);

  final SettingsService _settings = getIt<SettingsService>();
  final ExtraSourcesService _extraSources = getIt<ExtraSourcesService>();

  List<_ExtraTileSlot> _flattenEntries(List<ExtraMediaEntry> entries) {
    final slots = <_ExtraTileSlot>[];
    for (final m in entries) {
      if (!m.isSeries) {
        if (m.links.isEmpty) {
          slots.add(_ExtraTileSlot(entry: m, season: 1, episode: 1, link: null));
        } else {
          for (final l in m.links) {
            slots.add(_ExtraTileSlot(entry: m, season: 1, episode: 1, link: l));
          }
        }
      } else {
        var added = false;
        for (final s in m.seasons) {
          for (final ep in s.episodes) {
            for (final l in ep.links) {
              slots.add(_ExtraTileSlot(
                entry: m,
                season: s.number,
                episode: ep.number,
                link: l,
              ));
              added = true;
            }
          }
        }
        if (!added) {
          slots.add(_ExtraTileSlot(entry: m, season: 1, episode: 1, link: null));
        }
      }
    }
    return slots;
  }

  Future<void> _showEditSlotDialog(_ExtraTileSlot slot) async {
    final entry = slot.entry;
    final urlCtrl = TextEditingController(text: slot.link?.url ?? '');
    final seasonCtrl = TextEditingController(text: slot.season.toString());
    final episodeCtrl = TextEditingController(text: slot.episode.toString());
    final initialQuality = slot.link?.quality ?? 'HEVC';
    var selectedQuality = initialQuality.isNotEmpty ? initialQuality : 'HEVC';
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
              slot.displayTitle,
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
                  await _extraSources.updateLocalMediaLink(
                    entry: entry,
                    oldUrl: slot.link?.url,
                    newUrl: rawUrl,
                    quality: selectedQuality,
                    oldSeasonNumber: slot.season,
                    oldEpisodeNumber: slot.episode,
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

  Future<void> _confirmDeleteSlot(_ExtraTileSlot slot) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Usunąć dodane źródło?'),
        content: Text(
          'Czy chcesz usunąć własny link dla „${slot.displayTitle}”?',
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
      if (slot.link == null) {
        await _extraSources.removeLocalMedia(slot.entry.id);
      } else {
        await _extraSources.removeLocalMediaLink(
          entry: slot.entry,
          url: slot.link!.url,
          seasonNumber: slot.season,
          episodeNumber: slot.episode,
        );
      }
    }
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
          final slots = _flattenEntries(_extraSources.getLocalMedia());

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
                'Dodane filmy i seriale (${slots.length})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 8),
              if (slots.isEmpty)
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
                ...slots.map((slot) {
                  final m = slot.entry;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: colorScheme.surfaceContainerHighest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      onTap: () => _showEditSlotDialog(slot),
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
                        slot.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        slot.displaySubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Usuń',
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                        ),
                        onPressed: () => _confirmDeleteSlot(slot),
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
