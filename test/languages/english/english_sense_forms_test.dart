import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/language_support.dart';
import 'package:lingua_srs/models/sentence.dart';

void main() {
  String mark(
    String translation,
    String meaning, {
    String language = 'en',
    bool isVerb = false,
  }) => Sentence.suggestEmphasis(
    translation,
    meaning,
    meaning: LanguageSupport.of(language),
    isVerb: isVerb,
  );

  test('a meaning is found without its leading "to" or article', () {
    expect(mark('I go home.', 'to go'), 'I **go** home.');
    expect(mark('The dog barks.', 'a dog'), 'The **dog** barks.');
    expect(mark('A sun rose.', 'the sun'), 'A **sun** rose.');
    expect(mark('She is pretty.', 'to be pretty'), 'She is **pretty**.');
    expect(mark('Go home!', 'To go'), '**Go** home!');
  });

  test('a meaning found as written is marked whole, and only that', () {
    expect(mark('I want to go home.', 'to go'), 'I want **to go** home.');
    expect(mark('I go to buy a dog.', 'a dog'), 'I go to buy **a dog**.');
  });

  test('it is not found inside another word', () {
    expect(mark('Good dogma, ago.', 'to go; a dog'), 'Good dogma, ago.');
    expect(mark('I went to good shops.', 'to go'), 'I **went** to good shops.');
    expect(mark('I want to google it.', 'to go'), 'I want to google it.');
  });

  test('a verb is found by its regular endings', () {
    expect(mark('She watches TV.', 'to watch'), 'She **watches** TV.');
    expect(mark('He studied.', 'to study'), 'He **studied**.');
    expect(mark('He studies.', 'to study'), 'He **studies**.');
    expect(mark('He played.', 'to play'), 'He **played**.');
    expect(mark('I am making tea.', 'to make'), 'I am **making** tea.');
    expect(mark('It is dying.', 'to die'), 'It is **dying**.');
    expect(mark('We agreed.', 'to agree'), 'We **agreed**.');
    expect(mark('Seeing is good.', 'to see'), '**Seeing** is good.');
    expect(mark('The bus stopped.', 'to stop'), 'The bus **stopped**.');
    expect(mark('I visited him.', 'to visit'), 'I **visited** him.');
    expect(mark('I admitted it.', 'to admit'), 'I **admitted** it.');
  });

  test('a verb is not found as the form of another verb', () {
    expect(mark('I am hoping.', 'to hop'), 'I am hoping.');
    expect(mark('I planted a seed.', 'to see'), 'I planted a seed.');
  });

  test('a common irregular verb is found by its past forms', () {
    expect(mark('I went home.', 'to go'), 'I **went** home.');
    expect(mark('She has gone.', 'to go'), 'She has **gone**.');
    expect(mark('I ate rice.', 'to eat'), 'I **ate** rice.');
    expect(
      mark('He picked up a pen.', 'to pick up'),
      'He **picked up** a pen.',
    );
    expect(mark('He got up early.', 'to get up'), 'He **got up** early.');
  });

  test('the plain verb goes before its other forms', () {
    expect(mark('What did you do?', 'to do'), 'What did you **do**?');
  });

  test('"to be" is not found as "is" or "was"', () {
    expect(mark('She is here.', 'to be'), 'She is here.');
  });

  test('a noun with an article is found in the plural', () {
    expect(mark('The dogs bark.', 'a dog'), 'The **dogs** bark.');
    expect(mark('Big cities', 'a city'), 'Big **cities**');
    expect(mark('Two bus stops', 'a bus stop'), 'Two **bus stops**');
  });

  test('each listed meaning is looked for on its own', () {
    expect(
      mark('I walked, then went home.', 'to go, to walk'),
      'I **walked**, then **went** home.',
    );
  });

  test('a meaning without leading words is found as written, as before', () {
    expect(mark('Two apples', 'apple'), 'Two **apple**s');
    expect(mark('I went home.', 'go'), 'I went home.');
  });

  test('a verb written without "to" is found by its forms', () {
    expect(mark('I went home.', 'go', isVerb: true), 'I **went** home.');
    expect(mark('I go home.', 'go', isVerb: true), 'I **go** home.');
    expect(
      mark('He picked up a pen.', 'pick up', isVerb: true),
      'He **picked up** a pen.',
    );
    expect(mark('I am hoping.', 'hop', isVerb: true), 'I am hoping.');
    expect(mark('She is here.', 'be', isVerb: true), 'She is here.');
    expect(
      mark('I went home.', 'go', isVerb: true, language: ''),
      'I went home.',
    );
  });

  test('notes in brackets are left out of a meaning', () {
    expect(mark('I ate rice.', '(coll.) to eat'), 'I **ate** rice.');
    expect(mark('I ate rice.', '(coll., dated) to eat'), 'I **ate** rice.');
    expect(mark('I ate rice.', '[formal] to eat (a meal)'), 'I **ate** rice.');
    expect(mark('He gave up.', 'to give (something) up'), 'He **gave up**.');
    // In any language, or when the lesson doesn't say which.
    expect(mark('Ich esse.', '(ugs.) esse', language: 'de'), 'Ich **esse**.');
    expect(mark('A dog.', 'dog (animal)', language: ''), 'A **dog**.');
    expect(mark('毎日食べる', '食べる（口語）', language: 'ja'), '毎日**食べる**');
    expect(mark('A (particle).', '(particle)'), 'A **(particle)**.');
  });

  test('only a lesson whose meanings are in English has these rules', () {
    expect(mark('I go home.', 'to go', language: ''), 'I go home.');
    expect(mark('Ich to go.', 'a go', language: 'de'), 'Ich to go.');
    expect(mark('I go home.', 'to go', language: 'en-GB'), 'I **go** home.');
  });
}
