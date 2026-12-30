import '../services/url_parsing.dart';

/// Playback strategy determined after inspecting or extracting a URL.
enum PlaybackMode {
  unknown,
  native,
  webViewFallback,
}

/// Represents a single entry in the user's video playlist.
class VideoItem {
  final String originalUrl;
  final String? resolvedUrl;

  /// Page the stream was found on (after redirects), used as Referer.
  final String? pageUrl;
  final String title;
  final PlaybackMode mode;
  final String? error;

  const VideoItem({
    required this.originalUrl,
    this.resolvedUrl,
    this.pageUrl,
    required this.title,
    this.mode = PlaybackMode.unknown,
    this.error,
  });

  /// URL that should be fed to the active player or WebView.
  String get playableUrl => resolvedUrl ?? originalUrl;

  VideoItem copyWith({
    String? originalUrl,
    String? resolvedUrl,
    String? pageUrl,
    String? title,
    PlaybackMode? mode,
    String? error,
    bool clearError = false,
  }) {
    return VideoItem(
      originalUrl: originalUrl ?? this.originalUrl,
      resolvedUrl: resolvedUrl ?? this.resolvedUrl,
      pageUrl: pageUrl ?? this.pageUrl,
      title: title ?? this.title,
      mode: mode ?? this.mode,
      error: clearError ? null : (error ?? this.error),
    );
  }

  static String deriveTitleFromUrl(String rawUrl) => titleFromUrl(rawUrl);
}
