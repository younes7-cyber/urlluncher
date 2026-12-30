// Pure-Dart URL, playlist and header helpers (no Flutter imports, testable).
import 'dart:convert';

const String kBrowserUserAgent =
    'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

class PlaylistParseResult {
  /// Loaded links, in file order. Duplicates are kept.
  final List<String> urls;

  /// Non-empty, non-comment entries found (loaded + skipped).
  final int total;

  const PlaylistParseResult(this.urls, this.total);
}

final RegExp _scheme = RegExp(r'https?://', caseSensitive: false);
final RegExp _bareDomain =
    RegExp(r'^[\w-]+(\.[\w-]+)*\.[A-Za-z]{2,}(:\d+)?/\S*$');
// Splits "url1, url2" but not "?next=https://..." (no separator there).
final RegExp _urlSeparator =
    RegExp(r'[\s,;|]+(?=https?://)', caseSensitive: false);

/// Decodes a text file: UTF-8, UTF-16 (with BOM), else Latin-1.
String decodeTextBytes(List<int> bytes) {
  if (bytes.length >= 2) {
    final le = bytes[0] == 0xFF && bytes[1] == 0xFE;
    final be = bytes[0] == 0xFE && bytes[1] == 0xFF;
    if (le || be) {
      return String.fromCharCodes(<int>[
        for (var i = 2; i + 1 < bytes.length; i += 2)
          le ? bytes[i] | (bytes[i + 1] << 8) : (bytes[i] << 8) | bytes[i + 1],
      ]);
    }
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

bool isValidHttpUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) return false;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  // Dart accepts spaces in a host by encoding them; a real host has neither.
  return uri.host.isNotEmpty && !uri.host.contains('%');
}

/// Lowercases the scheme, or adds `https://` when there is none.
String normalizeUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return trimmed;
  final match = _scheme.matchAsPrefix(trimmed);
  if (match == null) return 'https://$trimmed';
  return match.group(0)!.toLowerCase() + trimmed.substring(match.end);
}

PlaylistParseResult parsePlaylist(String rawContent) {
  final urls = <String>[];
  var total = 0;

  void add(String candidate) {
    total++;
    final url = normalizeUrl(candidate);
    if (isValidHttpUrl(url)) urls.add(url);
  }

  final content = rawContent.replaceAll('\uFEFF', '').replaceAll('\u0000', '');
  for (final rawLine in LineSplitter.split(content)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;

    final first = _scheme.firstMatch(line);
    final lower = line.toLowerCase();

    if (lower.startsWith('www.') || _bareDomain.hasMatch(line)) {
      add(line);
    } else if (first == null) {
      total++; // Not a link: counted as skipped.
    } else {
      final parts = line.substring(first.start).split(_urlSeparator);
      for (var part in parts) {
        // A line that is only a URL is kept whole (it may contain spaces).
        // With a label in front ("1. https://..."), stop at the first space.
        if (first.start > 0) part = part.split(RegExp(r'\s')).first;
        add(part.replaceFirst(RegExp(r'''[,;|"'<>]+$'''), ''));
      }
    }
  }
  return PlaylistParseResult(urls, total);
}

/// Readable label for a URL. Never throws.
String titleFromUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) return rawUrl;
  try {
    // pathSegments is already percent-decoded: do NOT decode it again.
    final segments =
        uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.isNotEmpty) {
      final last = segments.last;
      if (last.length > 4 && !last.startsWith('index.')) return last;
      if (segments.length >= 2) return segments[segments.length - 2];
    }
  } catch (_) {
    // Non UTF-8 escapes such as %E9 make pathSegments throw.
    final parts = uri.path.split('/').where((s) => s.isNotEmpty);
    if (parts.isNotEmpty) return parts.last;
  }
  return uri.host.isNotEmpty ? uri.host : rawUrl;
}

/// Headers for a media request made from [pageUrl], as a browser would send.
Map<String, String> mediaHeaders(String streamUrl, {String? pageUrl}) {
  final headers = <String, String>{
    'User-Agent': kBrowserUserAgent,
    'Accept': '*/*',
    'Accept-Language': 'en-US,en;q=0.9,fr;q=0.8',
  };
  final stream = Uri.tryParse(streamUrl);
  final page = Uri.tryParse(pageUrl ?? streamUrl);
  if (page == null || !isValidHttpUrl(page.toString())) return headers;

  final sameOrigin = stream != null &&
      stream.scheme == page.scheme &&
      stream.authority == page.authority;
  if (sameOrigin && page != stream) {
    headers['Referer'] = page.removeFragment().toString();
  } else {
    headers['Referer'] = '${page.origin}/';
    // Origin has no trailing slash and is only sent cross-origin.
    if (!sameOrigin) headers['Origin'] = page.origin;
  }
  return headers;
}
