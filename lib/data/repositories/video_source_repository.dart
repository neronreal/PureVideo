import 'package:flutter/rendering.dart';
import 'package:purevideo/di/injection_container.dart';
import 'package:hive/hive.dart';
import 'package:purevideo/core/services/resolve_url_service.dart';
import 'package:purevideo/data/models/movie_model.dart';

@HiveType(typeId: 3)
class VideoSource {
  @HiveField(0)
  final String url;
  @HiveField(1)
  final String lang;
  @HiveField(2)
  final String quality;
  @HiveField(3)
  final String host;
  @HiveField(4)
  final Map<String, String>? headers;
  final String? audioUrl;
  final String? sourceName;

  const VideoSource({
    required this.url,
    required this.lang,
    required this.quality,
    required this.host,
    this.headers,
    this.audioUrl,
    this.sourceName,
  });

  VideoSource copyWith({
    String? url,
    String? lang,
    String? quality,
    String? host,
    Map<String, String>? headers,
    String? audioUrl,
    String? sourceName,
  }) {
    return VideoSource(
      url: url ?? this.url,
      lang: lang ?? this.lang,
      quality: quality ?? this.quality,
      host: host ?? this.host,
      headers: headers ?? this.headers,
      audioUrl: audioUrl ?? this.audioUrl,
      sourceName: sourceName ?? this.sourceName,
    );
  }

  String? get knownQuality {
    final q = quality.trim();
    if (q.isEmpty || q.toUpperCase() == 'HD') return null;
    return q;
  }

  bool get isLowQuality {
    final q = '$quality $host'.toLowerCase();
    return q.contains('480') ||
        q.contains('360') ||
        q.contains('240') ||
        RegExp(r'\bsd\b').hasMatch(q);
  }

  String formatPickerTitle(int idx) {
    final cleanHost = host
        .replaceAll('(Web)', '')
        .replaceAll(
          RegExp(
            r'\s*\((?:2160p|1440p|1080p|900p|720p|480p|360p|240p|4k|uhd|fhd|hd|sd|auto|hls)\)',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    final hostLabel = cleanHost.isNotEmpty ? cleanHost : 'Wideo';
    final src = sourceName?.trim() ?? '';
    if (src.isNotEmpty) {
      return '$src • $hostLabel';
    }
    return 'Link #${idx + 1} • $hostLabel';
  }

  @override
  String toString() {
    return 'VideoSource(url: $url, lang: $lang, quality: $quality, host: $host, headers: $headers, audioUrl: $audioUrl, sourceName: $sourceName)';
  }
}

class VideoSourceRepository {
  late final ResolveUrlService _resolveService;

  VideoSourceRepository() {
    _initialize();
  }

  void _initialize() {
    _resolveService = getIt<ResolveUrlService>();
  }

  Future<MovieDetailsModel> scrapeVideoUrls(MovieDetailsModel movie) async {
    if (movie.videoUrls == null) return movie;

    final results = await _resolveService.resolve(movie.videoUrls ?? []);

    debugPrint('Resolved video sources: $results');

    return movie.copyWith(directUrls: results);
  }
}
