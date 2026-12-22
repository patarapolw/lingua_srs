import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/models/question_offer_entry.dart';
import 'package:lingua_srs/models/typed_question.dart';
import 'package:lingua_srs/services/ai/question_log.dart';
import 'package:lingua_srs/services/ai/question_log_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late File file;
  late SharedPreferences prefs;

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('lingua_srs_question_log_');
    file = File('${directory.path}/${QuestionLogStore.fileName}');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() => directory.deleteSync(recursive: true));

  QuestionOfferEntry entry(int minute) => QuestionOfferEntry(
    at: DateTime.utc(2026, 12, 22, 9, minute),
    discussionId: 'v-sushi:new',
    turn: minute,
    language: 'ja',
    scope: TypedQuestionScope.word,
    wordId: 'v-sushi',
    shown: const [
      OfferedChip.fixed(
        template: 'Give me a mnemonic for "{word}".',
        recent: 0,
      ),
    ],
    outcome: QuestionOfferOutcome.closed,
  );

  String line(QuestionOfferEntry entry) => '${jsonEncode(entry.toJson())}\n';

  test('each turn adds one line to the file', () async {
    final store = QuestionLogStore.inFile(prefs, file);
    await store.append(entry(1));
    await store.append(entry(2));

    expect(file.readAsStringSync(), line(entry(1)) + line(entry(2)));
    expect((await store.read()).map((e) => e.turn), [1, 2]);
    expect(await store.readJsonl(), line(entry(1)) + line(entry(2)));
    expect(prefs.containsKey(QuestionLogStore.prefsKey), isFalse);
  });

  test('a line cut short by a crash is left out, and the next starts on a '
      'line of its own', () async {
    file.writeAsStringSync('${line(entry(1))}{"at":"2026-12-22T09:0');
    final store = QuestionLogStore.inFile(prefs, file);

    await store.append(entry(3));

    expect((await store.read()).map((e) => e.turn), [1, 3]);
    expect(await store.readJsonl(), line(entry(1)) + line(entry(3)));
  });

  test('a restore replaces the file, and clear removes it', () async {
    final store = QuestionLogStore.inFile(prefs, file);
    await store.append(entry(1));

    await store.write([entry(4), entry(5)]);
    expect(file.readAsStringSync(), line(entry(4)) + line(entry(5)));

    await store.clear();
    expect(file.existsSync(), isFalse);
    expect(await store.read(), isEmpty);
    expect(await store.readJsonl(), isEmpty);
  });

  test('on the web, it is kept in a preference', () async {
    final store = QuestionLogStore.inPreferences(prefs);
    await store.append(entry(1));
    await store.append(entry(2));

    expect(jsonDecode(prefs.getString(QuestionLogStore.prefsKey)!), [
      entry(1).toJson(),
      entry(2).toJson(),
    ]);
    expect(await store.readJsonl(), line(entry(1)) + line(entry(2)));

    await store.clear();
    expect(prefs.containsKey(QuestionLogStore.prefsKey), isFalse);
  });

  group('QuestionLog', () {
    test('toJsonl writes one turn per line, oldest first', () {
      expect(
        QuestionLog.toJsonl([entry(2), entry(1)]),
        line(entry(1)) + line(entry(2)),
      );
    });

    test('records in every debug build, and in others only with the flag', () {
      expect(QuestionLog.isEnabled(debug: true, buildFlag: false), isTrue);
      expect(QuestionLog.isEnabled(debug: false, buildFlag: false), isFalse);
      expect(QuestionLog.isEnabled(debug: false, buildFlag: true), isTrue);
    });

    test('is off unless QUESTION_LOG is defined', () {
      // `flutter test` runs without --dart-define, like a public release.
      expect(QuestionLog.buildFlag, isFalse);
    });
  });
}
