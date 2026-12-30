import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/playlist_provider.dart';
import '../services/url_parsing.dart';

/// Clean URL input bar with an external label (no hintText), Watch action,
/// clipboard paste helper, and batch `.txt` playlist upload button.
class UrlInputBar extends StatefulWidget {
  const UrlInputBar({super.key});

  @override
  State<UrlInputBar> createState() => _UrlInputBarState();
}

class _UrlInputBarState extends State<UrlInputBar> {
  final TextEditingController _controller = TextEditingController();
  bool _isPickingFile = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitUrl() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    await context.read<PlaylistProvider>().openSingleUrl(text);
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final pasted = data?.text?.trim();
    if (pasted == null || pasted.isEmpty) return;
    _controller
      ..text = pasted
      ..selection = TextSelection.collapsed(offset: pasted.length);
    setState(() {});
  }

  Future<void> _pickTxtPlaylist() async {
    if (_isPickingFile) return;
    setState(() => _isPickingFile = true);

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      if (!file.name.toLowerCase().endsWith('.txt')) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Please select a .txt file.'),
          ),
        );
        return;
      }

      // A local path is only ever given to File, never to Uri.
      final path = file.path;
      final List<int>? bytes =
          path != null ? await File(path).readAsBytes() : file.bytes;

      if (bytes == null || bytes.isEmpty) {
        throw Exception('File is empty or unreadable.');
      }

      if (!mounted) return;

      final parsed = context
          .read<PlaylistProvider>()
          .loadPlaylistFromText(decodeTextBytes(bytes));
      final count = parsed.urls.length;

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            count > 0
                ? '$count / ${parsed.total} links loaded. Playing #1.'
                : 'No valid URLs found in that .txt file.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Could not read .txt file: $e',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isPickingFile = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isExtracting = context.select<PlaylistProvider, bool>(
      (provider) => provider.isExtracting,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // External label above the input field (strictly no hintText inside).
        Text(
          'Video URL or webpage link',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.go,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submitUrl(),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.link_rounded,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _controller.clear();
                            setState(() {});
                          },
                        )
                      : IconButton(
                          tooltip: 'Paste',
                          icon: const Icon(Icons.content_paste_rounded, size: 18),
                          onPressed: _pasteFromClipboard,
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: isExtracting ? null : _submitUrl,
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: isExtracting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text(
                  'Watch',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton.icon(
            onPressed: _isPickingFile ? null : _pickTxtPlaylist,
            style: OutlinedButton.styleFrom(
              foregroundColor: colorScheme.onSurface,
              side: BorderSide(color: colorScheme.outline),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _isPickingFile
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.primary,
                    ),
                  )
                : Icon(
                    Icons.upload_file_rounded,
                    size: 20,
                    color: colorScheme.primary,
                  ),
            label: const Text(
              'Upload .txt playlist file',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
