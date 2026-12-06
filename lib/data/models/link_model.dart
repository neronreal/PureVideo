import 'package:hive_flutter/adapters.dart';

part 'link_model.g.dart';

@HiveType(typeId: 2)
class HostLink {
  @HiveField(0)
  final String lang;

  @HiveField(1)
  final String quality;

  @HiveField(2)
  final String url;

  final String? sourceName;

  const HostLink({
    required this.lang,
    required this.quality,
    required this.url,
    this.sourceName,
  });

  @override
  String toString() {
    return 'HostLink(url: $url, lang: $lang, quality: $quality, sourceName: $sourceName)';
  }

  HostLink copyWith({
    String? lang,
    String? quality,
    String? url,
    String? sourceName,
  }) {
    return HostLink(
      lang: lang ?? this.lang,
      quality: quality ?? this.quality,
      url: url ?? this.url,
      sourceName: sourceName ?? this.sourceName,
    );
  }
}
