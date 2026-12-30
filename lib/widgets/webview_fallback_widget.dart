import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../services/ad_block_rules.dart';
import '../services/url_parsing.dart';
import '../services/video_gesture_script.dart';

/// Hardened fallback WebView that blocks ad/tracker domains, suppresses pop-ups
/// and new windows, and auto-expands the primary `<video>` element.
class WebViewFallbackWidget extends StatefulWidget {
  final String url;
  final VoidCallback onRetryExtraction;

  final bool isExpanded;
  final VoidCallback onToggleExpanded;

  const WebViewFallbackWidget({
    super.key,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.url,
    required this.onRetryExtraction,
  });

  @override
  State<WebViewFallbackWidget> createState() => _WebViewFallbackWidgetState();
}

class _WebViewFallbackWidgetState extends State<WebViewFallbackWidget> {
  InAppWebViewController? _controller;
  double _progress = 0;
  String? _loadError;

  /// Ad blocking and page clean-up. Off shows the page untouched.
  bool _shield = true;

  /// Returns the origin (scheme + authority) of a URL.
  String? _getOrigin(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    return '${uri.scheme}://${uri.authority}';
  }

  List<ContentBlocker> _buildContentBlockers() {
    final pageHost = Uri.tryParse(widget.url)?.host.toLowerCase() ?? '';
    return AdBlockRules.blockedDomains
        // Never block the page the user asked for.
        .where((d) => pageHost != d && !pageHost.endsWith('.$d'))
        .map(
          (domain) => ContentBlocker(
            trigger: ContentBlockerTrigger(
              urlFilter: AdBlockRules.urlFilterFor(domain),
            ),
            action: ContentBlockerAction(
              type: ContentBlockerActionType.BLOCK,
            ),
          ),
        )
        .toList();
  }

  @override
  void didUpdateWidget(covariant WebViewFallbackWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url && _controller != null) {
      setState(() {
        _loadError = null;
        _progress = 0;
      });
      _controller!.loadUrl(
        urlRequest: URLRequest(url: WebUri(widget.url)),
      );
    }
  }

  Future<void> _injectHardening() async {
    if (!_shield) return;
    try {
      await _controller?.evaluateJavascript(
        source: AdBlockRules.videoFocusAndAdBlockScript,
      );
    } catch (_) {
      // Ignore injection errors during rapid navigation.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_loadError != null) {
      return Container(
        color: const Color(0xFF111827),
        padding: const EdgeInsets.all(14),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 30),
              const SizedBox(height: 8),
              Text(
                'Could not load page',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                _loadError!,
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () {
                  setState(() => _loadError = null);
                  _controller?.reload();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: <Widget>[
        InAppWebView(
          // A new key reloads the page when the blocker is switched.
          key: ValueKey<bool>(_shield),
          // Without this the surrounding scroll view steals swipes.
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
          initialUrlRequest: URLRequest(url: WebUri(widget.url)),
          // Tap gestures, also inside the player iframes.
          initialUserScripts: UnmodifiableListView<UserScript>(<UserScript>[
            UserScript(
              source: videoGestureScript,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              forMainFrameOnly: false,
            ),
          ]),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            javaScriptCanOpenWindowsAutomatically: false,
            // true so that popups reach onCreateWindow, which discards them.
            supportMultipleWindows: true,
            mediaPlaybackRequiresUserGesture: false,
            allowsInlineMediaPlayback: true,
            useShouldOverrideUrlLoading: true,
            useHybridComposition: true,
            mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
            contentBlockers:
                _shield ? _buildContentBlockers() : <ContentBlocker>[],
            userAgent: kBrowserUserAgent,
          ),
          onWebViewCreated: (controller) {
            _controller = controller;
          },
          onCreateWindow: (controller, createWindowAction) async {
            return false;
          },
          shouldOverrideUrlLoading: (controller, navigationAction) async {
            final uri = navigationAction.request.url;
            if (uri == null) return NavigationActionPolicy.CANCEL;

            final rawUrl = uri.toString();

            // Embedded players build iframes from about:, blob: and data:.
            if (!navigationAction.isForMainFrame &&
                const <String>['about', 'blob', 'data'].contains(uri.scheme)) {
              return NavigationActionPolicy.ALLOW;
            }

            // Otherwise http/https only
            if (uri.scheme != 'http' && uri.scheme != 'https') {
              return NavigationActionPolicy.CANCEL;
            }

            // Never block the page's own origin - allows video players on ad domains
            final pageUrl = widget.url;
            final pageOrigin = _getOrigin(pageUrl);
            final requestOrigin = _getOrigin(rawUrl);
            if (pageOrigin != null && requestOrigin == pageOrigin) {
              return NavigationActionPolicy.ALLOW;
            }

            // Cancel redirects to listed ad domains.
            if (_shield && AdBlockRules.isBlockedUrl(rawUrl)) {
              return NavigationActionPolicy.CANCEL;
            }

            return NavigationActionPolicy.ALLOW;
          },
          onProgressChanged: (controller, progress) {
            if (!mounted) return;
            setState(() => _progress = progress / 100.0);
            if (progress >= 65) {
              _injectHardening();
            }
          },
          onLoadStop: (controller, url) async {
            await _injectHardening();
          },
          onReceivedError: (controller, request, error) {
            if (request.isForMainFrame == true && mounted) {
              setState(() => _loadError = error.description);
            }
          },
        ),
        if (_progress < 1.0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              minHeight: 3,
              color: colorScheme.primary,
              backgroundColor: Colors.black26,
            ),
          ),
        Positioned(
          top: 8,
          right: 8,
          child: Material(
            color: const Color(0xCC111827),
            borderRadius: BorderRadius.circular(20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _action(
                  _shield ? Icons.shield_rounded : Icons.shield_outlined,
                  _shield ? 'Turn blocker off' : 'Turn blocker on',
                  () => setState(() {
                    _shield = !_shield;
                    _progress = 0;
                  }),
                ),
                _action(Icons.refresh_rounded, 'Retry',
                    widget.onRetryExtraction),
                _action(
                  Icons.open_in_browser_rounded,
                  'Open in browser',
                  () => InAppBrowser.openWithSystemBrowser(
                    url: WebUri(widget.url),
                  ),
                ),
                _action(
                  widget.isExpanded
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  'Full screen',
                  widget.onToggleExpanded,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _action(IconData icon, String label, VoidCallback onPressed) {
    return IconButton(
      tooltip: label,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, color: Colors.white, size: 20),
      onPressed: onPressed,
    );
  }
}
