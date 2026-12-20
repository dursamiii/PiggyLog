import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PriceApiService {
  PriceApiService({http.Client? client}) : _client = client ?? http.Client();

  static const double gramsPerTroyOunce = 31.1034768;
  static const Duration _timeout = Duration(seconds: 12);

  final http.Client _client;

  Future<Map<String, double>> fetchExchangeRates({
    String rateDate = 'latest',
  }) async {
    if (rateDate != 'latest') {
      final parsed = DateTime.tryParse(rateDate);
      if (parsed == null ||
          '${parsed.year.toString().padLeft(4, '0')}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}' !=
              rateDate) {
        throw const ApiException('Format tanggal kurs harus YYYY-MM-DD.');
      }
    }

    final urls = [
      Uri.parse(
        'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@$rateDate/v1/currencies/idr.json',
      ),
      Uri.parse(
        'https://$rateDate.currency-api.pages.dev/v1/currencies/idr.json',
      ),
    ];

    Object? lastError;
    for (final uri in urls) {
      try {
        final payload = await _getJson(uri);
        return _parseExchangeRates(payload, rateDate);
      } catch (error) {
        lastError = error;
      }
    }

    throw ApiException(
      'Gagal memuat kurs mata uang ($rateDate): $lastError',
    );
  }

  Future<double> fetchGoldUsdPerGram() async {
    final uri = Uri.parse('https://api.gold-api.com/price/XAU');
    final payload = await _getJson(uri);
    if (payload is! Map<String, dynamic>) {
      throw const ApiException('Respons harga emas tidak valid.');
    }
    final rawPrice = payload['price'];
    if (rawPrice is! num || !rawPrice.isFinite || rawPrice <= 0) {
      throw const ApiException('Harga emas dari API tidak valid.');
    }
    return rawPrice.toDouble() / gramsPerTroyOunce;
  }

  Future<dynamic> _getJson(Uri uri) async {
    try {
      final response = await _client.get(uri).timeout(_timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('HTTP ${response.statusCode} dari ${uri.host}');
      }
      return jsonDecode(response.body);
    } on TimeoutException {
      throw ApiException('Koneksi ke ${uri.host} timeout.');
    } on FormatException {
      throw ApiException('Respons JSON dari ${uri.host} tidak valid.');
    }
  }

  Map<String, double> _parseExchangeRates(
    dynamic payload,
    String requestedDate,
  ) {
    if (payload is! Map<String, dynamic>) {
      throw const ApiException('Respons kurs harus berupa objek JSON.');
    }
    if (requestedDate != 'latest' && payload['date'] != requestedDate) {
      throw ApiException(
        'Tanggal kurs tidak cocok: diharapkan $requestedDate, diterima ${payload['date']}.',
      );
    }
    final idrRates = payload['idr'];
    if (idrRates is! Map<String, dynamic>) {
      throw const ApiException('Data kurs IDR tidak ditemukan.');
    }
    final usdPerIdr = (idrRates['usd'] as num?)?.toDouble();
    final sarPerIdr = (idrRates['sar'] as num?)?.toDouble();
    if (usdPerIdr == null ||
        sarPerIdr == null ||
        usdPerIdr <= 0 ||
        sarPerIdr <= 0 ||
        !usdPerIdr.isFinite ||
        !sarPerIdr.isFinite) {
      throw const ApiException('Kurs USD/SAR tidak valid.');
    }
    final idrPerUsd = 1 / usdPerIdr;
    final idrPerSar = 1 / sarPerIdr;
    if (!idrPerUsd.isFinite ||
        !idrPerSar.isFinite ||
        idrPerUsd <= 0 ||
        idrPerSar <= 0) {
      throw const ApiException('Hasil konversi kurs tidak valid.');
    }
    return {'idr': 1.0, 'usd': idrPerUsd, 'sar': idrPerSar};
  }
}
