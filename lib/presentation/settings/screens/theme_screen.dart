import 'package:flutter/material.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/settings/widgets/settings_item.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';
import 'package:purevideo/presentation/settings/widgets/settings_section.dart';

class ThemeScreen extends StatefulWidget {
  const ThemeScreen({super.key});

  @override
  State<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends State<ThemeScreen> {
  final SettingsService _settingsService = getIt<SettingsService>();

  Future<void> _selectAppIcon(String key, String displayName) async {
    await _settingsService.setAppIcon(key);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Zmieniono ikonę aplikacji na: $displayName (zmiana na ekranie głównym może potrwać kilka sekund)',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildIconRadio({
    required String value,
    required String groupValue,
    required String displayName,
    required Widget badge,
  }) {
    return ExcludeFocus(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge,
          const SizedBox(width: 4),
          Radio<String>(
            value: value,
            groupValue: groupValue,
            activeColor: kPureVideoRed,
            onChanged: (val) {
              if (val != null) {
                _selectAppIcon(val, displayName);
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Motywy'),
        centerTitle: true,
      ),
      body: SettingsListenable(
        builder: (context, box, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsSection(
                  title: 'Styl interfejsu',
                  items: [
                    SettingsItem(
                      icon: Icons.movie_filter_outlined,
                      title: 'Netflix',
                      subtitle:
                          'Ciemny motyw kinowy z dużym banerem polecanych, kategoriami i sekcją „Ostatnio oglądane”',
                      onTap: () {
                        setState(() {
                          _settingsService.setUiStyle('netflix');
                        });
                      },
                      trailing: ExcludeFocus(
                        child: Radio<String>(
                          value: 'netflix',
                          groupValue: 'netflix',
                          activeColor: kPureVideoRed,
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _settingsService.setUiStyle(val);
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SettingsSection(
                  title: 'Ikona aplikacji',
                  items: [
                    SettingsItem(
                      icon: Icons.apps_rounded,
                      title: 'PureVideo',
                      subtitle: 'Domyślna ikona',
                      onTap: () => _selectAppIcon('default', 'PureVideo'),
                      trailing: _buildIconRadio(
                        value: 'default',
                        groupValue: 'default',
                        displayName: 'PureVideo',
                        badge: const PureVideoMark(
                          size: 36,
                          withDarkTile: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
