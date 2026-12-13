import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String _version = '';
  int _versionClickCount = 0;
  final int _requiredClicks = 7;
  final SettingsService _settingsService = getIt();

  @override
  void initState() {
    super.initState();
    _initPackageInfo();
  }

  Future<void> _initPackageInfo() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _version = _formatDisplayVersion(info.version);
    });
  }

  String _formatDisplayVersion(String raw) {
    final parts = raw.split('.');
    if (parts.length == 3 && parts[0] == '1' && parts[1] == '0') {
      return '1.0${parts[2]}';
    }
    return raw;
  }

  void _handleVersionTap() {
    setState(() {
      _versionClickCount++;
      if (_versionClickCount >= _requiredClicks) {
        _versionClickCount = 0;
        _toggleDeveloperMode();
      }
    });
  }

  Future<void> _toggleDeveloperMode() async {
    final currentValue = _settingsService.isDeveloperMode;
    _settingsService.setDeveloperMode(!currentValue);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Tryb deweloperski ${!currentValue ? 'włączony' : 'wyłączony'}!'),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );

    if (mounted) {
      GoRouter.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('O aplikacji'),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 24),
                const Hero(
                  tag: 'app_logo',
                  child: PureVideoMark(
                    size: 112,
                    withDarkTile: true,
                  ),
                ),
                const SizedBox(height: 20),
                const PureVideoWordmark(height: 32),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _handleVersionTap,
                  child: Column(
                    children: [
                      Text(
                        'Fork by @neronreal',
                        style: textTheme.bodyLarge?.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _version.isNotEmpty ? 'Wersja v$_version' : '',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                _buildInfoSection(context),
                const SizedBox(height: 20),
                _buildLicenseSection(context),
                const SizedBox(height: 20),
                _buildCreatorsSection(context),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.titleLarge),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoSection(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return _buildSectionCard(
      context,
      title: 'O PureVideo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PureVideo to wieloplatformowa aplikacja mobilna do streamingu filmów i seriali, zbudowana przy użyciu frameworka Flutter.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Aplikacja agreguje treści z różnych źródeł internetowych, zapewniając bogaty wybór filmów i seriali w jednym miejscu.',
            style: textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  Future<void> _openCreatorUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {}
    }
  }

  Widget _buildCreatorsSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    const creators = [
      (
        name: 'majusss',
        role: 'Twórca PureVideo',
        desc: 'Architektura bazowa aplikacji, wbudowany odtwarzacz, obsługa kont i historia oglądania.',
        avatar: 'assets/avatars/majusss.png',
        url: 'https://github.com/majusss',
      ),
      (
        name: 'xxXigmatXxx',
        role: 'Twórca forka bazowego',
        desc: 'Interfejs pod telefon i Android TV, natywne resolvery w Darcie, Źródła dodatkowe, mechanizm OTA.',
        avatar: 'assets/avatars/xxxigmatxxx.png',
        url: 'https://github.com/xxXigmatXxx',
      ),
      (
        name: 'neronreal',
        role: 'Twórca PureVideo - Continued',
        desc: 'Utrzymanie i rozwój projektu, poprawki odtwarzania Byse/CDA/VK, integracja Bajeczki24.',
        avatar: 'assets/avatars/neronreal.png',
        url: 'https://codefloe.com/neronreal',
      ),
    ];

    return _buildSectionCard(
      context,
      title: 'Twórcy',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < creators.length; i++) ...[
            if (i > 0)
              Divider(
                height: 22,
                color: colorScheme.onSurface.withValues(alpha: 0.08),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openCreatorUrl(creators[i].url),
                    child: ClipOval(
                      child: Image.asset(
                        creators[i].avatar,
                        width: 42,
                        height: 42,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          color: const Color(0xFFE50914).withValues(alpha: 0.16),
                          child: Text(
                            creators[i].name.substring(0, 1).toUpperCase(),
                            style: textTheme.titleSmall?.copyWith(
                              color: const Color(0xFFE50914),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _openCreatorUrl(creators[i].url),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                creators[i].name,
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                Icons.open_in_new_rounded,
                                size: 14,
                                color: colorScheme.onSurface.withValues(alpha: 0.45),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        creators[i].role,
                        style: textTheme.labelMedium?.copyWith(
                          color: const Color(0xFFE50914),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        creators[i].desc,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLicenseSection(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return _buildSectionCard(
      context,
      title: 'Licencja',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PureVideo jest aplikacją open source udostępnioną na licencji GPL v3 (GNU General Public License version 3).',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Kod źródłowy jest dostępny na GitHub. Możesz używać, modyfikować i rozpowszechniać tę aplikację zgodnie z warunkami licencji GPL v3.',
            style: textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
