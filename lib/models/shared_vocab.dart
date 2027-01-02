/// Details and SRS cards shared by every word with the same id.
library;

import 'srs_card.dart';

enum DetailOrigin { manual, imported }

class DetailMeta {
  const DetailMeta(this.origin, [this.lessonId]);
  final DetailOrigin origin;
  final String? lessonId;

  Map<String, dynamic> toJson() => {
    'origin': origin.name,
    'lessonId': lessonId,
  };

  factory DetailMeta.fromJson(Map<String, dynamic> json) => DetailMeta(
    DetailOrigin.values.firstWhere(
      (o) => o.name == json['origin'],
      orElse: () => DetailOrigin.imported,
    ),
    json['lessonId'] as String?,
  );
}

/// Details and SRS cards shared by every VocabItem with the same id.
class SharedVocab {
  static const audioField = 'audioUrl';
  static const notesField = 'notes';
  static const disambiguationField = 'disambiguation';
  static const ttsField = 'tts';

  /// The old name of [ttsField], still read from data saved before the
  /// rename: local storage, backups, merge history and sync records.
  static const legacyTtsField = 'ttsText';
  static const detailFields = [
    audioField,
    notesField,
    disambiguationField,
    ttsField,
  ];
  static const _maxAlternates = 5;

  String? audioUrl;

  /// False when the recorded [audioUrl] should be ignored in favour of TTS.
  bool useAudio;

  /// Alternate text spoken by text-to-speech instead of the target word.
  String? ttsText;
  String notes;
  String disambiguation;
  SrsCard cardTargetToNative;
  SrsCard cardNativeToTarget;

  /// The word's reading cards ([CardDirection.isReading]), by direction.
  /// A word has none until one is turned on, by the lesson file's `cards:`
  /// or in the word's editor, so a word that never asks for its reading
  /// saves and syncs nothing more (#470). Per word, like the other cards.
  final Map<CardDirection, SrsCard> readingCards;
  final Map<String, DetailMeta> meta;
  final Map<String, List<String>> alternates;

  SharedVocab({
    this.audioUrl,
    this.useAudio = true,
    this.ttsText,
    this.notes = '',
    this.disambiguation = '',
    required this.cardTargetToNative,
    required this.cardNativeToTarget,
    Map<CardDirection, SrsCard>? readingCards,
    Map<String, DetailMeta>? meta,
    Map<String, List<String>>? alternates,
  }) : readingCards = readingCards ?? {},
       meta = meta ?? {},
       alternates = alternates ?? {};

  /// Every card the word has: its two directions, then its reading cards.
  Iterable<SrsCard> get cards sync* {
    yield cardTargetToNative;
    yield cardNativeToTarget;
    for (final direction in CardDirection.readingCards) {
      if (readingCards[direction] case final card?) yield card;
    }
  }

  /// The card for [direction], or null for a reading card the word does not
  /// have yet.
  SrsCard? cardOf(CardDirection direction) => switch (direction) {
    CardDirection.targetToNative => cardTargetToNative,
    CardDirection.nativeToTarget => cardNativeToTarget,
    _ => readingCards[direction],
  };

  /// The card for [direction], made (off, new) when the word has none yet.
  SrsCard ensureCard(CardDirection direction) =>
      cardOf(direction) ??
      (readingCards[direction] = SrsCard(
        direction: direction,
        isEnabled: false,
      ));

  /// Puts [card] in the place of its direction's card.
  void setCard(SrsCard card) {
    switch (card.direction) {
      case CardDirection.targetToNative:
        cardTargetToNative = card;
      case CardDirection.nativeToTarget:
        cardNativeToTarget = card;
      default:
        readingCards[card.direction] = card;
    }
  }

  /// Adds the reading cards [imported], a word as its lesson file has it,
  /// turns on that this word has none of yet (#470). A card the word has,
  /// on or off, is left as it is: importing a file again never turns back on
  /// a card turned off in the app. Returns whether any was added.
  bool addImportedCards(SharedVocab imported) {
    var added = false;
    for (final card in imported.readingCards.values) {
      if (readingCards.containsKey(card.direction)) continue;
      readingCards[card.direction] = SrsCard(
        direction: card.direction,
        isEnabled: card.isEnabled,
      );
      added = true;
    }
    return added;
  }

