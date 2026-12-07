import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';
import 'package:purevideo/core/services/webview_service.dart';

class _MegaIsolateEntry {
  final String fileId;
  String cdnUrl;
  final int fileSize;
  final Uint8List aesKey;
  final Uint8List nonce8;
  final String mimeType;
  final String fileName;

  _MegaIsolateEntry({
    required this.fileId,
    required this.cdnUrl,
    required this.fileSize,
    required this.aesKey,
    required this.nonce8,
    required this.mimeType,
    required this.fileName,
  });
}

Future<void> _megaProxyIsolateMain(SendPort readyPort) async {
  final cmdPort = ReceivePort();
  final entries = <String, _MegaIsolateEntry>{};
  final httpClient = HttpClient()
    ..badCertificateCallback = ((_, __, ___) => true)
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 5);

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0, shared: true);

  cmdPort.listen((dynamic msg) {
    if (msg is Map) {
      final type = msg['type'];
      if (type == 'register') {
        final id = msg['id'] as String;
        if (entries.length >= 60) {
          entries.remove(entries.keys.first);
        }
        entries[id] = _MegaIsolateEntry(
          fileId: msg['fileId'] as String,
          cdnUrl: msg['cdnUrl'] as String,
          fileSize: msg['fileSize'] as int,
          aesKey: msg['aesKey'] as Uint8List,
          nonce8: msg['nonce8'] as Uint8List,
          mimeType: msg['mimeType'] as String,
          fileName: msg['fileName'] as String,
        );
        final reply = msg['reply'];
        if (reply is SendPort) {
          reply.send(true);
        }
      }
    }
  });

  Future<String?> refreshCdnUrl(String fileId) async {
    try {
      final req = await httpClient.postUrl(Uri.parse('https://g.api.mega.co.nz/cs?id=1'));
      req.headers.set('User-Agent', WebViewService.cleanUserAgent);
      req.headers.set('Content-Type', 'application/json');
      req.write(jsonEncode([
        {'a': 'g', 'g': 1, 'p': fileId}
      ]));
      final resp = await req.close();
      final bodyStr = await utf8.decoder.bind(resp).join();
      final decoded = jsonDecode(bodyStr);
      if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        final u = (decoded.first['g'] ?? '').toString().trim();
        if (u.startsWith('http')) return u;
      }
    } catch (_) {}
    return null;
  }

  Future<({HttpClientRequest req, HttpClientResponse res})> openCdnRange(
      _MegaIsolateEntry entry, int alignedStart, int end) async {
    Future<({HttpClientRequest req, HttpClientResponse res})> requestUrl(String url) async {
      final req = await httpClient.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', WebViewService.cleanUserAgent);
      req.headers.set('Range', 'bytes=$alignedStart-$end');
      final res = await req.close();
      return (req: req, res: res);
    }

    var pair = await requestUrl(entry.cdnUrl);
    if (pair.res.statusCode == 403 || pair.res.statusCode == 410) {
      await pair.res.drain<void>().catchError((_) {});
      final newUrl = await refreshCdnUrl(entry.fileId);
      if (newUrl != null) {
        entry.cdnUrl = newUrl;
        pair = await requestUrl(newUrl);
      }
    }
    return pair;
  }

  server.listen((HttpRequest request) async {
    final segments = request.uri.pathSegments;
    if (segments.length < 2 || segments[0] != 'mega') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close().catchError((_) {});
      return;
    }
    final entry = entries[segments[1]];
    if (entry == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close().catchError((_) {});
      return;
    }

    if (request.method == 'HEAD') {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set('Content-Type', entry.mimeType);
      request.response.headers.set('Accept-Ranges', 'bytes');
      request.response.headers.set('Content-Length', entry.fileSize.toString());
      await request.response.close().catchError((_) {});
      return;
    }

    final range = MegaProxyService._parseRange(
      request.headers.value(HttpHeaders.rangeHeader),
      entry.fileSize,
    );
    final start = range.start;
    final end = range.end;
    final contentLength = end - start + 1;

    final blockIndex = start ~/ 16;
    final alignedStart = blockIndex * 16;
    int toSkip = start - alignedStart;

    HttpClientRequest? cdnReq;
    HttpClientResponse? cdnRes;
    StreamController<List<int>>? controller;

    try {
      final pair = await openCdnRange(entry, alignedStart, end);
      cdnReq = pair.req;
      cdnRes = pair.res;

      if (cdnRes.statusCode >= 400) {
        request.response.statusCode = HttpStatus.badGateway;
        await cdnRes.drain<void>().catchError((_) {});
        await request.response.close().catchError((_) {});
        return;
      }

      request.response.bufferOutput = false;
      request.response.statusCode =
          range.isRange ? HttpStatus.partialContent : HttpStatus.ok;
      request.response.headers.set('Content-Type', entry.mimeType);
      request.response.headers.set('Accept-Ranges', 'bytes');
      request.response.headers.set('Content-Length', contentLength.toString());
      if (range.isRange) {
        request.response.headers.set(
          'Content-Range',
          'bytes $start-$end/${entry.fileSize}',
        );
      }

      final aes = AESEngine()..init(true, KeyParameter(entry.aesKey));
      final ctr = Uint8List(16)..setRange(0, 8, entry.nonce8);
      var blk = blockIndex;
      for (int b = 15; b >= 8; b--) {
        ctr[b] = blk & 0xFF;
        blk >>= 8;
      }
      final ks = Uint8List(16);
      int ksPos = 16;

      StreamSubscription<List<int>>? sub;
      controller = StreamController<List<int>>(
        onListen: () {
          sub = cdnRes!.listen(
            (List<int> chunk) {
              if (chunk.isEmpty || controller!.isClosed) return;
              final src = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
              final len = src.length;
              final dec = Uint8List(len);

              int idx = 0;
              while (idx < len) {
                if (ksPos >= 16) {
                  aes.processBlock(ctr, 0, ks, 0);
                  for (int b = 15; b >= 8; b--) {
                    final v = (ctr[b] + 1) & 0xFF;
                    ctr[b] = v;
                    if (v != 0) break;
                  }
                  ksPos = 0;
                }
                final avail = 16 - ksPos;
                final rem = len - idx;
                final take = rem < avail ? rem : avail;
                for (int j = 0; j < take; j++) {
                  dec[idx + j] = src[idx + j] ^ ks[ksPos + j];
                }
                ksPos += take;
                idx += take;
              }

              if (toSkip > 0) {
                if (toSkip >= len) {
                  toSkip -= len;
                  return;
                }
                controller!.add(Uint8List.sublistView(dec, toSkip));
                toSkip = 0;
              } else {
                controller!.add(dec);
              }
            },
            onDone: () {
              if (!controller!.isClosed) {
                controller!.close();
              }
            },
            onError: (_) {
              if (!controller!.isClosed) {
                controller!.close();
              }
            },
            cancelOnError: true,
          );
        },
        onPause: () => sub?.pause(),
        onResume: () => sub?.resume(),
        onCancel: () async {
          await sub?.cancel();
          sub = null;
          try {
            cdnReq?.abort();
          } catch (_) {}
        },
      );

      await request.response.addStream(controller.stream);
    } catch (_) {
      try {
        cdnReq?.abort();
      } catch (_) {}
    } finally {
      if (controller != null && !controller.isClosed) {
        await controller.close().catchError((_) {});
      }
      await request.response.close().catchError((_) {});
    }
  }, onError: (Object err) {
    debugPrint('[MegaProxy] Server error: $err');
  });

  readyPort.send([server.port, cmdPort.sendPort]);
}

