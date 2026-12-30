import 'dart:async';
import 'dart:convert';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../models/video_item.dart';
import 'url_parsing.dart' as parsing;

/// Result of attempting to resolve a URL into a directly playable stream.
class ExtractionResult {
  final String originalUrl;
  final String? streamUrl;
  final String? pageUrl;
  final String? title;
  final PlaybackMode mode;
  final String? message;

  const ExtractionResult({
    required this.originalUrl,
    this.streamUrl,
    this.pageUrl,
    this.title,
    required this.mode,
    this.message,
  });
}

/// Fetches web pages and extracts direct video streams without browser bloat.
class VideoExtractorService {
  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 12);
  static const int _maxRedirects = 8;
  static const int _maxHtmlBytes = 3 * 1024 * 1024;

  static const List<String> _directExtensions = <String>[
    '.mp4',
    '.m3u8',
    '.webm',
    '.mkv',
    '.mov',
    '.ts',
    '.mpd',
    '.m4v',
  ];

  static final RegExp _streamUrlRegex = RegExp(
    r'''https?:\/\/[^\s"'<>\\]+?\.(?:m3u8|mp4|webm|mkv|mov|mpd)(?![\w.\-])(?:\?[^\s"'<>\\]*)?''',
    caseSensitive: false,
  );

  VideoExtractorService({http.Client? client})
      : _client = client ?? http.Client();

  Map<String, String> _pageHeaders(Uri uri) => <String, String>{
        'User-Agent': parsing.kBrowserUserAgent,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,video/*;q=0.8,*/*;q=0.7',
        'Accept-Language': 'en-US,en;q=0.9,fr;q=0.8',
        'Referer': '${uri.scheme}://${uri.authority}/',
        'Upgrade-Insecure-Requests': '1',
        'Sec-Fetch-Dest': 'document',
        'Sec-Fetch-Mode': 'navigate',
        'Sec-Fetch-Site': 'same-origin',
        'Sec-Fetch-User': '?1',
      };

  static bool isValidHttpUrl(String rawUrl) => parsing.isValidHttpUrl(rawUrl);

  static String normalizeUrl(String rawUrl) => parsing.normalizeUrl(rawUrl);

  /// Returns true if [rawUrl] points directly to a known video stream format.
  static bool isDirectVideoUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return false;
    final pathLower = uri.path.toLowerCase();
    for (final ext in _directExtensions) {
      if (pathLower.endsWith(ext)) return true;
    }
    return false;
  }

  /// GET that follows redirects itself so the final URL is known, and returns
  /// before the body is downloaded.
  Future<(http.StreamedResponse, Uri)> _open(
    Uri start,
    Map<String, String> Function(Uri) headersFor,
  ) async {
    var uri = start;
    for (var hop = 0; ; hop++) {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers.addAll(headersFor(uri));
      final response = await _client.send(request).timeout(_timeout);
      final location = response.headers['location'];
      final isRedirect = response.statusCode >= 300 &&
          response.statusCode < 400 &&
          location != null;
      if (!isRedirect || hop >= _maxRedirects) return (response, uri);
      await _discard(response);
      uri = uri.resolve(location);
    }
  }

  Future<void> _discard(http.StreamedResponse response) =>
      response.stream.listen(null).cancel();

  Future<String> _readText(http.StreamedResponse response) async {
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(_timeout)) {
      bytes.addAll(chunk);
      if (bytes.length >= _maxHtmlBytes) break;
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  static bool _isMediaType(String contentType) =>
      contentType.startsWith('video/') ||
      contentType.contains('mpegurl') ||
      contentType.contains('application/dash+xml');

  /// Checks that an extracted candidate is really media, not an HTML page.
  Future<bool> _looksPlayable(String url, String pageUrl) async {
    try {
      final (response, _) = await _open(
        Uri.parse(url),
        (_) => <String, String>{
          ...parsing.mediaHeaders(url, pageUrl: pageUrl),
          'Range': 'bytes=0-1',
        },
      );
      await _discard(response);
      final type = (response.headers['content-type'] ?? '').toLowerCase();
      if (response.statusCode >= 400 || type.startsWith('text/html')) {
        return false;
      }
      return _isMediaType(type) || isDirectVideoUrl(url);
    } catch (_) {
      // Probe failed: let the player try; it falls back to WebView itself.
      return isDirectVideoUrl(url);
    }
  }

  /// Attempts to resolve [rawUrl] into a native stream URL, falling back to
  /// hardened WebView mode when a page relies on client-side JS or bot checks.
  Future<ExtractionResult> extract(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    if (!isValidHttpUrl(normalized)) {
      return ExtractionResult(
        originalUrl: rawUrl,
        mode: PlaybackMode.unknown,
        message: 'Invalid URL. Please enter a valid http:// or https:// link.',
      );
    }

    if (isDirectVideoUrl(normalized)) {
      return ExtractionResult(
        originalUrl: normalized,
        streamUrl: normalized,
        title: VideoItem.deriveTitleFromUrl(normalized),
        mode: PlaybackMode.native,
      );
    }

    try {
      // First like a link typed in the address bar (no Referer). If refused,
      // retry like a click from the site itself: hosts differ.
      final start = Uri.parse(normalized);
      var (response, finalUri) = await _open(
        start,
        (uri) => _pageHeaders(uri)
          ..remove('Referer')
          ..['Sec-Fetch-Site'] = 'none',
      );
      if (response.statusCode >= 400) {
        await _discard(response);
        (response, finalUri) = await _open(start, _pageHeaders);
      }
      final finalUrl = finalUri.toString();
      final contentType =
          (response.headers['content-type'] ?? '').toLowerCase();

      // Any HTTP error (404, 410, 403...) may be bot protection: never treat
      // it as a dead link, let the real browser engine try.
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await _discard(response);
        return ExtractionResult(
          originalUrl: normalized,
          title: VideoItem.deriveTitleFromUrl(normalized),
          mode: PlaybackMode.webViewFallback,
          message: 'Direct fetch returned HTTP ${response.statusCode}. '
              'Opened in WebView mode.',
        );
      }

      if (_isMediaType(contentType)) {
        await _discard(response);
        return ExtractionResult(
          originalUrl: normalized,
          streamUrl: finalUrl,
          pageUrl: normalized,
          title: VideoItem.deriveTitleFromUrl(normalized),
          mode: PlaybackMode.native,
        );
      }

      final baseUri = finalUri;
      final body = await _readText(response);
      final document = html_parser.parse(body);

      final pageTitle = document
              .querySelector('meta[property="og:title"]')
              ?.attributes['content']
              ?.trim() ??
          document.querySelector('title')?.text.trim();

      String? candidate = _extractFromMetaTags(document, baseUri);
      candidate ??= _extractFromVideoElements(document, baseUri);
      candidate ??= _extractFromRawSource(body, baseUri);

      if (candidate != null && await _looksPlayable(candidate, finalUrl)) {
        return ExtractionResult(
          originalUrl: normalized,
          streamUrl: candidate,
          pageUrl: finalUrl,
          title: (pageTitle != null && pageTitle.isNotEmpty)
              ? pageTitle
              : VideoItem.deriveTitleFromUrl(candidate),
          mode: PlaybackMode.native,
        );
      }

      return ExtractionResult(
        originalUrl: normalized,
        title: (pageTitle != null && pageTitle.isNotEmpty)
            ? pageTitle
            : VideoItem.deriveTitleFromUrl(normalized),
        mode: PlaybackMode.webViewFallback,
        message: 'No direct stream found. Opened in ad-free WebView.',
      );
    } on TimeoutException {
      return ExtractionResult(
        originalUrl: normalized,
        title: VideoItem.deriveTitleFromUrl(normalized),
        mode: PlaybackMode.webViewFallback,
        message: 'Extraction timed out. Opened in ad-free WebView.',
      );
    } catch (_) {
      return ExtractionResult(
        originalUrl: normalized,
        title: VideoItem.deriveTitleFromUrl(normalized),
        mode: PlaybackMode.webViewFallback,
        message: 'Direct fetch failed. Opened in ad-free WebView.',
      );
    }
  }

  String? _extractFromMetaTags(dynamic document, Uri baseUri) {
    const selectors = <String>[
      'meta[property="og:video:secure_url"]',
      'meta[property="og:video:url"]',
      'meta[property="og:video"]',
      'meta[name="twitter:player:stream"]',
    ];

    for (final selector in selectors) {
      final element = document.querySelector(selector);
      final content = element?.attributes['content']?.trim();
      if (content != null && content.isNotEmpty) {
        final resolved = _resolveUrl(baseUri, content);
        if (resolved != null && isDirectVideoUrl(resolved)) {
          return resolved;
        }
      }
    }
    return null;
  }

  String? _extractFromVideoElements(dynamic document, Uri baseUri) {
    for (final video in document.querySelectorAll('video')) {
      final src = video.attributes['src']?.trim();
      if (src != null && src.isNotEmpty) {
        final resolved = _resolveUrl(baseUri, src);
        if (resolved != null) return resolved;
      }

      for (final source in video.querySelectorAll('source')) {
        final sourceSrc = source.attributes['src']?.trim();
        if (sourceSrc != null && sourceSrc.isNotEmpty) {
          final resolved = _resolveUrl(baseUri, sourceSrc);
          if (resolved != null) return resolved;
        }
      }
    }

    for (final source in document.querySelectorAll('source[src]')) {
      final sourceSrc = source.attributes['src']?.trim();
      if (sourceSrc != null && sourceSrc.isNotEmpty) {
        final resolved = _resolveUrl(baseUri, sourceSrc);
        if (resolved != null && isDirectVideoUrl(resolved)) return resolved;
      }
    }

    return null;
  }

  String? _extractFromRawSource(String body, Uri baseUri) {
    final unescaped =
        body.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
    final matches = _streamUrlRegex.allMatches(unescaped);

    String? firstMp4;
    for (final match in matches) {
      final url = match.group(0);
      if (url == null) continue;
      final resolved = _resolveUrl(baseUri, url);
      if (resolved == null) continue;

      final lower = resolved.toLowerCase();
      if (lower.contains('.m3u8')) {
        return resolved;
      }
      firstMp4 ??= resolved;
    }

    return firstMp4;
  }

  String? _resolveUrl(Uri baseUri, String raw) {
    if (raw.startsWith('data:') || raw.startsWith('blob:')) return null;
    try {
      final resolved = baseUri.resolve(raw.trim()).toString();
      return isValidHttpUrl(resolved) ? resolved : null;
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _client.close();
  }
}