  /// The JSON key [readingCards] are saved under, by direction name. Data
  /// saved before #470 has none.
  static const readingCardsField = 'readingCards';

  static Map<CardDirection, SrsCard> readingCardsFromJson(Object? json) {
    if (json is! Map) return {};
    return {
      for (final direction in CardDirection.readingCards)
        if (json[direction.name] is Map)
          direction: SrsCard.fromJson({
            ...Map<String, dynamic>.from(json[direction.name] as Map),
            'direction': direction.name,
          }),
    };
  }

  static bool isBlank(String? value) => value == null || value.trim().isEmpty;

  /// The TTS text in a saved vocab or sentence, under [ttsField] or, in data
  /// saved before the rename, [legacyTtsField].
  static String? ttsFromJson(Map<String, dynamic> json) {
    final key = json.containsKey(ttsField) ? ttsField : legacyTtsField;
    return json[key] as String?;
  }

  /// Renames a [legacyTtsField] key of [json] to [ttsField], unless [json]
  /// already has a [ttsField] key, which wins.
  static Map<String, V> _renameLegacyTtsKey<V>(Map<String, V> json) {
    if (!json.containsKey(legacyTtsField)) return json;
    final legacy = json.remove(legacyTtsField) as V;
    json.putIfAbsent(ttsField, () => legacy);
    return json;
  }

  String? valueOf(String field) {
    switch (field) {
      case audioField:
        return audioUrl;
      case notesField:
        return notes;
      case disambiguationField:
        return disambiguation;
      case ttsField:
        return ttsText;
    }
    throw ArgumentError.value(field, 'field');
  }

  void _write(String field, String? value) {
    switch (field) {
      case audioField:
        audioUrl = value;
      case notesField:
        notes = value ?? '';
      case disambiguationField:
        disambiguation = value ?? '';
      case ttsField:
        ttsText = value;
      default:
        throw ArgumentError.value(field, 'field');
    }
  }

  /// A manual edit. Wins over imports; clearing a field locks it as empty.
  /// No-op when the value is unchanged, so saving a dialog does not lock fields.
  bool setManual(String field, String? value) {
    final next = isBlank(value) ? null : value;
    final currentRaw = valueOf(field);
    final current = isBlank(currentRaw) ? null : currentRaw;
    if (next == current) return false;
    _write(field, next);
    meta[field] = const DetailMeta(DetailOrigin.manual);
    return true;
  }

  /// An imported value. Returns true if the stored value changed.
  bool mergeImport(String field, String? incoming, {String? lessonId}) {
    if (isBlank(incoming)) return false;
    final current = valueOf(field);
    final m = meta[field];
    if (isBlank(current)) {
      if (m?.origin == DetailOrigin.manual) {
        _addAlternate(field, incoming!);
        return false;
      }
      _write(field, incoming);
      meta[field] = DetailMeta(DetailOrigin.imported, lessonId);
      return true;
    }
    if (current == incoming) return false;
    final ownedByThisLesson =
        lessonId != null &&
        m?.origin != DetailOrigin.manual &&
        m?.lessonId == lessonId;
    if (ownedByThisLesson) {
      _write(field, incoming);
      alternates[field]?.remove(incoming);
      return true;
    }
    _addAlternate(field, incoming!);
    return false;
  }

  /// Gives values with no recorded writer to [lessonId].
  void stampUnowned(String lessonId) {
    for (final field in detailFields) {
      if (!isBlank(valueOf(field)) && !meta.containsKey(field)) {
        meta[field] = DetailMeta(DetailOrigin.imported, lessonId);
      }
    }
  }

  /// Gives the values [from], a lesson, wrote to [to]: the lesson that
  /// now holds the word in its place (*Regroup words*), so a later import of
  /// [from]'s file into [to] still updates them.
  void moveLessonOwner(String from, String to) {
    for (final entry in [...meta.entries]) {
      if (entry.value.lessonId == from) {
        meta[entry.key] = DetailMeta(entry.value.origin, to);
      }
    }
  }

