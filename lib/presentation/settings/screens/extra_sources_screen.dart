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
  final SettingsService _settings = getIt<SettingsService>();
  final ExtraSourcesService _extraSources = getIt<ExtraSourcesService>();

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
                      onTap: () => _confirmDeleteEntry(m),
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
