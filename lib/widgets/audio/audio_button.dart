/// Audio play/stop indicator.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/audio/audio_service.dart';

/// Plays the recording at [url] because the person asked for it (a tap or a
/// key), and says so when it can't be loaded. Autoplay calls
/// [AudioService.playAudio] itself, so an offline review isn't interrupted at
/// every card.
void playRecording(BuildContext context, String? url) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  context.read<AudioService>().playAudio(
    url,
    onFailed: () {
      if (messenger == null || !messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't play the recording")),
        );
    },
  );
}

class AudioButton extends StatelessWidget {
  final String? audioUrl;
  final String? fallbackText;
  final String? language;
  final String? label;
  final double iconSize;
  final bool compact;

  const AudioButton({
    super.key,
    this.audioUrl,
    this.fallbackText,
    this.language,
    this.label,
    this.iconSize = 22,
    this.compact = false,
  });

  bool get _hasAudioUrl => audioUrl != null && audioUrl!.trim().isNotEmpty;
  bool get _hasFallbackText =>
      fallbackText != null && fallbackText!.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (!_hasAudioUrl && !_hasFallbackText) {
      return const SizedBox.shrink();
    }

    final audioService = context.watch<AudioService>();
    final keyToMatch = _hasAudioUrl
        ? audioUrl!.trim()
        : 'tts_${fallbackText!.trim()}';
    final isPlayingThis =
        audioService.isPlaying &&
        audioService.currentlyPlayingKey == keyToMatch;

    final colorScheme = Theme.of(context).colorScheme;
    final isTts = !_hasAudioUrl && _hasFallbackText;

    if (compact) {
      final button = IconButton(
        iconSize: iconSize,
        visualDensity: VisualDensity.compact,
        tooltip: isPlayingThis
            ? 'Stop Audio'
            : (isTts ? 'Play Text-to-Speech' : 'Play Audio'),
        color: isPlayingThis
            ? colorScheme.primary
            : colorScheme.onSurfaceVariant,
        icon: isPlayingThis
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              )
            : Icon(
                isTts
                    ? Icons.record_voice_over_outlined
                    : Icons.volume_up_rounded,
              ),
        onPressed: () {
          if (isPlayingThis) {
            audioService.stop();
          } else {
            if (_hasAudioUrl) {
              playRecording(context, audioUrl);
            } else {
              audioService.speak(fallbackText!, language: language);
            }
          }
        },
      );
      final tableCell = context.findAncestorWidgetOfExactType<TableCell>();
      if (tableCell == null) return button;

      final textStyle = DefaultTextStyle.of(context).style;
      final lineHeight = (textStyle.fontSize ?? 14) * (textStyle.height ?? 1.5);
      return Transform.translate(
        offset: Offset(0, -(40 - lineHeight) / 2 + 4),
        child: button,
      );
    }

    final displayLabel =
        label ??
        (isPlayingThis ? 'Playing...' : (isTts ? 'TTS Audio' : 'Play Audio'));

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: isPlayingThis ? colorScheme.primary : null,
        side: BorderSide(
          color: isPlayingThis
              ? colorScheme.primary
              : colorScheme.outlineVariant,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      icon: isPlayingThis
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              isTts
                  ? Icons.record_voice_over_outlined
                  : Icons.volume_up_rounded,
            ),
      label: Text(displayLabel),
      onPressed: () {
        if (isPlayingThis) {
          audioService.stop();
        } else {
          if (_hasAudioUrl) {
            playRecording(context, audioUrl);
          } else {
            audioService.speak(fallbackText!, language: language);
          }
        }
      },
    );
  }
}