  /// Copies one field, its provenance and its alternates from [from] (undo).
  void restoreField(String field, SharedVocab from) {
    _write(field, from.valueOf(field));
    final m = from.meta[field];
    if (m == null) {
      meta.remove(field);
    } else {
      meta[field] = m;
    }
    final alt = from.alternates[field];
    if (alt == null) {
      alternates.remove(field);
    } else {
      alternates[field] = [...alt];
    }
  }

  void _addAlternate(String field, String value) {
    if (value == valueOf(field)) return;
    final list = alternates.putIfAbsent(field, () => []);
    if (list.contains(value)) return;
    list.add(value);
    while (list.length > _maxAlternates) {
      list.removeAt(0);
    }
  }

  /// A copy of these details and cards, progress included, for an entry that
  /// stops sharing them (#211). Each card gets the id [cardId] gives for its
  /// own, so that two devices making the same copy make the same cards.
  SharedVocab copyWithProgress(String Function(String cardId) cardId) {
    Map<String, dynamic> card(SrsCard c) => {...c.toJson(), 'id': cardId(c.id)};
    final json = toJson();
    return SharedVocab.fromJson({
      ...json,
      'cardTargetToNative': card(cardTargetToNative),
      'cardNativeToTarget': card(cardNativeToTarget),
      if (readingCards.isNotEmpty)
        readingCardsField: {
          for (final c in readingCards.values) c.direction.name: card(c),
        },
    });
  }

  /// Same details, fresh progress. Used when a vocab is split off by id change.
  SharedVocab detachedCopy() => SharedVocab(
    audioUrl: audioUrl,
    useAudio: useAudio,
    ttsText: ttsText,
    notes: notes,
    disambiguation: disambiguation,
    cardTargetToNative: SrsCard(
      direction: CardDirection.targetToNative,
      isEnabled: cardTargetToNative.isEnabled,
      backNotes: cardTargetToNative.backNotes,
      frontHint: cardTargetToNative.frontHint,
    ),
    cardNativeToTarget: SrsCard(
      direction: CardDirection.nativeToTarget,
      isEnabled: cardNativeToTarget.isEnabled,
      backNotes: cardNativeToTarget.backNotes,
      frontHint: cardNativeToTarget.frontHint,
    ),
    readingCards: {
      for (final card in readingCards.values)
        card.direction: SrsCard(
          direction: card.direction,
          isEnabled: card.isEnabled,
          backNotes: card.backNotes,
          frontHint: card.frontHint,
        ),
    },
    meta: {...meta},
    alternates: {
      for (final e in alternates.entries) e.key: [...e.value],
    },
  );

  Map<String, dynamic> toJson() => {
    'audioUrl': audioUrl,
    'useAudio': useAudio,
    ttsField: ttsText,
    'notes': notes,
    'disambiguation': disambiguation,
    'cardTargetToNative': cardTargetToNative.toJson(),
    'cardNativeToTarget': cardNativeToTarget.toJson(),
    if (readingCards.isNotEmpty)
      readingCardsField: {
        for (final card in readingCards.values)
          card.direction.name: card.toJson(),
      },
    'meta': meta.map((k, v) => MapEntry(k, v.toJson())),
    'alternates': alternates,
  };

  factory SharedVocab.fromJson(Map<String, dynamic> json) => SharedVocab(
    audioUrl: json['audioUrl'] as String?,
    useAudio: json['useAudio'] as bool? ?? true,
    ttsText: ttsFromJson(json),
    notes: json['notes'] as String? ?? '',
    disambiguation: json['disambiguation'] as String? ?? '',
    cardTargetToNative: SrsCard.fromJson(
      Map<String, dynamic>.from(json['cardTargetToNative'] as Map),
    ),
    cardNativeToTarget: SrsCard.fromJson(
      Map<String, dynamic>.from(json['cardNativeToTarget'] as Map),
    ),
    readingCards: readingCardsFromJson(json[readingCardsField]),
    meta: _renameLegacyTtsKey({
      for (final e in (json['meta'] as Map? ?? const {}).entries)
        e.key as String: DetailMeta.fromJson(
          Map<String, dynamic>.from(e.value as Map),
        ),
    }),
    alternates: _renameLegacyTtsKey({
      for (final e in (json['alternates'] as Map? ?? const {}).entries)
        e.key as String: (e.value as List).map((x) => x.toString()).toList(),
    }),
  );
}
