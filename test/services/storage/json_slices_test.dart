import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/services/storage/json_slices.dart';

void main() {
  final items = [
    {
      'id': 'a',
      'text': '배',
      'n': 1,
      'list': [1, 2],
      'none': null,
    },
    {'id': 'b', 'quote': 'say "hi"\n', 'flag': true},
    'plain',
    3.5,
  ];

  group('JsonSlices (#393)', () {
    test('a list is what jsonEncode gives', () async {
      for (final slice in [null, Duration.zero]) {
        expect(
          await JsonSlices(slice: slice).list(items, (item) => item),
          jsonEncode(items),
        );
        expect(await JsonSlices(slice: slice).list([], (item) => item), '[]');
      }
    });

    test('a map is what jsonEncode gives', () async {
      final map = {for (var i = 0; i < items.length; i++) 'k"$i': items[i]};
      for (final slice in [null, Duration.zero]) {
        expect(
          await JsonSlices(slice: slice)
              .map(map.entries.toList(), (value) => value),
          jsonEncode(map),
        );
        expect(
          await JsonSlices(slice: slice)
              .map(<MapEntry<String, int>>[], (v) => v),
          '{}',
        );
      }
    });

    test('a map of JSON text is that text in an object (#477)', () async {
      final map = {for (var i = 0; i < items.length; i++) 'k"$i': items[i]};
      for (final slice in [null, Duration.zero]) {
        expect(
          await JsonSlices(slice: slice)
              .mapOfJson(map.entries.toList(), jsonEncode),
          jsonEncode(map),
        );
      }
    });

    test('lets the event loop run between slices', () async {
      var ran = false;
      Timer.run(() => ran = true);

      await JsonSlices(slice: Duration.zero).list(items, (item) => item);

      expect(ran, isTrue);
    });

    test('without a slice, encodes in one go', () async {
      var ran = false;
      Timer.run(() => ran = true);

      await JsonSlices().list(items, (item) => item);

      expect(ran, isFalse);
    });

    test('reads each item when its turn comes', () async {
      final values = [1, 2, 3];
      final slices = JsonSlices(slice: Duration.zero);

      final text = slices.list([0, 1, 2], (i) {
        if (i == 0) values[2] = 30;
        return values[i];
      });

      expect(await text, '[1,2,30]');
    });
  });
}
