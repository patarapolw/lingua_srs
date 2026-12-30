import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/ai/ai_question_suggestions.dart';

/// The questions the AI chats offer for French, after the shared ones.
void main() {
  List<String> own(
    String word,
    List<String> categories, {
    bool hasSentence = false,
  }) {
    List<String> of(String language) => AiQuestionSuggestions.wordFollowUps(
      language: language,
      word: word,
      hasSentence: hasSentence,
      verbOrAdjective: AiQuestionSuggestions.isVerbOrAdjective(
        language: language,
        word: word,
        categories: categories,
      ),
      categories: categories,
    );
    final shared = of('es').toSet();
    return [
      for (final question in of('fr'))
        if (!shared.contains(question)) question,
    ];
  }

  const last = [
    'Is "w" a false friend of an English word?',
    'How is "w" pronounced? Which letters are silent?',
  ];
  List<String> about(String word, List<String> questions) => [
    for (final question in questions) question.replaceAll('"w"', '"$word"'),
  ];

  test('a noun is asked about its gender and article', () {
    expect(
      own('maison', ['nouns']),
      about('maison', [
        'How can I remember the gender of "w"? Does its ending help?',
        'When do I use un or une, le or la, and du or de la with "w"?',
        ...last,
        'Quiz me on "w" with 3 short questions.',
      ]),
    );
  });

  test('a verb is asked about its forms and what goes with it', () {
    final verb = about('parler', [
      'Does "w" take avoir or être in the passé composé?',
      'How does "w" conjugate? Show the main tenses.',
      'Which prepositions go with "w", such as à or de?',
      'Can "w" be used with se? How does its meaning change?',
      ...last,
      'Quiz me on "w" in sentences, 3 questions.',
    ]);
    expect(own('parler', ['verbs']), verb);
    // Guessed from how it is written when its section doesn't say.
    expect(own('parler', ['Lesson 1']), verb);
    expect(
      own('se lever', ['verbs']),
      contains('How does "se lever" differ from the same verb without se?'),
    );
  });

  test('an adjective is asked about its place and forms', () {
    for (final label in ['adjectives', 'adj']) {
      expect(
        own('grand', [label]),
        about('grand', [
          'Does "w" go before or after the noun? Does that change its '
              'meaning?',
          'How do the feminine and plural of "w" look and sound?',
          ...last,
          'Quiz me on "w" with 3 short questions.',
        ]),
        reason: label,
      );
    }
  });

  test('any other word gets only what fits every word', () {
    final any = [...last, 'Quiz me on "w" with 3 short questions.'];
    expect(own('demain', ['adverbs']), about('demain', any));
    expect(own('elle', ['pronouns']), about('elle', any));
    expect(own('maison', ['Lesson 1']), about('maison', any));
  });

  test('a sentence is asked how formal it is', () {
    expect(
      own('maison', ['nouns'], hasSentence: true).first,
      'Is this sentence formal or casual? How would I say it the other way?',
    );
  });

  test('the regions of French have them, and keep their own AI state', () {
    expect(AiQuestionSuggestions.languageCode('French'), 'fr');
    expect(AiQuestionSuggestions.languageCode('fr-CA'), 'fr');
    expect(AiQuestionSuggestions.learnerKey('fr-CA'), 'fr-ca');
  });
}
