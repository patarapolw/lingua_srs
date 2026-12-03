import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/audio/audio_service.dart';
import '../../services/locale_names.dart';
import '../../services/audio/tts_text.dart';
import 'audio_button.dart';
import 'tts_language_sheet.dart';

/// An "Audio URL" field for an edit dialog.
///
/// The button at the end previews the URL as typed, whether or not the
/// recording is switched on. Once there is a URL, a checkbox lets the
/// recording be ignored in favour of text-to-speech without deleting the URL.
class AudioUrlField extends StatelessWidget {
  final TextEditingController controller;
  final bool useAudio;
  final ValueChanged<bool> onUseAudioChanged;
  final String labelText;

  const AudioUrlField({
    super.key,
    required this.controller,
    required this.useAudio,
    required this.onUseAudioChanged,
    this.labelText = 'Audio URL',
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasUrl = controller.text.trim().isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: labelText,
                border: const OutlineInputBorder(),
                suffixIcon: AudioButton(
                  audioUrl: controller.text.trim(),
                  compact: true,
                ),
              ),
            ),
            if (hasUrl)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: useAudio,
                onChanged: (value) => onUseAudioChanged(value ?? true),
                title: const Text('Use this recording'),
                subtitle: const Text(
                  'Untick to speak with text-to-speech instead.',
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The audio fields of an edit dialog, together and always in this order: the
/// recording (its URL with a preview, and the choice to skip it), then the
/// text-to-speech that is spoken when there is no recording or it is skipped.
/// The "use this recording" checkbox sits under the URL it belongs to, which
/// puts it right above the TTS section it hands over to.
class AudioEditFields extends StatelessWidget {
  final TextEditingController audioUrl;
  final bool useAudio;
  final ValueChanged<bool> onUseAudioChanged;
  final String audioUrlLabel;

  final TextEditingController ttsText;

  /// What TTS speaks while [ttsText] is blank: the word or the sentence.
  final TextEditingController spokenFallback;
  final String ttsLabel;
  final String? ttsHintText;
  final String? ttsHelperText;

  const AudioEditFields({
    super.key,
    required this.audioUrl,
    required this.useAudio,
    required this.onUseAudioChanged,
    required this.ttsText,
    required this.spokenFallback,
    this.audioUrlLabel = 'Audio URL',
    this.ttsLabel = 'Korean TTS text (optional)',
    this.ttsHintText,
    this.ttsHelperText,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AudioUrlField(
          controller: audioUrl,
          labelText: audioUrlLabel,
          useAudio: useAudio,
          onUseAudioChanged: onUseAudioChanged,
        ),
        const SizedBox(height: 4),
        TtsTextField(
          controller: ttsText,
          spokenFallback: spokenFallback,
          labelText: ttsLabel,
          hintText: ttsHintText,
          helperText: ttsHelperText,
        ),
      ],
    );
  }
}

/// The optional text-to-speech override of an edit dialog.
///
/// Collapsed unless a value is already set, so dialogs stay short, especially
/// on a phone. The preview button sits in the tile's header, beside the arrow,
/// so it works without opening the tile. It speaks the override, or
/// [spokenFallback] (the word or sentence) while the override is blank. It
/// always uses text-to-speech, so it can be compared with the recording.
class TtsTextField extends StatefulWidget {
  final TextEditingController controller;

  /// The text that is spoken when [controller] is blank.
  final TextEditingController spokenFallback;
  final String? language;
  final String labelText;
  final String? hintText;
  final String? helperText;

  const TtsTextField({
    super.key,
    required this.controller,
    required this.spokenFallback,
    this.language,
    this.labelText = 'Korean TTS text (optional)',
    this.hintText,
    this.helperText,
  });

