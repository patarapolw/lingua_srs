import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_data.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_store.dart';
import 'package:lingua_srs/languages/japanese/jmdict/jmdict_xml.dart';

/// A few entries as JMdict's XML writes them.
const jmdictSampleXml = '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE JMdict [
<!ENTITY n "noun (common) (futsuumeishi)">
<!ENTITY v1 "Ichidan verb">
<!ENTITY v5m "Godan verb with 'mu' ending">
<!ENTITY vt "transitive verb">
<!ENTITY vs "noun or participle which takes the aux. verb suru">
<!ENTITY adj-i "adjective (keiyoushi)">
<!ENTITY v2w-s "Nidan verb (lower class) with 'u' ending and 'we' conjugation (archaic)">
<!ENTITY food "food, cooking">
<!ENTITY med "medicine">
<!ENTITY uk "word usually written using kana alone">
<!ENTITY ksb "Kansai-ben">
<!ENTITY sK "search-only kanji form">
]>
<!-- JMdict created: 2026-12-24 -->
<JMdict>
<entry>
<ent_seq>1001</ent_seq>
<k_ele>
<keb>食べる</keb>
<ke_pri>ichi1</ke_pri>
<ke_pri>nf25</ke_pri>
</k_ele>
<r_ele>
<reb>たべる</reb>
<re_pri>ichi1</re_pri>
</r_ele>
<sense>
<pos>&v1;</pos>
<pos>&vt;</pos>
<gloss>to eat</gloss>
<example>
<ex_srce exsrc_type="tat">101</ex_srce>
<ex_text>食べた</ex_text>
<ex_sent xml:lang="jpn">昨日、寿司を食べた。</ex_sent>
<ex_sent xml:lang="eng">I ate sushi yesterday.</ex_sent>
</example>
<example>
<ex_srce exsrc_type="tat">102</ex_srce>
<ex_text>食べる</ex_text>
<ex_sent xml:lang="jpn">何を食べる？</ex_sent>
</example>
</sense>
<sense>
<misc>&uk;</misc>
<gloss>to live on (e.g. a salary)</gloss>
</sense>
</entry>
<entry>
<ent_seq>1002</ent_seq>
<k_ele>
<keb>寿し</keb>
<ke_inf>&sK;</ke_inf>
</k_ele>
<k_ele>
<keb>寿司</keb>
<ke_pri>spec1</ke_pri>
</k_ele>
<r_ele>
<reb>すし</reb>
<re_pri>spec1</re_pri>
</r_ele>
<sense>
<pos>&n;</pos>
<field>&food;</field>
<misc>&uk;</misc>
<gloss>sushi</gloss>
</sense>
</entry>
<entry>
<ent_seq>1003</ent_seq>
<k_ele>
<keb>粥</keb>
</k_ele>
<r_ele>
<reb>かゆ</reb>
</r_ele>
<sense>
<pos>&n;</pos>
<field>&food;</field>
<gloss>rice porridge</gloss>
<gloss>congee &amp; gruel</gloss>
</sense>
</entry>
<entry>
<ent_seq>1004</ent_seq>
<k_ele>
<keb>注射</keb>
<ke_pri>news1</ke_pri>
<ke_pri>nf10</ke_pri>
</k_ele>
<r_ele>
<reb>ちゅうしゃ</reb>
<re_pri>news1</re_pri>
<re_pri>nf10</re_pri>
</r_ele>
<sense>
<pos>&n;</pos>
<pos>&vs;</pos>
<field>&med;</field>
<gloss>injection</gloss>
</sense>
</entry>
<entry>
<ent_seq>1005</ent_seq>
<k_ele>
<keb>汁</keb>
</k_ele>
<r_ele>
<reb>しる</reb>
</r_ele>
<sense>
<pos>&n;</pos>
<gloss>juice</gloss>
</sense>
<sense>
<pos>&n;</pos>
<field>&food;</field>
<gloss>soup</gloss>
</sense>
</entry>
<entry>
<ent_seq>1006</ent_seq>
<r_ele>
<reb>しんどい</reb>
</r_ele>
<sense>
<pos>&adj-i;</pos>
<dial>&ksb;</dial>
<gloss>tired</gloss>
</sense>
<sense>
<pos>&v2w-s;</pos>
<gloss>to be tired</gloss>
</sense>
</entry>
</JMdict>
''';

final (JmdictHeader, List<JmdictEntry>) jmdictSample = JmdictXml.read(
  const LineSplitter().convert(jmdictSampleXml),
);

/// The sample as the file the app downloads.
Uint8List jmdictSampleFile() => jmdictFile(jmdictSample.$2);

/// [entries], with the sample's tags, as the file the app downloads.
Uint8List jmdictFile(List<JmdictEntry> entries) => Uint8List.fromList(
  gzip.encode(
    utf8.encode(
      '${JmdictFormat.encode(jmdictSample.$1, entries).join('\n')}\n',
    ),
  ),
);

/// A store that keeps its file in memory, and downloads [offered] with no
/// network.
class MemoryJmdictStore extends JmdictStore {
  MemoryJmdictStore({
    this.kept,
    Uint8List? offered,
    String date = '2026-12-24',
    String? sha,
    bool offline = false,
  }) : super(
         newClient: () => MockClient((request) async {
           if (offline) throw http.ClientException('offline');
           final file = offered ?? jmdictSampleFile();
           return request.url.path.endsWith('.gz')
               ? http.Response.bytes(file, 200)
               : http.Response(
                   jsonEncode({
                     'format': JmdictHeader.format,
                     'date': date,
                     'bytes': file.length,
                     'sha256': sha ?? sha256.convert(file).toString(),
                   }),
                   200,
                 );
         }),
       );

  Uint8List? kept;

  @override
  Future<Uint8List?> read() async => kept;

  @override
  Future<void> write(Uint8List bytes) async => kept = bytes;

  @override
  Future<void> remove() async => kept = null;
}
