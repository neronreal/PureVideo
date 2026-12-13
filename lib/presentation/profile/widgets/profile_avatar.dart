import 'dart:io';

import 'package:flutter/material.dart';
import 'package:purevideo/core/services/settings_service.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:purevideo/presentation/global/widgets/purevideo_logo.dart';
import 'package:purevideo/presentation/settings/widgets/settings_listenable.dart';

class ProfileAvatar extends StatelessWidget {
  final double size;
  final BoxBorder? border;

  const ProfileAvatar({
    super.key,
    this.size = 28,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final settingsService = getIt<SettingsService>();
    return SettingsListenable(
      builder: (context, _, __) {
        final avatarPath = settingsService.profileAvatarPath;
        final avatarFile =
            (avatarPath != null && avatarPath.isNotEmpty) ? File(avatarPath) : null;
        final hasFile = avatarFile != null && avatarFile.existsSync();

        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: border,
            gradient: hasFile
                ? null
                : const LinearGradient(
                    colors: [kPureVideoRed, Color(0xFF7D0008)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
          ),
          child: hasFile
              ? ClipOval(
                  child: Image.file(
                    avatarFile,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _defaultIcon(),
                  ),
                )
              : _defaultIcon(),
        );
      },
    );
  }

  Widget _defaultIcon() {
    return Center(
      child: Icon(
        Icons.person_rounded,
        color: Colors.white,
        size: size * 0.57,
      ),
    );
  }
}