  @override
  State<TtsTextField> createState() => _TtsTextFieldState();
}

class _TtsTextFieldState extends State<TtsTextField> {
  late bool _expanded = widget.controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    // Lists the device's voices ahead of time, so the language sheet opens
    // without waiting for the TTS engine.
    context.read<AudioService>().warmVoices();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: _expanded,
        onExpansionChanged: (expanded) => setState(() => _expanded = expanded),
        maintainState: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 4, bottom: 8),
        title: Text(
          'Text-to-speech',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final override = TtsText.clean(controller.text);
            return Text(
              override == null
                  ? 'Speaks the text as written.'
                  : 'Speaks: $override',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            );
          },
        ),
        trailing: ListenableBuilder(
          listenable: Listenable.merge([controller, widget.spokenFallback]),
          builder: (context, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AudioButton(
                  fallbackText: TtsText.speechOf(
                    controller.text,
                    widget.spokenFallback.text,
                  ),
                  language: widget.language,
                  compact: true,
                ),
                Icon(_expanded ? Icons.expand_less : Icons.expand_more),
              ],
            );
          },
        ),
        children: [
          TextField(
            controller: controller,
            decoration: InputDecoration(
              labelText: widget.labelText,
              hintText: widget.hintText,
              helperText: widget.helperText,
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([controller, widget.spokenFallback]),
            builder: (context, _) {
              return TtsVoiceNote(
                spokenText: TtsText.speechOf(
                  controller.text,
                  widget.spokenFallback.text,
                ),
                controller: controller,
                language: widget.language,
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Whether a sentence plays its recording or text-to-speech, for a row in a
/// list of examples. One small chip rather than a button pair, to keep the row
/// compact on a phone: ticked plays the recording, unticked speaks with TTS.
/// A sentence without a recording has no choice to make, so nothing is shown.
class SentenceAudioChoice extends StatelessWidget {
  final bool hasRecording;
  final bool useAudio;
  final ValueChanged<bool> onChanged;

  const SentenceAudioChoice({
    super.key,
    required this.hasRecording,
    required this.useAudio,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (!hasRecording) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: FilterChip(
        label: const Text('Use recording'),
        selected: useAudio,
        onSelected: onChanged,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        tooltip: useAudio
            ? 'Playing the recording. Tap to use text-to-speech.'
            : 'Using text-to-speech. Tap to play the recording.',
      ),
    );
  }
}

/// Under the TTS text on Android (offline voices): the language and region
/// the text is spoken in, which opens a [TtsLanguageSheet] to change the
/// prefix of [controller]'s TTS text, and which voice spoke [spokenText] the
/// last time it was previewed, with a warning when it is not of the requested
/// locale (a `zh-TW:` prefix spoken by a zh-CN voice).
class TtsVoiceNote extends StatelessWidget {
  final String spokenText;
  final TextEditingController? controller;

  /// The language spoken without a prefix, the lesson's; when null, the one
  /// the script of the text shows.
  final String? language;

  const TtsVoiceNote({
    super.key,
    required this.spokenText,
    this.controller,
    this.language,
  });

  Future<void> _pickLanguage(BuildContext context, String? current) async {
    final choice = await TtsLanguageSheet.show(
      context,
      current: current,
      defaultLanguage: language,
    );
    final controller = this.controller;
    if (choice == null || controller == null) return;
    final text = TtsText.withLocale(controller.text, choice.locale);
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioService = context.watch<AudioService>();
    if (!audioService.usesOfflineTts) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final used = audioService.lastVoice;
    final usedHere = used != null && used.text == spokenText.trim();
    final voice = used?.voice;
    final current = controller == null
        ? null
        : TtsText.prefixOf(controller!.text);
    final defaultLanguage = language;
    final languageName = current != null
        ? LocaleNames.of(current)
        : defaultLanguage == null
        ? "the text's script language (default)"
        : '${LocaleNames.of(defaultLanguage)} (default)';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (controller != null)
          TextButton.icon(
            onPressed: () => _pickLanguage(context, current),
            icon: const Icon(Icons.translate, size: 18),
            label: Text('Spoken in $languageName'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              visualDensity: VisualDensity.compact,
            ),
          ),
        if (usedHere)
          Text(
            voice == null
                ? 'No installed voice for ${used.requested}.'
                : used.isSubstitute
                ? 'No ${used.requested} voice found; spoken by '
                      '${voice.locale} (${voice.name}).'
                : 'Spoken by ${voice.locale} (${voice.name}).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: used.isSubstitute ? theme.colorScheme.error : null,
            ),
          ),
      ],
    );
  }
}
