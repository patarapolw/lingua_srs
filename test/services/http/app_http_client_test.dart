import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lingua_srs/services/http/app_http_client.dart';
import 'package:lingua_srs/services/http/root_warming_client.dart';

void main() {
  tearDown(() => HttpOverrides.global = null);

  test('off Windows, runs the body with the usual clients', () {
    final result = runWithAppHttpClient(() {
      expect(http.Client(), isNot(isA<RootWarmingClient>()));
      return 42;
    }, windows: false);

    expect(result, 42);
    expect(HttpOverrides.current, isNull);
  });

  test('on Windows, each http.Client in the body warms roots', () {
    final result = runWithAppHttpClient(() {
      expect(http.Client(), isA<RootWarmingClient>());
      return 'done';
    }, windows: true);

    expect(result, 'done');
    // Every HttpClient, Image.network's included, gets the refreshed roots.
    expect(HttpOverrides.current, isNotNull);
    expect(HttpClient(), isNotNull);
  });

  test('outside the body, http.Client is the usual one', () {
    runWithAppHttpClient(() {}, windows: true);
    expect(http.Client(), isNot(isA<RootWarmingClient>()));
  });
}
