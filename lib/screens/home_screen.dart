import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/video_item.dart';
import '../providers/playlist_provider.dart';
import '../services/url_parsing.dart';
import '../widgets/playlist_panel.dart';
import '../widgets/url_input_bar.dart';
import '../widgets/video_player_widget.dart';
import '../widgets/webview_fallback_widget.dart';

/// Main minimalist screen combining the player, Previous/Next controls,
/// direct URL / `.txt` upload inputs, and scrollable playlist list.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final provider = context.watch<PlaylistProvider>();

    final isWebView = !provider.isExtracting &&
        provider.currentItem?.mode == PlaybackMode.webViewFallback;
    final expanded = isWebView && provider.isExpanded;

    final scaffold = Scaffold(
      appBar: expanded ? null : AppBar(
        titleSpacing: 16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.play_arrow_rounded,
                color: colorScheme.onPrimary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'urlluncher',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: provider.isDarkMode ? 'Light mode' : 'Dark mode',
            icon: Icon(
              provider.isDarkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            onPressed: provider.toggleThemeMode,
          ),
          const SizedBox(width: 4),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth > 700 ? 28.0 : 16.0;
            final width = (constraints.maxWidth - 2 * horizontalPadding)
                .clamp(0.0, 840.0);
            // A web page needs more room than a 16:9 video box.
            var playerHeight = width * 9 / 16;
            if (isWebView && constraints.maxHeight * 0.65 > playerHeight) {
              playerHeight = constraints.maxHeight * 0.65;
            }
            if (expanded) playerHeight = constraints.maxHeight;

            return SingleChildScrollView(
              physics: expanded ? const NeverScrollableScrollPhysics() : null,
              padding: expanded
                  ? EdgeInsets.zero
                  : EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: 16,
                    ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: expanded ? double.infinity : 840,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildPlayerContainer(context, provider, playerHeight),
                      if (!expanded) ...<Widget>[
                      if (provider.hasPlaylist) ...<Widget>[
                        const SizedBox(height: 12),
                        const PlaylistNavigationBar(),
                      ],
                      if (provider.errorMessage != null ||
                          provider.statusMessage != null) ...<Widget>[
                        const SizedBox(height: 12),
                        _StatusBanner(
                          message:
                              provider.errorMessage ?? provider.statusMessage!,
                          isError: provider.errorMessage != null,
                          onDismiss: provider.clearBanner,
                          onRetry: provider.errorMessage != null &&
                                  provider.hasPlaylist
                              ? provider.retryCurrent
                              : null,
                        ),
                      ],
                      const SizedBox(height: 18),
                      const UrlInputBar(),
                      const SizedBox(height: 20),
                      const PlaylistPanel(),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    // The Android back button leaves full screen first.
    return PopScope(
      canPop: !expanded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) provider.toggleExpanded();
      },
      child: scaffold,
    );
  }

  Widget _buildPlayerContainer(
    BuildContext context,
    PlaylistProvider provider,
    double height,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final current = provider.currentItem;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: colorScheme.outline),
          borderRadius: BorderRadius.circular(14),
        ),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: _buildPlayerBody(theme, colorScheme, provider, current),
        ),
      ),
    );
  }

  Widget _buildPlayerBody(
    ThemeData theme,
    ColorScheme colorScheme,
    PlaylistProvider provider,
    VideoItem? current,
  ) {
    if (provider.isExtracting) {
      return Container(
        color: const Color(0xFF111827),
        padding: const EdgeInsets.all(14),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircularProgressIndicator(
                color: colorScheme.primary,
                strokeWidth: 2.5,
              ),
              const SizedBox(height: 10),
              Text(
                'Extracting direct video stream...',
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (current == null) {
      return Container(
        color: colorScheme.surface,
        padding: const EdgeInsets.all(14),
        alignment: Alignment.center,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.ondemand_video_rounded,
                size: 36,
                color: colorScheme.primary,
              ),
              const SizedBox(height: 8),
              Text(
                'Ready for ad-free playback',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'Enter a direct stream or video webpage URL below.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.65),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (current.mode == PlaybackMode.webViewFallback) {
      return WebViewFallbackWidget(
        key: ValueKey<String>('wv_${current.originalUrl}'),
        url: current.originalUrl,
        onRetryExtraction: provider.retryCurrent,
        isExpanded: provider.isExpanded,
        onToggleExpanded: provider.toggleExpanded,
      );
    }

    if (current.mode == PlaybackMode.native) {
      return VideoPlayerWidget(
        key: ValueKey<String>('native_${current.playableUrl}'),
        streamUrl: current.playableUrl,
        httpHeaders: mediaHeaders(
          current.playableUrl,
          pageUrl: current.pageUrl,
        ),
        onPlaybackFailed: provider.switchCurrentToWebView,
      );
    }

    // Overflow-safe error state (invalid URL).
    return Container(
      color: const Color(0xFF111827),
      padding: const EdgeInsets.all(14),
      alignment: Alignment.center,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.white,
              size: 32,
            ),
            const SizedBox(height: 8),
            Text(
              current.error ?? 'Could not open this link.',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: provider.retryCurrent,
                  style: FilledButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry'),
                ),
                OutlinedButton.icon(
                  onPressed: provider.switchCurrentToWebView,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.shield_rounded, size: 16),
                  label: const Text('WebView Mode'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final String message;
  final bool isError;
  final VoidCallback onDismiss;
  final VoidCallback? onRetry;

  const _StatusBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isError
            ? colorScheme.onSurface.withValues(alpha: 0.06)
            : colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isError
              ? colorScheme.onSurface.withValues(alpha: 0.25)
              : colorScheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isError ? Icons.info_outline_rounded : Icons.shield_rounded,
            size: 18,
            color: isError ? colorScheme.onSurface : colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Retry'),
            ),
          IconButton(
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 16),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
