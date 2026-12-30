import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/french/french_support.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/sentence.dart';
import 'package:lingua_srs/models/vocab_item.dart';
import 'package:lingua_srs/models/vocab_merge_record.dart';
import 'package:lingua_srs/services/search/text_search.dart';
import 'package:lingua_srs/services/search/vocab_picker_search.dart';
import 'package:lingua_srs/services/study/word_readiness.dart';

const _french = FrenchSupport();

VocabGroup _word(String word, String meaning, {String language = 'fr'}) =>
    VocabGroup(
      id: '$word $meaning',
      entry: VocabItem(
        id: word,
        targetWord: word,
        translation: meaning,
        pos: '',
      ),
      reviews: 0,
      language: language,
    );

void main() {
  test('French has its support, in every region', () {
    for (final tag in ['fr', 'fr-CA', 'fr_FR']) {
      expect(LanguageSupport.of(tag), isA<FrenchSupport>(), reason: tag);
    }
  });

  group('in its own example', () {
    test('a form is marked and blanked, as a whole word', () {
      for (final (word, sentence, marked) in [
        ('manger', 'Nous mangeons ici.', 'Nous **mangeons** ici.'),
        ('aimer', "J'aime l'eau.", "J'**aime** l'eau."),
        ('eau', "Les eaux de l'Eaux-Vives", "Les **eaux** de l'**Eaux**-Vives"),
        ('être', 'Êtes-vous là ?', '**Êtes**-vous là ?'),
        ('parler', "Il m'a parlé.", "Il m'a **parlé**."),
        ('parler', 'Je parlerai demain.', 'Je **parlerai** demain.'),
        ('être', "C'était bien.", "C'**était** bien."),
        ('cheval', 'Deux chevaux', 'Deux **chevaux**'),
        ('beau', 'Une belle maison', 'Une **belle** maison'),
        // Not inside another word: va in vase, est in reste.
        ('aller', 'Le vase va là.', 'Le vase **va** là.'),
        ('être', 'Le reste est ici.', 'Le reste **est** ici.'),
        // As written first.
        ('livre', 'Il livre des livres.', 'Il **livre** des livres.'),
      ]) {
        expect(
          Sentence.suggestEmphasis(sentence, word, target: _french),
          marked,
        );
      }
      expect(
        Sentence.clozeOf(
          "Aujourd'hui, elle va bien.",
          targetWord: 'aller',
          target: _french,
        ),
        "Aujourd'hui, elle (___) bien.",
      );
    });

    test('a verb with its pronoun is one place, in both its parts', () {
      for (final (word, sentence, marked) in [
        ('se lever', 'Je me lève tôt.', 'Je **me lève** tôt.'),
        ('se lever', 'Nous nous levons.', 'Nous **nous levons**.'),
        ('se lever', "Je ne me suis pas levé.", 'Je ne **me suis pas levé**.'),
        ('se lever', 'Elle s’est levée.', 'Elle **s’est levée**.'),
        ('se lever', 'Je vais me lever.', 'Je vais **me lever**.'),
        ('se lever', 'Il faut se lever.', 'Il faut **se lever**.'),
        ('se lever', 'Lève-toi !', '**Lève-toi** !'),
        ("s'appeler", "Je m'appelle Paul.", "Je **m'appelle** Paul."),
        ("s'en aller", "Je m'en vais.", "Je **m'en vais**."),
        ("s'en aller", "Va-t'en !", "**Va-t'en** !"),
        ('se souvenir de', "Je m'en souviens.", "Je **m'en souviens**."),
        (
          'se changer les idées',
          'Elle se change les idées.',
          'Elle **se change les idées**.',
        ),
        // Only the participle of a verb without a pronoun.
        ('manger', "J'ai mangé.", "J'ai **mangé**."),
        ('laver', 'Je me lave.', 'Je me **lave**.'),
        // Not without its pronoun.
        ('se lever', 'Il lève la main.', 'Il lève la main.'),
      ]) {
        expect(
          Sentence.suggestEmphasis(sentence, word, target: _french),
          marked,
        );
      }
      expect(
        Sentence.clozeOf(
          'Je me lève tôt.',
          targetWord: 'se lever',
          target: _french,
        ),
        'Je (___) tôt.',
      );
    });

    test('Spanish and unknown languages are not changed', () {
      for (final tag in ['es', 'en', null]) {
        expect(LanguageSupport.of(tag).inflectedForms('parler'), isNull);
      }
    });
  });

  group('in any sentence', () {
    bool found(String word, String sentence) =>
        SentenceWords([sentence]).hasAny(_french.findInSentences(word));

    test('a word is found by its forms', () {
      for (final (word, sentence) in [
        ('manger', 'Nous mangeons du pain.'),
        ('manger', 'Paul mange du pain.'),
        ('aimer', "J'aime le chocolat."),
        ('aimer', 'J’aime le chocolat.'),
        ('être', 'Paris est belle.'),
        ('être', 'Je suis là.'),
        ('avoir', 'Il y a un chat.'),
        ('aller', 'Où vas-tu ?'),
        ('faire', 'Il le fait.'),
        ('porter', 'Elle porte une robe.'),
        ('porter', 'Je ne porte pas de robe.'),
        ('appeler', "Il s'appelle Paul."),
        ('parler', 'Il a déjà parlé.'),
        ('partir', 'Elles sont parties.'),
        ('parler', 'Elle parlait trop.'),
        ('parler', 'Paul parlera demain.'),
        ('vouloir', 'Je voudrais un café.'),
        ('voir', 'On verra.'),
        ('manger', 'Il lit en mangeant.'),
        ('avoir', 'Nous avions un chat.'),
        ('porter', 'Nous les portions.'),
        ('avion', 'Deux avions'),
        ('boire', 'Il but son café.'),
        ('but', "C'est le but du jeu."),
        ('vivant', 'Il est vivant.'),
        ('cheval', 'Les chevaux courent.'),
        ('beau', 'Quelle belle maison !'),
        ('livre', "J'ai trois livres."),
        ('livre', 'Je le vois, le livre.'),
        ('homme', "L'homme est là."),
        ('eau', "Un verre d'eau"),
        ('est', "Dans l'est du pays"),
        ('lit', 'Je suis au lit.'),
      ]) {
        expect(found(word, sentence), isTrue, reason: '$word: $sentence');
      }
    });

    test('a verb with its pronoun is found with its own subject', () {
      for (final (word, sentence, expected) in [
        ('se lever', 'Je me lève tôt.', true),
        ('se lever', 'Paul se lèvera.', true),
        ('se lever', 'Elles se sont levées.', true),
        ('se lever', 'Tu dois te lever.', true),
        ('se lever', 'Il faut se lever.', true),
        ('se lever', 'Lève-toi !', true),
        ("s'appeler", "Comment t'appelles-tu ?", true),
        ("s'appeler", 'Comment vous appelez-vous ?', true),
        ('se lever', 'Il lève la main.', false),
        ("s'appeler", "Il m'appelle demain.", false),
        ("s'appeler", 'Je vous appelle demain.', false),
        ("s'en aller", 'Je vais là.', false),
      ]) {
        expect(found(word, sentence), expected, reason: '$word: $sentence');
      }
    });

    test('a word is not found by a form of another', () {
      for (final (word, sentence) in [
        // Forms of two words.
        ('suivre', 'Je suis là.'),
        ('livrer', 'Je lis le livre.'),
        ('livre', 'Il livre une pizza.'),
        ('est', 'Paris est belle.'),
        ('est', "Il l'est."),
        ('être', "À l'est du pays"),
        ('être', "J'aime l'été."),
        ('porter', 'Ferme la porte.'),
        ('porte', 'Elle porte une robe.'),
        ('avion', 'Nous avions un chat.'),
        ('partir', 'Une partie du pays'),
        ('marcher', 'Je vais au marché.'),
        ('fait', 'Paul fait du vélo.'),
        ('lit', 'Marie lit.'),
        ('but', 'Il but son café.'),
        ('boire', "C'est le but du jeu."),
        ('avoir', 'Deux avions'),
        ('porter', 'Deux portions'),
        ('venir', "C'est la vie."),
        ('voir', 'Il vit à Paris.'),
        ('intéresser', 'Un livre intéressant'),
        ('devoir', "Je suis devant l'école."),
        ('mai', 'Mais non !'),
        ('fil', 'Mon fils est là.'),
        ('taire', 'Tu es là.'),
        // Inside another word.
        ('aller', 'Un vase'),
        ('être', 'Le reste'),
        ('avoir', "Aujourd'hui"),
        ('an', 'Dans la maison'),
      ]) {
        expect(found(word, sentence), isFalse, reason: '$word: $sentence');
      }
    });
  });

  group('word forms', () {
    test('forms of one word are similar words, and share a key', () {
      for (final (word, form) in [
        ('parler', 'parlons'),
        ('manger', 'mange'),
        ('aller', 'vais'),
        ('aller', 'irait'),
        ('parler', 'parlait'),
        ('cheval', 'chevaux'),
        ('beau', 'belle'),
        ('œil', 'yeux'),
        ('lever', 'lève'),
      ]) {
        expect(_french.areWordForms(word, form), isTrue, reason: form);
        expect(_french.areWordForms(form, word), isTrue, reason: form);
        expect(
          _french
              .wordFormKeys(word)
              .toSet()
              .intersection(_french.wordFormKeys(form).toSet()),
          isNotEmpty,
          reason: form,
        );
      }
    });

    test('forms that are often another word are not', () {
      for (final (word, form) in [
        ('livrer', 'livre'),
        ('être', 'est'),
        ('être', 'été'),
        ('suivre', 'suis'),
        ('porter', 'porte'),
        ('porter', 'portions'),
        ('boire', 'but'),
        ('étudier', 'étudiant'),
        ('fil', 'fils'),
        ('parler', 'parler'),
      ]) {
        expect(_french.areWordForms(word, form), isFalse, reason: form);
      }
    });

    test('Find duplicates pairs a word with its form', () {
      final pairs = VocabPickerSearch.likelyDuplicates([
        _word('aller', 'to go'),
        _word('vais', 'am going'),
        _word('livre', 'book'),
        _word('livrer', 'to deliver'),
      ]);
      expect(
        [
          for (final pair in pairs)
            {pair.a.entry.targetWord, pair.b.entry.targetWord},
        ],
        [
          {'aller', 'vais'},
        ],
      );
    });
  });

  group('search', () {
    bool matches(
      String query,
      String text, {
      String translation = '',
      String? language = 'fr',
    }) => TextSearch.matches(
      query: query,
      targetText: text,
      translationText: translation,
      target: LanguageSupport.of(language),
    );

    test('a sentence is found by any form of its words', () {
      expect(matches('manger', 'Nous mangeons.'), isTrue);
      expect(matches('mangeons', 'Il faut manger.'), isTrue);
      expect(matches('etre', 'Êtes-vous là ?'), isTrue);
      expect(matches('serait', 'être ici'), isTrue);
      expect(matches('manger', 'Il mangeait.'), isTrue);
      expect(matches('achete', 'Il faut acheter du pain.'), isTrue);
      expect(matches('cheval', 'Deux chevaux'), isTrue);
      expect(matches('se lever', 'Je me lève.'), isTrue);
      expect(matches("s'appeler", 'Je m’appelle Paul.'), isTrue);
      expect(matches('se lever', 'Je me lave.'), isFalse);
      expect(matches('suivre', 'être ici'), isFalse);
      expect(matches('aller', 'un vase'), isFalse);
    });

    test('words of other languages keep to their own forms', () {
      // Forms by the French rules: chat and chats, parler and parle.
      for (final language in ['es', 'en', 'ko', null]) {
        expect(matches('parler', 'parle', language: language), isFalse);
        expect(matches('animal', 'animaux', language: language), isFalse);
      }
      expect(matches('final', 'x', translation: 'finals'), isTrue);
      expect(matches('animal', 'x', translation: 'animaux'), isFalse);
      // Korean's still apply in any text.
      expect(matches('먹다', '밥을 먹어요', language: 'es'), isTrue);
    });

    test('a word is found by its form, after the word as typed', () {
      final words = [
        _word('livrer', 'to deliver'),
        _word('livre', 'book'),
        _word('être', 'to be'),
        _word('suivre', 'to follow'),
        _word('se lever', 'to get up'),
        _word('parler', 'to speak', language: 'es'),
      ];
      List<String> search(String query) => [
        for (final group in VocabPickerSearch.searchAll(query, words))
          group.entry.targetWord,
      ];
      expect(search('livre'), ['livre', 'livrer']);
      expect(search('suis'), ['suivre', 'être']);
      expect(search('etre').first, 'être');
      expect(search('lève'), ['se lever']);
      expect(search('me lève'), ['se lever']);
      expect(search('parlons'), isEmpty);
      expect(search('follow'), ['suivre']);
    });
  });
}
