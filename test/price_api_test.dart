import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:piggy_log/price_api.dart';

void main() {
  test('fetchExchangeRates parses IDR rates and falls back to second URL', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls += 1;
      if (calls == 1) {
        return http.Response('error', 502);
      }
      return http.Response(
        jsonEncode({
          'date': '2026-12-21',
          'idr': {'usd': 0.0000625, 'sar': 0.000234},
        }),
        200,
      );
    });

    final api = PriceApiService(client: client);
    final rates = await api.fetchExchangeRates(rateDate: '2026-12-21');

    expect(calls, 2);
    expect(rates['idr'], 1.0);
    expect(rates['usd'], closeTo(16000.0, 0.01));
    expect(rates['sar'], closeTo(1 / 0.000234, 0.01));
  });

  test('fetchGoldUsdPerGram converts troy ounce price to per-gram', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'api.gold-api.com');
      return http.Response(
        jsonEncode({'price': 3110.34768}),
        200,
      );
    });

    final api = PriceApiService(client: client);
    final perGram = await api.fetchGoldUsdPerGram();
    expect(perGram, closeTo(100.0, 0.0001));
  });

  test('fetchGoldUsdPerGram throws ApiException on invalid response', () async {
    final client = MockClient((_) async => http.Response('{"price": -1}', 200));
    final api = PriceApiService(client: client);
    await expectLater(api.fetchGoldUsdPerGram(), throwsA(isA<ApiException>()));
  });
}
