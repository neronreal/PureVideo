import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html;
import 'package:purevideo/core/services/webview_service.dart';
import 'package:purevideo/core/utils/supported_enum.dart';
import 'package:purevideo/data/models/link_model.dart';
import 'package:purevideo/data/models/movie_model.dart';
import 'package:purevideo/data/repositories/movie_repository.dart';

class BajeczkiMovieRepository implements MovieRepository {
  static const String siteBaseUrl = 'https://bajeczki24.pl';
  static const String searchApiUrl =
      'https://api.bajeczki24.pl/radar/v1/multi-search';
  static const String _searchBearerToken =
      '118b6cd0fd246c02d4fe6465a1e5c16d7ce09fb67935180da44a060db68855c2';

  static const int moviesCategoryId = 1924;
  static const int trailerCategoryId = 6143;

  static final Dio _apiDio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 15),
    headers: {
      'User-Agent': WebViewService.cleanUserAgent,
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $_searchBearerToken',
      'Origin': siteBaseUrl,
      'Referer': '$siteBaseUrl/',
      'Accept': 'application/json',
    },
  ));

  static final Dio _webDio = Dio(BaseOptions(
    baseUrl: siteBaseUrl,
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 15),
    headers: {
      'User-Agent': WebViewService.cleanUserAgent,
      'Referer': '$siteBaseUrl/',
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    },
  ));

  // Helpers retained for CustomMovieRepository / CustomSearchRepository compatibility.
  static bool isTrailerOrPromo(String rawTitle, [List<int> catIds = const []]) {
    if (catIds.contains(trailerCategoryId) || catIds.contains(6947)) {
      return true;
    }
    final lower = rawTitle.toLowerCase();
    return lower.contains('zwiastun') ||
        lower.contains('trailer') ||
        lower.contains('zapowied') ||
        lower.contains('teaser') ||
        lower.contains('wraca!!!');
  }

  static String decodeHtmlText(String raw) {
    if (raw.isEmpty) return '';
    try {
      return (html.parseFragment(raw).text ?? raw)
          .replaceAll('\u00a0', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    } catch (_) {
      return raw.trim();
    }
  }

  static String extractLanguageFromTitle(String rawTitle) {
    final lower = rawTitle.toLowerCase();
    if (lower.contains('dubbing')) return 'Dubbing PL';
    if (lower.contains('lektor')) return 'Lektor PL';
    if (lower.contains('napisy') || lower.contains('plsub')) return 'Napisy PL';
    return 'PL';
  }

  static String cleanDisplayTitle(String rawTitle) {
    var t = decodeHtmlText(rawTitle);
    t = t
        .replaceAll(
          RegExp(
            r'\[(?:lektor|dubbing|napisy|pl|plsub|hd|fhd|cam)[^\]]*\]',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+PLSUB\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.contains(' / ')) {
      t = t.split(' / ').first.trim();
    }
    if (t.contains(' – ')) {
      final first = t.split(' – ').first.trim();
      if (first.length >= 3) t = first;
    }
    return t;
  }

  static String extractFeaturedPoster(Map post) {
    try {
      final embedded = post['_embedded'];
      if (embedded is Map) {
        final media = embedded['wp:featuredmedia'];
        if (media is List && media.isNotEmpty && media.first is Map) {
          final src = (media.first['source_url'] ?? '').toString().trim();
          if (src.startsWith('http') && !src.contains('thumbnail-default')) {
            return src;
          }
        }
      }
    } catch (_) {}
    return '';
  }

  static List<HostLink> extractEmbedLinks(
    String contentHtml, {
    String lang = 'PL',
  }) {
    if (contentHtml.trim().isEmpty) return const [];
    final out = <HostLink>[];
    final seen = <String>{};

    void addUrl(String rawUrl) {
      var u = rawUrl.trim();
      if (u.startsWith('//')) u = 'https:$u';
      if (!u.startsWith('http')) return;
      final lower = u.toLowerCase();
      if (lower.contains('bajeczki.org') ||
          lower.contains('bajeczki24.pl') ||
          lower.contains('youtube.com') ||
          lower.contains('youtu.be') ||
          lower.contains('highperform') ||
          lower.contains('doubleclick') ||
          lower.contains('googletagmanager') ||
          lower.contains('googlesyndication') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif') ||
          lower.endsWith('.js') ||
          lower.endsWith('.css')) {
        return;
      }
      if (!seen.add(u)) return;
      out.add(HostLink(url: u, lang: lang, quality: 'HD'));
    }

    final iframeMatches = RegExp(
      r'''<iframe[^>]+(?:src|data-src)=["']([^"']+)["']''',
      caseSensitive: false,
    ).allMatches(contentHtml);
    for (final m in iframeMatches) {
      addUrl(m.group(1) ?? '');
    }

    final sourceMatches = RegExp(
      r'''<source[^>]+src=["']([^"']+)["']''',
      caseSensitive: false,
    ).allMatches(contentHtml);
    for (final m in sourceMatches) {
      addUrl(m.group(1) ?? '');
    }

    if (out.isEmpty) {
      final rawUrls = RegExp(
        r'''https?://(?:bysesukior\.com|byse[^\s/"']*\.[^\s/"']+|ebd\.cda\.pl|goodstream\.vip|voe\.sx|dood\.|lulustream\.|vidmoly\.|streamtape\.|mixdrop\.)[^\s"'<>]+''',
        caseSensitive: false,
      ).allMatches(contentHtml);
      for (final m in rawUrls) {
        addUrl(m.group(0) ?? '');
      }
    }

    return out;
  }

  static int? parseEpisodeNumber(String title, int fallbackIndex) {
    final m1 = RegExp(r'S\d+E(\d+)', caseSensitive: false).firstMatch(title);
    if (m1 != null) return int.tryParse(m1.group(1)!);
    final m2 = RegExp(
      r'(?:^|\s)(?:E|Odcinek|Odc\.?)\s*0*(\d+)',
      caseSensitive: false,
    ).firstMatch(title);
    if (m2 != null) return int.tryParse(m2.group(1)!);
    return fallbackIndex;
  }

  static String normalizeSitePath(String rawUrl) {
    var u = rawUrl.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('http://') || u.startsWith('https://')) {
      u = Uri.tryParse(u)?.path ?? '';
    }
    if (u.isEmpty) return '';
    if (!u.startsWith('/')) u = '/$u';
    if (!u.endsWith('/')) u = '$u/';
    return u;
  }

  static String buildPosterUrl(String? rawPosterPath) {
    final p = (rawPosterPath ?? '').trim();
    if (p.isEmpty) return '';
    if (p.startsWith('http://') || p.startsWith('https://')) return p;
    if (p.startsWith('//')) return 'https:$p';
    if (p.startsWith('/')) return '$siteBaseUrl$p';
    return '$siteBaseUrl/images/v1/format=auto,quality=75,fit=cover,w=300,h=450/$p';
  }

  static ServiceMovieModel? _hitToServiceMovie(
    Map hit, {
    required bool isShowIndex,
  }) {
    final path = normalizeSitePath((hit['path'] ?? '').toString());
    final title = decodeHtmlText((hit['title'] ?? '').toString());
    if (path.isEmpty || title.isEmpty) return null;

    final cats = (hit['categories'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    final String category;
    if (path.startsWith('/bajki/')) {
      category = cats.isNotEmpty ? 'Bajki, ${cats.join(', ')}' : 'Bajki';
    } else if (isShowIndex || path.startsWith('/seriale/')) {
      category = cats.isNotEmpty ? 'Seriale, ${cats.join(', ')}' : 'Seriale';
    } else {
      category = cats.isNotEmpty ? cats.join(', ') : 'Filmy';
    }

    return ServiceMovieModel(
      service: SupportedService.bajeczki,
      url: path,
      title: title,
      imageUrl: buildPosterUrl(hit['posterPath']?.toString()),
      category: category,
    );
  }

  /// Queries Meilisearch indexes (`tv-shows-v2` and `movies-v2`) on bajeczki24.pl.
  static Future<List<ServiceMovieModel>> queryCatalog({
    required String query,
    int moviesLimit = 250,
    int showsLimit = 100,
    bool sortByPublishedAt = false,
  }) async {
    try {
      final isSearch = query.trim().isNotEmpty;
      final resp = await _apiDio.post(
        searchApiUrl,
        data: {
          'queries': [
            {
              'indexUid': 'tv-shows-v2',
              'q': query,
              'limit': showsLimit,
              if (isSearch) 'attributesToSearchOn': const ['title'],
              if (isSearch) 'matchingStrategy': 'all',
            },
            {
              'indexUid': 'movies-v2',
              'q': query,
              'limit': moviesLimit,
              if (isSearch) 'attributesToSearchOn': const ['title'],
              if (isSearch) 'matchingStrategy': 'all',
            },
          ],
        },
      );

      final data = resp.data;
      if (data is! Map || data['results'] is! List) return const [];

      final collected = <({ServiceMovieModel model, DateTime? publishedAt})>[];
      final seenPaths = <String>{};

      for (final block in (data['results'] as List)) {
        if (block is! Map) continue;
        final isShowIndex = block['indexUid'] == 'tv-shows-v2';
        final hits = block['hits'];
        if (hits is! List) continue;
        for (final rawHit in hits) {
          if (rawHit is! Map) continue;
          final model = _hitToServiceMovie(rawHit, isShowIndex: isShowIndex);
          if (model == null || !seenPaths.add(model.url)) continue;
          final publishedAt = sortByPublishedAt
              ? DateTime.tryParse((rawHit['publishedAt'] ?? '').toString())
              : null;
          collected.add((model: model, publishedAt: publishedAt));
        }
      }

      if (sortByPublishedAt) {
        collected.sort((a, b) {
          final da = a.publishedAt;
          final db = b.publishedAt;
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
      }

      return collected.map((e) => e.model).toList();
    } catch (e) {
      debugPrint('Bajeczki24 queryCatalog error ($query): $e');
      return const [];
    }
  }

  @override
  Future<List<ServiceMovieModel>> getMovies() {
    return queryCatalog(
      query: '',
      moviesLimit: 250,
      showsLimit: 100,
      sortByPublishedAt: true,
    );
  }

  int? _extractSubNumber(String href, String parentPath) {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return null;
    final rel = RegExp(r'^(\d+)/?$').firstMatch(trimmed);
    if (rel != null) return int.tryParse(rel.group(1)!);
    final normalized = normalizeSitePath(trimmed);
    if (normalized.startsWith(parentPath)) {
      final tail = normalized.substring(parentPath.length);
      final abs = RegExp(r'^(\d+)/$').firstMatch(tail);
      if (abs != null) return int.tryParse(abs.group(1)!);
    }
    return null;
  }

  Future<SeasonModel?> _fetchSeason(int seasonNum, String seasonPath) async {
    try {
      final resp = await _webDio.get<String>(seasonPath);
      final htmlStr = resp.data ?? '';
      if (htmlStr.isEmpty) return null;
      final doc = html.parse(htmlStr);

      final anchors = doc.querySelectorAll('main a[href]');
      final candidates =
          anchors.isNotEmpty ? anchors : doc.querySelectorAll('a[href]');

      final epMap = <int, EpisodeModel>{};
      for (final a in candidates) {
        final href = a.attributes['href'] ?? '';
        final epNum = _extractSubNumber(href, seasonPath);
        if (epNum == null || epMap.containsKey(epNum)) continue;

        final rawTitle = decodeHtmlText(a.querySelector('h3')?.text ?? '');
        var cleanTitle =
            rawTitle.replaceFirst(RegExp(r'^\d+\.\s*'), '').trim();
        if (cleanTitle.isEmpty) {
          cleanTitle = 'Odcinek $epNum';
        }

        epMap[epNum] = EpisodeModel(
          title: cleanTitle,
          number: epNum,
          url: '$seasonPath$epNum/',
          videoUrls: null,
        );
      }

      if (epMap.isEmpty) return null;
      final episodes = epMap.values.toList()
        ..sort((a, b) => a.number.compareTo(b.number));
      return SeasonModel(number: seasonNum, episodes: episodes);
    } catch (e) {
      debugPrint('Bajeczki24 _fetchSeason($seasonPath) error: $e');
      return null;
    }
  }

  String _extractPagePoster(dynamic doc) {
    for (final img in doc.querySelectorAll('main img[src], img[alt^="Plakat"]')) {
      final src = (img.attributes['src'] ?? '').trim();
      if (src.contains('/images/v1/') && !src.contains('w=480,h=270')) {
        return buildPosterUrl(src);
      }
    }
    final ogImg =
        (doc.querySelector('meta[property="og:image"]')?.attributes['content'] ??
                '')
            .trim();
    return buildPosterUrl(ogImg);
  }

  String _extractPageDescription(dynamic doc) {
    final folded = decodeHtmlText(
      doc.querySelector('#folded-text-content')?.text ?? '',
    );
    if (folded.isNotEmpty) return folded;

    var metaDesc =
        (doc.querySelector('meta[name="description"]')?.attributes['content'] ??
                '')
            .trim();
    metaDesc = metaDesc
        .replaceFirst(
          RegExp(r'\s*(?:Oglądaj online|Wszystkie odcinki).*$',
              caseSensitive: false),
          '',
        )
        .trim();
    return metaDesc.isNotEmpty ? metaDesc : 'Brak opisu';
  }

  @override
  Future<ServiceMovieDetailsModel> getMovieDetails(String url) async {
    final path = normalizeSitePath(url);
    if (path.isEmpty) {
      throw Exception('Nieprawidłowy adres bajeczki24.pl');
    }

    final resp = await _webDio.get<String>(path);
    final rawHtml = resp.data ?? '';
    if (rawHtml.isEmpty) {
      throw Exception('Pusta odpowiedź bajeczki24.pl dla $path');
    }

    final doc = html.parse(rawHtml);

    var title = decodeHtmlText(doc.querySelector('h1')?.text ?? '');
    if (title.isEmpty) {
      title = decodeHtmlText(
        doc.querySelector('meta[property="og:title"]')?.attributes['content'] ??
            '',
      ).split('|').first.trim();
    }
    if (title.isEmpty) title = 'Brak tytułu';

    final description = _extractPageDescription(doc);
    final imageUrl = _extractPagePoster(doc);

    final anchors = doc.querySelectorAll('main a[href]');
    final candidates =
        anchors.isNotEmpty ? anchors : doc.querySelectorAll('a[href]');

    final seasonPaths = <int, String>{};
    for (final a in candidates) {
      final href = a.attributes['href'] ?? '';
      final seasonNum = _extractSubNumber(href, path);
      if (seasonNum != null && !seasonPaths.containsKey(seasonNum)) {
        seasonPaths[seasonNum] = '$path$seasonNum/';
      }
    }

    if (seasonPaths.isNotEmpty) {
      final sortedEntries = seasonPaths.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final fetched = await Future.wait(
        sortedEntries.map((e) => _fetchSeason(e.key, e.value)),
      );
      final seasons = fetched.whereType<SeasonModel>().toList()
        ..sort((a, b) => a.number.compareTo(b.number));

      return ServiceMovieDetailsModel(
        service: SupportedService.bajeczki,
        url: path,
        title: title,
        description: description,
        imageUrl: imageUrl,
        isSeries: true,
        seasons: seasons,
      );
    }

    final links = extractEmbedLinks(rawHtml, lang: 'PL');
    final isSeriesPath =
        path.startsWith('/seriale/') || path.startsWith('/bajki/');
    if (isSeriesPath && links.isNotEmpty) {
      return ServiceMovieDetailsModel(
        service: SupportedService.bajeczki,
        url: path,
        title: title,
        description: description,
        imageUrl: imageUrl,
        isSeries: true,
        seasons: [
          SeasonModel(
            number: 1,
            episodes: [
              EpisodeModel(
                title: title,
                number: 1,
                url: path,
                videoUrls: links,
              ),
            ],
          ),
        ],
      );
    }

    return ServiceMovieDetailsModel(
      service: SupportedService.bajeczki,
      url: path,
      title: title,
      description: description,
      imageUrl: imageUrl,
      isSeries: isSeriesPath,
      videoUrls: links,
    );
  }

  @override
  Future<EpisodeModel> getEpisodeHosts(EpisodeModel episode) async {
    try {
      final epPath = normalizeSitePath(episode.url);
      if (epPath.isEmpty) return episode.copyWith(videoUrls: const []);
      final resp = await _webDio.get<String>(epPath);
      final links = extractEmbedLinks(resp.data ?? '', lang: 'PL');
      return episode.copyWith(videoUrls: links);
    } catch (e) {
      debugPrint('Bajeczki24 getEpisodeHosts(${episode.url}) error: $e');
      return episode.copyWith(videoUrls: const []);
    }
  }
}
