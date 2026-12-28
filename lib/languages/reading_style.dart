import 'dart:ui' show Brightness, Color;

import 'package:flutter/foundation.dart' show immutable;

/// How the learner has the readings of one language shown, where the language
/// has a choice ([ReadingOptions]). Only what is shown changes: lessons keep
/// the reading as it was written, and typed answers are checked the same.
@immutable
class ReadingStyle {
  /// Tones in the language's other way of writing them
  /// ([ReadingOptions.otherTones]): tone numbers for pinyin, raised numbers
  /// for Jyutping.
  final bool otherTones;

  /// Each syllable in the colour of its tone.
  final bool toneColors;

  const ReadingStyle({this.otherTones = false, this.toneColors = false});

  /// The style [json] holds ([toJson]), or null when it can't be read. A
  /// field that is missing is off.
  static ReadingStyle? fromJson(Object? json) => json is Map
      ? ReadingStyle(
          otherTones: json['otherTones'] == true,
          toneColors: json['toneColors'] == true,
        )
      : null;

  Map<String, dynamic> toJson() => {
    'otherTones': otherTones,
    'toneColors': toneColors,
  };

  /// Whether readings are shown as they are when nothing was chosen.
  bool get isDefault => !otherTones && !toneColors;

  ReadingStyle copyWith({bool? otherTones, bool? toneColors}) => ReadingStyle(
    otherTones: otherTones ?? this.otherTones,
    toneColors: toneColors ?? this.toneColors,
  );

  @override
  bool operator ==(Object other) =>
      other is ReadingStyle &&
      other.otherTones == otherTones &&
      other.toneColors == toneColors;

  @override
  int get hashCode => Object.hash(otherTones, toneColors);
}

/// A piece of a reading as it is shown: a syllable with its [tone], or text
/// between syllables, without one.
typedef ReadingPart = ({String text, int? tone});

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
