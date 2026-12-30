import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/video_item.dart';
import '../services/url_parsing.dart';
import '../services/video_extractor_service.dart';

/// Manages the active URL, batch playlist, extraction state, and playback mode.
class PlaylistProvider extends ChangeNotifier {
  final VideoExtractorService _extractor;

  final List<VideoItem> _items = <VideoItem>[];
  int _activeIndex = -1;
  bool _isExtracting = false;
  String? _statusMessage;
  String? _errorMessage;
  String? _loadedSummary;
  bool _isDarkMode = false;
  int _requestToken = 0;
  bool _isExpanded = false;

  PlaylistProvider({VideoExtractorService? extractor})
      : _extractor = extractor ?? VideoExtractorService();

  List<VideoItem> get items => List<VideoItem>.unmodifiable(_items);
  int get activeIndex => _activeIndex;
  bool get hasPlaylist => _items.isNotEmpty;
  bool get isExtracting => _isExtracting;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  /// e.g. "12 / 14 links loaded" after a `.txt` import.
  String? get loadedSummary => _loadedSummary;
  /// WebView shown full screen.
  bool get isExpanded => _isExpanded;
  void toggleExpanded() {
    _isExpanded = !_isExpanded;
    notifyListeners();
  }

  bool get isDarkMode => _isDarkMode;

  VideoItem? get currentItem =>
      (_activeIndex >= 0 && _activeIndex < _items.length)
          ? _items[_activeIndex]
          : null;

  String get currentUrl => currentItem?.playableUrl ?? '';

  bool get hasPrevious => _activeIndex > 0;
  bool get hasNext => _activeIndex >= 0 && _activeIndex < _items.length - 1;

  void toggleThemeMode() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  /// Opens a single URL, adding it to the top of the session list if new.
  Future<void> openSingleUrl(String rawUrl) async {
    final normalized = VideoExtractorService.normalizeUrl(rawUrl);
    if (!VideoExtractorService.isValidHttpUrl(normalized)) {
      _errorMessage = 'Please enter a valid http:// or https:// URL.';
      _statusMessage = null;
      notifyListeners();
      return;
    }

    final existingIndex =
        _items.indexWhere((item) => item.originalUrl == normalized);
    if (existingIndex != -1) {
      await playAtIndex(existingIndex);
      return;
    }

    final item = VideoItem(
      originalUrl: normalized,
      title: VideoItem.deriveTitleFromUrl(normalized),
    );

    _items.insert(0, item);
    _loadedSummary = null;
    await playAtIndex(0);
  }

  /// Replaces the playlist with URLs parsed from a `.txt` file and plays #1.
  PlaylistParseResult loadPlaylistFromText(String rawContent) {
    final parsed = parsePlaylist(rawContent);
    final parsedUrls = parsed.urls;
    if (parsedUrls.isEmpty) {
      _errorMessage = 'No valid HTTP/HTTPS URLs were found in the selected file.';
      _statusMessage = null;
      notifyListeners();
      return parsed;
    }

    _items
      ..clear()
      ..addAll(
        parsedUrls.map(
          (url) => VideoItem(
            originalUrl: url,
            title: VideoItem.deriveTitleFromUrl(url),
          ),
        ),
      );
    _loadedSummary = '${parsedUrls.length} / ${parsed.total} links loaded';
    // Not awaited: the count is shown at once, extraction continues.
    unawaited(playAtIndex(0));
    return parsed;
  }

  /// Extracts and loads the item at [index].
  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _items.length) return;

    final token = ++_requestToken;
    _activeIndex = index;
    _isExpanded = false;
    _isExtracting = true;
    _errorMessage = null;
    _statusMessage = 'Resolving video stream...';
    notifyListeners();

    final target = _items[index];
    final result = await _extractor.extract(target.originalUrl);

    // Ignore stale async results if the user switched items rapidly.
    if (token != _requestToken) return;

    _isExtracting = false;

    if (result.mode == PlaybackMode.unknown) {
      _items[index] = target.copyWith(
        mode: PlaybackMode.unknown,
        error: result.message ?? 'Unable to open URL.',
      );
      _errorMessage = result.message ?? 'Unable to open URL.';
      _statusMessage = null;
    } else {
      _items[index] = target.copyWith(
        resolvedUrl: result.streamUrl,
        pageUrl: result.pageUrl,
        title: result.title ?? target.title,
        mode: result.mode,
        clearError: true,
      );
      if (result.message != null) debugPrint('urlluncher: ${result.message}');
      _statusMessage = result.mode == PlaybackMode.webViewFallback
          ? 'Playing in WebView mode.'
          : null;
      _errorMessage = null;
    }

    notifyListeners();
  }

  Future<void> playPrevious() async {
    if (!hasPrevious) return;
    await playAtIndex(_activeIndex - 1);
  }

  Future<void> playNext() async {
    if (!hasNext) return;
    await playAtIndex(_activeIndex + 1);
  }

  Future<void> retryCurrent() async {
    if (_activeIndex < 0 || _activeIndex >= _items.length) return;
    await playAtIndex(_activeIndex);
  }

  /// Switches the current item directly into hardened WebView fallback mode.
  void switchCurrentToWebView() {
    if (_activeIndex < 0 || _activeIndex >= _items.length) return;
    final current = _items[_activeIndex];
    _items[_activeIndex] = current.copyWith(
      mode: PlaybackMode.webViewFallback,
      clearError: true,
    );
    _errorMessage = null;
    _statusMessage = 'Playing in WebView mode.';
    notifyListeners();
  }

  void removeAt(int index) {
    if (index < 0 || index >= _items.length) return;
    _items.removeAt(index);
    _loadedSummary = null;

    if (_items.isEmpty) {
      _activeIndex = -1;
      _statusMessage = null;
      _errorMessage = null;
    } else if (index == _activeIndex) {
      final nextIndex = index >= _items.length ? _items.length - 1 : index;
      playAtIndex(nextIndex);
      return;
    } else if (index < _activeIndex) {
      _activeIndex--;
    }
    notifyListeners();
  }

  void clearPlaylist() {
    _requestToken++;
    _isExpanded = false;
    _items.clear();
    _loadedSummary = null;
    _activeIndex = -1;
    _isExtracting = false;
    _statusMessage = null;
    _errorMessage = null;
    notifyListeners();
  }

  void clearBanner() {
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _extractor.dispose();
    super.dispose();
  }
}
