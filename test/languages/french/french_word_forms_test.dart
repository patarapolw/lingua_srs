import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/french/french_word_forms.dart';

void main() {
  void has(String word, String forms) => expect(
    FrenchWordForms.of(word).all,
    containsAll(forms.split(' ')),
    reason: word,
  );

  test('regular verbs in the present, and their participle', () {
    has('parler', 'parle parles parlons parlez parlent parlé parlée parlés');
    has('finir', 'finis finit finissons finissez finissent fini');
    has('vendre', 'vends vend vendons vendez vendent vendu');
    has('rompre', 'romps rompt rompons rompu');
  });

  test('verbs in -er whose spelling changes', () {
    has('manger', 'mange mangeons');
    has('commencer', 'commence commençons commencez');
    has('acheter', 'achète achètes achetons achètent');
    has('appeler', 'appelle appelons appellent');
    has('jeter', 'jette jetons');
    has('préférer', 'préfère préférons');
    has('célébrer', 'célèbre célébrons');
    has('payer', 'paie paye payons');
    has('nettoyer', 'nettoie nettoyons');
    has('créer', 'crée créons créé');
  });

  test('irregular verbs, and those made from them', () {
    has('être', 'suis es est sommes êtes sont été');
    has('avoir', 'ai as a avons avez ont eu');
    has('aller', 'vais vas va allons allez vont allé');
    has('faire', 'fais fait faisons faites font');
    has('comprendre', 'comprends comprennent compris comprise');
    has('devenir', 'devient deviennent devenu');
    has('ouvrir', 'ouvre ouvrons ouvert');
    has('craindre', 'crains craignons craint');
    has('écrire', 'écris écrivons écrit');
    has('connaître', 'connais connaît connaissons connu');
    has('naitre', 'nais naît né');
    has('devoir', 'dois doivent dû due devoirs');
  });

  test('the other tenses of regular verbs', () {
    has('parler', 'parlais parlions parlerai parlerait parla parlant');
    has('parler', 'parlâmes parlèrent parliez parleront');
    has('manger', 'mangeait mangions mangera mangea mangeant mangèrent');
    has('commencer', 'commençait commencions commença commençant');
    has('acheter', 'achetait achètera');
    has('appeler', 'appelait appellera');
    has('payer', 'paiera payera payait');
    has('préférer', 'préférera préfèrera');
    has('envoyer', 'enverra envoyait envoie');
    has('finir', 'finissait finira finisse finissant finîmes');
    has('vendre', 'vendait vendra vende vendit');
  });

  test('the other tenses of irregular verbs', () {
    has('être', 'étais était étions sera serait soit soyez fut furent étant');
    has('avoir', 'avait aura aurait ait ayez eut ayant');
    has('aller', 'allait ira irait aille alla allèrent');
    has('faire', 'faisait fera fasse fassions fit');
    has('voir', 'voyait verra voie vit');
    has('prévoir', 'prévoira prévoyait');
    has('venir', 'venait viendra vienne vint vînmes');
    has('pouvoir', 'pouvait pourra puisse put');
    has('savoir', 'savait saura sache sut sachant');
    has('vouloir', 'voulait voudrais veuille');
    has('devoir', 'devait devrait doive dut');
    has('recevoir', 'recevait recevra reçoive reçut');
    has('falloir', 'fallait faudra faille fallut');
    has('craindre', 'craignait craindra craigne craignit');
    has('écrire', 'écrivait écrira écrivit');
  });

  test('plurals and feminines of nouns and adjectives', () {
    has('livre', 'livres');
    has('cheval', 'chevaux');
    has('gâteau', 'gâteaux');
    has('œil', 'yeux');
    has('beau', 'bel belle beaux belles');
    has('heureux', 'heureuse heureuses');
    has('actif', 'active actifs');
    has('premier', 'première premiers');
    has('acteur', 'actrice');
    has('chanteur', 'chanteuse');
    has('italien', 'italienne');
    has('blanc', 'blanche');
    has('étudiant', 'étudiante étudiants');
    has('petit', 'petite petites');
    has('inquiet', 'inquiète');
    expect(FrenchWordForms.of('bras').all, isEmpty);
    expect(FrenchWordForms.of('prix').all, isEmpty);
  });

  test('a word is not given the forms of another', () {
    for (final (word, other) in [
      ('port', 'porte'),
      ('son', 'sonne'),
      ('regard', 'regarde'),
      ('appel', 'appelle'),
      ('étranger', 'étrange'),
      ('mer', 'mes'),
      ('mer', 'mère'),
      ('noir', 'nois'),
      ('moi', 'mois'),
      ('plaire', 'plus'),
      ('devoir', 'devant'),
      ('pendre', 'pendant'),
      ('sentir', 'se'),
      ('venir', 'vie'),
      ('installer', 'instira'),
      ('chant', 'chante'),
    ]) {
      expect(
        FrenchWordForms.of(word).all,
        isNot(contains(other)),
        reason: '$word: $other',
      );
    }
    for (final word in ['', 'a', 'se lever', "aujourd'hui", '한국어', 'x2']) {
      expect(FrenchWordForms.of(word).all, isEmpty, reason: word);
    }
  });

  test('wordsWith gives the words a form can be of', () {
    void from(String form, Set<String> words) => expect(
      FrenchWordForms.wordsWith(form),
      containsAll(words),
      reason: form,
    );
    from('suis', {'être', 'suivre'});
    from('parlons', {'parler'});
    from('mangeons', {'manger'});
    from('commençons', {'commencer'});
    from('appelle', {'appeler'});
    from('lève', {'lever'});
    from('célèbre', {'célébrer'});
    from('yeux', {'œil'});
    from('chevaux', {'cheval'});
    from('livres', {'livre', 'livrer'});
    from('belles', {'beau'});
    from('heureuse', {'heureux'});
    from('mangeait', {'manger'});
    from('commençait', {'commencer'});
    from('achètera', {'acheter'});
    from('appellera', {'appeler'});
    from('paiera', {'payer'});
    from('enverra', {'envoyer'});
    from('finissait', {'finir'});
    from('vendra', {'vendre'});
    from('serait', {'être'});
    from('vit', {'vivre', 'voir'});
    // Typed without accents.
    from('etes', {'être'});
    from('achete', {'acheter'});
    expect(FrenchWordForms.wordsWith('table'), isNot(contains('table')));
  });
}