class MegaProxyService {
  int? _serverPort;
  SendPort? _isolateCmdPort;
  Future<void>? _startFuture;
  int _counter = 0;

  final Dio _apiDio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 12),
    headers: {
      'User-Agent': WebViewService.cleanUserAgent,
      'Content-Type': 'application/json',
    },
  ));

  Future<void> _ensureStarted() {
    if (_isolateCmdPort != null && _serverPort != null) {
      return Future.value();
    }
    return _startFuture ??= () async {
      final readyPort = ReceivePort();
      await Isolate.spawn(_megaProxyIsolateMain, readyPort.sendPort);
      final initMsg = await readyPort.first as List;
      readyPort.close();
      _serverPort = initMsg[0] as int;
      _isolateCmdPort = initMsg[1] as SendPort;
      debugPrint('[MegaProxy] Isolate server started on 127.0.0.1:$_serverPort');
    }();
  }

  static Uint8List _b64UrlDecode(String raw) {
    var s = raw.trim().replaceAll('-', '+').replaceAll('_', '/');
    final pad = (4 - s.length % 4) % 4;
    s += '=' * pad;
    return Uint8List.fromList(base64Decode(s));
  }

  static ({String fileId, String fileKey})? parseMegaUrl(String rawUrl) {
    final m = RegExp(
      r'mega\.(?:nz|co\.nz)/(?:embed/|file/)?(?:#!)?([a-zA-Z0-9_-]{6,12})[!#]([a-zA-Z0-9_-]{22,})',
      caseSensitive: false,
    ).firstMatch(rawUrl.trim());
    if (m == null) return null;
    return (fileId: m.group(1)!, fileKey: m.group(2)!);
  }

  static String? _decryptFileName(String rawAt, Uint8List aesKey) {
    try {
      if (rawAt.isEmpty) return null;
      final enc = _b64UrlDecode(rawAt);
      if (enc.length < 16 || enc.length % 16 != 0) return null;
      final cbc = CBCBlockCipher(AESEngine())
        ..init(false, ParametersWithIV(KeyParameter(aesKey), Uint8List(16)));
      final out = Uint8List(enc.length);
      for (int offset = 0; offset < enc.length; offset += 16) {
        cbc.processBlock(enc, offset, out, offset);
      }
      final text = utf8.decode(out, allowMalformed: true).replaceAll('\x00', '');
      if (!text.startsWith('MEGA{')) return null;
      final end = text.lastIndexOf('}');
      if (end <= 4) return null;
      final obj = jsonDecode(text.substring(4, end + 1));
      if (obj is Map && obj['n'] != null) {
        return obj['n'].toString().trim();
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> _fetchMegaFileMeta(String fileId) async {
    final resp = await _apiDio.post(
      'https://g.api.mega.co.nz/cs?id=1',
      data: jsonEncode([
        {'a': 'g', 'g': 1, 'p': fileId}
      ]),
    );
    final body = resp.data;
    if (body is List && body.isNotEmpty && body.first is Map) {
      return Map<String, dynamic>.from(body.first as Map);
    }
    return null;
  }

  /// Resolves [megaUrl], binds the local decrypting range proxy if needed, and
  /// returns a localhost playback URL or null if the Mega link is unavailable.
  Future<String?> resolveAndRegister(String megaUrl) async {
    final parsed = parseMegaUrl(megaUrl);
    if (parsed == null) return null;

    Uint8List rawKey;
    try {
      rawKey = _b64UrlDecode(parsed.fileKey);
    } catch (_) {
      return null;
    }
    if (rawKey.length < 32) return null;

    final kd = ByteData.sublistView(rawKey);
    final aesKey = Uint8List(16);
    final ad = ByteData.sublistView(aesKey);
    ad.setUint32(0, kd.getUint32(0, Endian.big) ^ kd.getUint32(16, Endian.big), Endian.big);
    ad.setUint32(4, kd.getUint32(4, Endian.big) ^ kd.getUint32(20, Endian.big), Endian.big);
    ad.setUint32(8, kd.getUint32(8, Endian.big) ^ kd.getUint32(24, Endian.big), Endian.big);
    ad.setUint32(12, kd.getUint32(12, Endian.big) ^ kd.getUint32(28, Endian.big), Endian.big);

    final nonce8 = Uint8List(8);
    final nd = ByteData.sublistView(nonce8);
    nd.setUint32(0, kd.getUint32(16, Endian.big), Endian.big);
    nd.setUint32(4, kd.getUint32(20, Endian.big), Endian.big);

    final meta = await _fetchMegaFileMeta(parsed.fileId);
    if (meta == null) return null;
    final cdnUrl = (meta['g'] ?? '').toString().trim();
    final fileSize = (meta['s'] as num?)?.toInt() ?? 0;
    if (!cdnUrl.startsWith('http') || fileSize <= 0) return null;

    final origName = _decryptFileName((meta['at'] ?? '').toString(), aesKey) ?? '';
    final lowerName = origName.toLowerCase();
    final isMkv = lowerName.endsWith('.mkv');
    final isWebm = lowerName.endsWith('.webm');
    final fileName = isMkv ? 'video.mkv' : (isWebm ? 'video.webm' : 'video.mp4');
    final mimeType = isMkv
        ? 'video/x-matroska'
        : (isWebm ? 'video/webm' : 'video/mp4');

    await _ensureStarted();

    final id = (++_counter).toString();
    final ack = ReceivePort();
    _isolateCmdPort!.send({
      'type': 'register',
      'id': id,
      'fileId': parsed.fileId,
      'cdnUrl': cdnUrl,
      'fileSize': fileSize,
      'aesKey': aesKey,
      'nonce8': nonce8,
      'mimeType': mimeType,
      'fileName': fileName,
      'reply': ack.sendPort,
    });
    await ack.first;
    ack.close();

    return 'http://127.0.0.1:$_serverPort/mega/$id/$fileName';
  }

  static ({int start, int end, bool isRange}) _parseRange(
      String? rangeHeader, int fileSize) {
    if (rangeHeader != null) {
      final m = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(rangeHeader);
      if (m != null) {
        final sStr = m.group(1) ?? '';
        final eStr = m.group(2) ?? '';
        int start = sStr.isNotEmpty ? int.parse(sStr) : 0;
        int end = eStr.isNotEmpty ? int.parse(eStr) : (fileSize - 1);
        if (sStr.isEmpty && eStr.isNotEmpty) {
          final suffix = int.parse(eStr);
          start = max(0, fileSize - suffix);
          end = fileSize - 1;
        }
        start = start.clamp(0, fileSize - 1);
        end = end.clamp(start, fileSize - 1);
        return (start: start, end: end, isRange: true);
      }
    }
    return (start: 0, end: fileSize - 1, isRange: false);
  }
}
