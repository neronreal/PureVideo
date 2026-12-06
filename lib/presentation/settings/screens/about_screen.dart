import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:go_router/go_router.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  PackageInfo _packageInfo = PackageInfo(
    appName: 'PureVideo',
    packageName: 'io.github.majusss.purevideo',
    version: '0.0.0',
    buildNumber: '0',
  );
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
    setState(() {
      _packageInfo = info;
    });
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
      body: SingleChildScrollView(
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
                      'Wersja ${_packageInfo.version} (${_packageInfo.buildNumber})',
                      style: textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Fork by @neronreal',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              _buildInfoSection(context),
              const SizedBox(height: 24),
              _buildLicenseSection(context),
              const SizedBox(height: 24),
              Text(
                'majusss 2025',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'O PureVideo',
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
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
      ),
    );
  }

  Widget _buildLicenseSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Licencja',
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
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
      ),
    );
  }
}
