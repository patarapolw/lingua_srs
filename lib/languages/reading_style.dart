import 'dart:ui' show Brightness, Color;

import 'package:flutter/foundation.dart' show immutable;

export 'reading_part.dart';

/// How the learner has the readings of one language shown: how its tones look,
/// where the language has a choice ([ReadingOptions]), and whether a word's
/// IPA is. Only what is shown changes: lessons keep the reading as it was
/// written, and typed answers are checked the same.
@immutable
class ReadingStyle {
  /// Tones in the language's other way of writing them
  /// ([ReadingOptions.otherTones]): tone numbers for pinyin, raised numbers
  /// for Jyutping.
  final bool otherTones;

  /// Each syllable in the colour of its tone.
  final bool toneColors;

  /// How a word sounds in IPA, where its notes say it (`WordSound`). Korean's
  /// IPA has switches of its own (`PronunciationTarget`).
  final bool ipa;

  const ReadingStyle({
    this.otherTones = false,
    this.toneColors = false,
    this.ipa = false,
  });

  /// The style [json] holds ([toJson]), or null when it can't be read. A
  /// field that is missing is off.
  static ReadingStyle? fromJson(Object? json) => json is Map
      ? ReadingStyle(
          otherTones: json['otherTones'] == true,
          toneColors: json['toneColors'] == true,
          ipa: json['ipa'] == true,
        )
      : null;

  /// [ipa] is only written when on, so that a style saved before it was added
  /// stays the same record in sync.
  Map<String, dynamic> toJson() => {
    'otherTones': otherTones,
    'toneColors': toneColors,
    if (ipa) 'ipa': true,
  };

  /// Whether readings are shown as they are when nothing was chosen.
  bool get isDefault => !otherTones && !toneColors && !ipa;

  ReadingStyle copyWith({bool? otherTones, bool? toneColors, bool? ipa}) =>
      ReadingStyle(
        otherTones: otherTones ?? this.otherTones,
        toneColors: toneColors ?? this.toneColors,
        ipa: ipa ?? this.ipa,
      );

  @override
  bool operator ==(Object other) =>
      other is ReadingStyle &&
      other.otherTones == otherTones &&
      other.toneColors == toneColors &&
      other.ipa == ipa;

  @override
  int get hashCode => Object.hash(otherTones, toneColors, ipa);
}

/// A tone's colour on a light and on a dark background.
typedef ToneColor = ({Color light, Color dark});

/// What can be chosen about how a language's readings are shown
/// ([ReadingStyle]), for the languages whose readings have tones.
@immutable
class ReadingOptions {
  /// The two ways of writing tones, each as one syllable written that way
  /// and its name: `xué`, *Tone marks*, and `xue2`, *Tone numbers*.
  final ({String example, String name}) tones, otherTones;

  /// The colour of each tone, tone 1 first.
  final List<ToneColor> toneColors;

  const ReadingOptions({
    required this.tones,
    required this.otherTones,
    required this.toneColors,
  });

  /// The colour of [tone] on a background of [brightness], or null when it is
  /// no tone of the language.
  Color? colorOf(int? tone, Brightness brightness) {
    if (tone == null || tone < 1 || tone > toneColors.length) return null;
    final color = toneColors[tone - 1];
    return brightness == Brightness.dark ? color.dark : color.light;
  }
}
