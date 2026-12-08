import 'package:flutter/material.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/settings/widgets/settings_item.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';
import 'package:purevideo/presentation/settings/widgets/settings_section.dart';

class PlayerSettingsScreen extends StatefulWidget {
  const PlayerSettingsScreen({super.key});

  @override
  State<PlayerSettingsScreen> createState() => _PlayerSettingsScreenState();
}

class _PlayerSettingsScreenState extends State<PlayerSettingsScreen> {
  final SettingsService _settingsService = getIt<SettingsService>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Odtwarzacz'),
        centerTitle: true,
      ),
      body: SettingsListenable(
        builder: (context, _, __) {
          return ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              SettingsSection(
                title: 'Interfejs odtwarzacza',
                items: [
                  SettingsItem(
                    icon: Icons.tune_rounded,
                    title: 'Suwaki jasności i głośności',
                    subtitle: _settingsService.showPlayerSideSliders
                        ? 'Widoczne po bokach odtwarzacza'
                        : 'Ukryte po bokach odtwarzacza',
                    onTap: () {
                      _settingsService.setShowPlayerSideSliders(
                        !_settingsService.showPlayerSideSliders,
                      );
                    },
                    trailing: ExcludeFocus(
                      child: Switch(
                        value: _settingsService.showPlayerSideSliders,
                        onChanged: (value) {
                          _settingsService.setShowPlayerSideSliders(value);
                        },
                      ),
                    ),
                  ),
                  SettingsItem(
                    icon: Icons.skip_next_rounded,
                    title: 'Przycisk „Następny odcinek”',
                    subtitle: _settingsService.showNextEpisodeButton
                        ? 'Widoczny na górnym pasku odtwarzacza'
                        : 'Ukryty na górnym pasku odtwarzacza',
                    onTap: () {
                      _settingsService.setShowNextEpisodeButton(
                        !_settingsService.showNextEpisodeButton,
                      );
                    },
                    trailing: ExcludeFocus(
                      child: Switch(
                        value: _settingsService.showNextEpisodeButton,
                        onChanged: (value) {
                          _settingsService.setShowNextEpisodeButton(value);
                        },
                      ),
                    ),
                  ),
                  SettingsItem(
                    icon: Icons.forward_10_rounded,
                    title: 'Przyciski -10s i +10s',
                    subtitle: _settingsService.showPlayerSeekButtons
                        ? 'Widoczne na środku odtwarzacza'
                        : 'Ukryte na środku odtwarzacza',
                    onTap: () {
                      _settingsService.setShowPlayerSeekButtons(
                        !_settingsService.showPlayerSeekButtons,
                      );
                    },
                    trailing: ExcludeFocus(
                      child: Switch(
                        value: _settingsService.showPlayerSeekButtons,
                        onChanged: (value) {
                          _settingsService.setShowPlayerSeekButtons(value);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
