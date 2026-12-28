import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../languages/japanese/jmdict/jmdict_store.dart';
import '../languages/korean/krdict/krdict_store.dart';
import '../services/dictionary/wiktionary/wiktionary_store.dart';

/// Who made the dictionaries that lessons and meanings come from, each with
/// a link to its licence, opened from About in Settings. Their licences ask
/// for this credit; JMdict's names a screen like this one, "accessed from a
/// menu". Name a new dictionary in [names] too, which Settings shows.
class DictionarySourcesView extends StatelessWidget {
  const DictionarySourcesView({super.key});

  /// The sources, as the row in Settings lists them.
  static const names = 'JMdict, Tatoeba, Korean Basic Dictionary, Wiktionary';

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const DictionarySourcesView()),
  );

  static const _sources = [
    (
      key: 'jmdict-credit',
      title: 'JMdict',
      credit:
          'Japanese. By the Electronic Dictionary Research and Development '
          'Group, used under its licence (CC BY-SA 4.0).',
      url: JmdictStore.licenceUrl,
    ),
    (
      key: 'tatoeba-credit',
      title: 'Tatoeba',
      credit:
          'Example sentences in JMdict lessons. From the Tatoeba Project, '
          'used under CC BY 2.0 FR. Each sentence links to its page there, '
          'which names its author.',
      url: JmdictStore.examplesLicenceUrl,
    ),
    (
      key: 'krdict-credit',
      title: 'Korean Basic Dictionary (한국어기초사전)',
      credit:
          'By the National Institute of Korean Language, used under CC BY-SA '
          '2.0 KR.',
      url: KrdictStore.licenceUrl,
    ),
    (
      key: 'wiktionary-credit',
      title: 'Wiktionary',
      credit:
          'Words of Mandarin, Cantonese, Spanish, French, German, Italian, '
          'Portuguese, Russian and Vietnamese, by the contributors of English '
          'Wiktionary, extracted by Kaikki and converted for this app, used '
          'under CC BY-SA 4.0. Each word links to its page.',
      url: WiktionaryStore.licenceUrl,
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dictionary sources')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Lessons made from a dictionary, and meanings filled in from '
                'one, are from these. Tap one for its licence.',
              ),
              const SizedBox(height: 8),
              for (final source in _sources)
                ListTile(
                  key: ValueKey(source.key),
                  contentPadding: EdgeInsets.zero,
                  title: Text(source.title),
                  subtitle: Text(source.credit),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => launchUrl(
                    Uri.parse(source.url),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
