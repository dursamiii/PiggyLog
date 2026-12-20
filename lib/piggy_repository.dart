import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'price_api.dart';

abstract interface class PiggyRepository {
  Future<List<Map<String, dynamic>>> loadEntries();
  Future<Map<String, dynamic>> createEntry(Map<String, Object?> entry);
  Future<void> deleteEntry(int id);
  Future<Map<String, dynamic>> loadSummary();
  Future<Map<String, dynamic>> loadPrices();
  Future<Map<String, dynamic>> refreshPrices();
  Future<Map<String, dynamic>> createConversion(
    Map<String, Object?> conversion,
  );
  Future<String> exportBackupJson();
  Future<void> restoreBackupJson(String jsonString);
}

class LocalPiggyRepository implements PiggyRepository {
  LocalPiggyRepository({
    PriceApiService? priceApi,
    Database? database,
  }) : _priceApi = priceApi ?? PriceApiService(),
       _database = database;

  static const int backupVersion = 1;
  static const String backupAppId = 'PiggyLog';

  final PriceApiService _priceApi;
  Database? _database;

  Future<Database> get _db async {
    if (_database != null) return _database!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'piggylog.db');
    _database = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            asset TEXT NOT NULL,
            amount REAL NOT NULL,
            source TEXT NOT NULL DEFAULT '',
            date TEXT NOT NULL,
            cost_basis_idr REAL NOT NULL,
            kind TEXT NOT NULL DEFAULT 'saving',
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE conversions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            from_asset TEXT NOT NULL,
            from_amount REAL NOT NULL,
            to_asset TEXT NOT NULL,
            to_amount REAL NOT NULL,
            source_value_idr REAL NOT NULL,
            target_value_idr REAL NOT NULL,
            cost_basis_idr REAL NOT NULL,
            realized_profit_idr REAL NOT NULL,
            date TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE price_snapshots (
            symbol TEXT PRIMARY KEY,
            idr_per_unit REAL NOT NULL,
            source TEXT NOT NULL,
            fetched_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE historical_price_snapshots (
            date TEXT NOT NULL,
            symbol TEXT NOT NULL,
            idr_per_unit REAL NOT NULL,
            source TEXT NOT NULL,
            fetched_at TEXT NOT NULL,
            PRIMARY KEY (date, symbol)
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_entries_date ON entries(date DESC, id DESC)',
        );
        await db.execute(
          'CREATE INDEX idx_conversions_date ON conversions(date DESC, id DESC)',
        );
        await db.insert('price_snapshots', {
          'symbol': 'idr',
          'idr_per_unit': 1.0,
          'source': 'fixed',
          'fetched_at': DateTime.now().toUtc().toIso8601String(),
        });
      },
    );
    return _database!;
  }

  Future<Map<String, dynamic>> _pricesMap(Database db) async {
    final rows = await db.query('price_snapshots', orderBy: 'symbol ASC');
    return {
      for (final row in rows)
        row['symbol'] as String: {
          'idrPerUnit': (row['idr_per_unit'] as num).toDouble(),
          'source': row['source'] as String,
          'fetchedAt': row['fetched_at'] as String,
        },
    };
  }

  Future<void> _upsertPrices(
    Database db,
    Map<String, double> prices,
    String source,
  ) async {
    final fetchedAt = DateTime.now().toUtc().toIso8601String();
    final batch = db.batch();
    for (final entry in prices.entries) {
      batch.insert(
        'price_snapshots',
        {
          'symbol': entry.key,
          'idr_per_unit': entry.value,
          'source': source,
          'fetched_at': fetchedAt,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<double> _price(Database db, String asset) async {
    if (asset == 'idr') return 1.0;
    final rows = await db.query(
      'price_snapshots',
      columns: ['idr_per_unit'],
      where: 'symbol = ?',
      whereArgs: [asset],
    );
    if (rows.isEmpty) {
      throw ApiException(
        'Harga ${asset.toUpperCase()} belum tersedia. Hubungkan ke internet dan segarkan harga.',
      );
    }
    return (rows.first['idr_per_unit'] as num).toDouble();
  }

  Future<Map<String, double>> _historicalPrices(
    Database db,
    String rateDate,
  ) async {
    final rows = await db.query(
      'historical_price_snapshots',
      where: 'date = ?',
      whereArgs: [rateDate],
    );
    return {
      for (final row in rows)
        row['symbol'] as String: (row['idr_per_unit'] as num).toDouble(),
    };
  }

  Future<void> _saveHistoricalPrices(
    Database db,
    String rateDate,
    Map<String, double> prices,
    String source,
  ) async {
    final fetchedAt = DateTime.now().toUtc().toIso8601String();
    final batch = db.batch();
    for (final entry in prices.entries) {
      batch.insert(
        'historical_price_snapshots',
        {
          'date': rateDate,
          'symbol': entry.key,
          'idr_per_unit': entry.value,
          'source': source,
          'fetched_at': fetchedAt,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<double> _historicalUnitPrice(
    Database db,
    String asset,
    String rateDate,
  ) async {
    if (asset == 'idr') {
      await _saveHistoricalPrices(db, rateDate, {'idr': 1.0}, 'fixed');
      return 1.0;
    }

    var snapshots = await _historicalPrices(db, rateDate);
    final requiredSymbol = asset == 'gold' ? 'usd' : asset;
    if (!snapshots.containsKey(requiredSymbol)) {
      final exchangePrices = await _priceApi.fetchExchangeRates(
        rateDate: rateDate,
      );
      await _saveHistoricalPrices(db, rateDate, exchangePrices, 'exchange-api');
      snapshots = await _historicalPrices(db, rateDate);
    }

    if (!snapshots.containsKey(requiredSymbol)) {
      throw ApiException(
        'Kurs historis ${asset.toUpperCase()} tidak tersedia untuk $rateDate.',
      );
    }
    if (asset != 'gold') {
      return snapshots[asset]!;
    }
    if (snapshots.containsKey('gold')) {
      return snapshots['gold']!;
    }

    final goldIdr = await _price(db, 'gold');
    final usdIdr = await _price(db, 'usd');
    final goldUsdPerGram = goldIdr / usdIdr;
    final historicalGoldIdr = goldUsdPerGram * snapshots['usd']!;
    await _saveHistoricalPrices(
      db,
      rateDate,
      {'gold': historicalGoldIdr},
      'api.gold-api.com + exchange-api',
    );
    return historicalGoldIdr;
  }

  Map<String, dynamic> _entryDict(Map<String, dynamic> row) => {
    'id': row['id'],
    'asset': row['asset'],
    'amount': (row['amount'] as num).toDouble(),
    'source': row['source'],
    'date': row['date'],
    'costBasisIdr': (row['cost_basis_idr'] as num).toDouble(),
    'kind': row['kind'],
    'createdAt': row['created_at'],
  };

  Map<String, dynamic> _conversionDict(Map<String, dynamic> row) => {
    'id': row['id'],
    'fromAsset': row['from_asset'],
    'fromAmount': (row['from_amount'] as num).toDouble(),
    'toAsset': row['to_asset'],
    'toAmount': (row['to_amount'] as num).toDouble(),
    'sourceValueIdr': (row['source_value_idr'] as num).toDouble(),
    'targetValueIdr': (row['target_value_idr'] as num).toDouble(),
    'costBasisIdr': (row['cost_basis_idr'] as num).toDouble(),
    'realizedProfitIdr': (row['realized_profit_idr'] as num).toDouble(),
    'date': row['date'],
    'createdAt': row['created_at'],
  };

  @override
  Future<Map<String, dynamic>> loadPrices() async {
    final db = await _db;
    return _pricesMap(db);
  }

  @override
  Future<Map<String, dynamic>> refreshPrices() async {
    final db = await _db;
    final failures = <String>[];

    try {
      final exchangePrices = await _priceApi.fetchExchangeRates(
        rateDate: 'latest',
      );
      await _upsertPrices(db, exchangePrices, 'exchange-api');
    } catch (error) {
      failures.add('kurs: $error');
    }

    try {
      final goldUsdPerGram = await _priceApi.fetchGoldUsdPerGram();
      final usdIdr = await _price(db, 'usd');
      await _upsertPrices(
        db,
        {'gold': goldUsdPerGram * usdIdr},
        'api.gold-api.com',
      );
    } catch (error) {
      failures.add('emas: $error');
    }

    final prices = await _pricesMap(db);
    if (failures.isNotEmpty && prices.length <= 1) {
      throw ApiException('Gagal menyegarkan harga: ${failures.join('; ')}');
    }
    return prices;
  }

  @override
  Future<List<Map<String, dynamic>>> loadEntries() async {
    final db = await _db;
    final rows = await db.query(
      'entries',
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(_entryDict).toList();
  }

  @override
  Future<Map<String, dynamic>> createEntry(Map<String, Object?> entry) async {
    final db = await _db;
    final asset = entry['asset'] as String;
    final amount = (entry['amount'] as num).toDouble();
    final source = ((entry['source'] as String?) ?? '').trim();
    final dateStr =
        (entry['date'] as String?) ?? DateTime.now().toUtc().toIso8601String();
    final explicitCostBasis = (entry['cost_basis_idr'] as num?)?.toDouble();

    final double costBasis;
    if (explicitCostBasis != null) {
      costBasis = explicitCostBasis;
    } else {
      final parsedDate = DateTime.parse(dateStr).toUtc();
      final rateDate =
          '${parsedDate.year.toString().padLeft(4, '0')}-${parsedDate.month.toString().padLeft(2, '0')}-${parsedDate.day.toString().padLeft(2, '0')}';
      final now = DateTime.now().toUtc();
      final todayDate =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final unitPrice = rateDate == todayDate
          ? await _price(db, asset)
          : await _historicalUnitPrice(db, asset, rateDate);
      costBasis = amount * unitPrice;
    }

    final createdAt = DateTime.now().toUtc().toIso8601String();
    final id = await db.insert('entries', {
      'asset': asset,
      'amount': amount,
      'source': source,
      'date': dateStr,
      'cost_basis_idr': costBasis,
      'kind': 'saving',
      'created_at': createdAt,
    });
    final rows = await db.query('entries', where: 'id = ?', whereArgs: [id]);
    return _entryDict(rows.first);
  }

  @override
  Future<void> deleteEntry(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'entries',
        columns: ['asset', 'amount', 'kind'],
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isEmpty) {
        throw const ApiException('Catatan tidak ditemukan.');
      }
      final entry = rows.first;
      if (entry['kind'] != 'saving') {
        throw const ApiException(
          'Catatan konversi tidak dapat dihapus secara langsung.',
        );
      }
      final asset = entry['asset'] as String;
      final amount = (entry['amount'] as num).toDouble();
      final holdingRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS amount FROM entries WHERE asset = ?',
        [asset],
      );
      final holding = (holdingRows.first['amount'] as num).toDouble();
      if (holding + 1e-9 < amount) {
        throw const ApiException(
          'Tabungan ini sudah dikonversi sebagian atau seluruhnya.',
        );
      }
      await txn.delete('entries', where: 'id = ?', whereArgs: [id]);
    });
  }

  @override
  Future<Map<String, dynamic>> createConversion(
    Map<String, Object?> conversion,
  ) async {
    final db = await _db;
    final fromAsset = conversion['from_asset'] as String;
    final toAsset = conversion['to_asset'] as String;
    final amount = (conversion['amount'] as num).toDouble();
    final dateStr =
        (conversion['date'] as String?) ??
        DateTime.now().toUtc().toIso8601String();

    if (fromAsset == toAsset) {
      throw const ApiException('Aset asal dan tujuan harus berbeda.');
    }

    final sourcePrice = await _price(db, fromAsset);
    final targetPrice = await _price(db, toAsset);
    final sourceValue = amount * sourcePrice;
    final targetAmount = sourceValue / targetPrice;
    final targetValue = targetAmount * targetPrice;
    final createdAt = DateTime.now().toUtc().toIso8601String();

    final conversionId = await db.transaction((txn) async {
      final holdingRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS amount, COALESCE(SUM(cost_basis_idr), 0) AS cost_basis FROM entries WHERE asset = ?',
        [fromAsset],
      );
      final sourceHolding = (holdingRows.first['amount'] as num).toDouble();
      if (sourceHolding + 1e-9 < amount) {
        throw const ApiException('Saldo tidak mencukupi untuk konversi ini.');
      }
      final totalCostBasis = (holdingRows.first['cost_basis'] as num)
          .toDouble();
      final sourceCostBasis = totalCostBasis / sourceHolding * amount;
      final realizedProfit = sourceValue - sourceCostBasis;

      final convId = await txn.insert('conversions', {
        'from_asset': fromAsset,
        'from_amount': amount,
        'to_asset': toAsset,
        'to_amount': targetAmount,
        'source_value_idr': sourceValue,
        'target_value_idr': targetValue,
        'cost_basis_idr': sourceCostBasis,
        'realized_profit_idr': realizedProfit,
        'date': dateStr,
        'created_at': createdAt,
      });

      await txn.insert('entries', {
        'asset': fromAsset,
        'amount': -amount,
        'source': 'Conversion',
        'date': dateStr,
        'cost_basis_idr': -sourceCostBasis,
        'kind': 'conversion',
        'created_at': createdAt,
      });
      await txn.insert('entries', {
        'asset': toAsset,
        'amount': targetAmount,
        'source': 'Conversion',
        'date': dateStr,
        'cost_basis_idr': targetValue,
        'kind': 'conversion',
        'created_at': createdAt,
      });

      return convId;
    });

    final rows = await db.query(
      'conversions',
      where: 'id = ?',
      whereArgs: [conversionId],
    );
    return _conversionDict(rows.first);
  }

  @override
  Future<Map<String, dynamic>> loadSummary() async {
    final db = await _db;
    final entries = await db.query(
      'entries',
      columns: ['asset', 'amount', 'cost_basis_idr'],
    );
    final realizedRows = await db.rawQuery(
      'SELECT COALESCE(SUM(realized_profit_idr), 0) AS total FROM conversions',
    );
    final realized = (realizedRows.first['total'] as num).toDouble();

    final investedRows = await db.rawQuery(
      "SELECT COALESCE(SUM(cost_basis_idr), 0) AS total FROM entries WHERE kind = 'saving'",
    );
    final invested = (investedRows.first['total'] as num).toDouble();

    final prices = await _pricesMap(db);
    final holdings = <String, double>{};
    var costBasis = 0.0;
    var currentValue = 0.0;

    for (final entry in entries) {
      final asset = entry['asset'] as String;
      final amount = (entry['amount'] as num).toDouble();
      holdings[asset] = (holdings[asset] ?? 0.0) + amount;
      costBasis += (entry['cost_basis_idr'] as num).toDouble();
      final priceInfo = prices[asset] as Map<String, dynamic>?;
      final unitPrice = asset == 'idr'
          ? 1.0
          : (priceInfo?['idrPerUnit'] as num?)?.toDouble() ?? 0.0;
      currentValue += amount * unitPrice;
    }

    holdings.removeWhere((_, amount) => amount.abs() <= 1e-9);
    final unrealizedProfit = currentValue - costBasis;
    final totalProfit = unrealizedProfit + realized;
    final profitPercent = invested != 0 ? totalProfit / invested * 100 : 0.0;

    return {
      'totalIdr': currentValue,
      'costBasisIdr': costBasis,
      'investedIdr': invested,
      'unrealizedProfitIdr': unrealizedProfit,
      'realizedProfitIdr': realized,
      'profitIdr': totalProfit,
      'profitPercent': profitPercent,
      'holdings': holdings,
      'prices': prices,
    };
  }

  @override
  Future<String> exportBackupJson() async {
    final db = await _db;
    final entries = await db.query('entries', orderBy: 'id ASC');
    final conversions = await db.query('conversions', orderBy: 'id ASC');
    final priceSnapshots = await db.query(
      'price_snapshots',
      orderBy: 'symbol ASC',
    );
    final historicalPrices = await db.query(
      'historical_price_snapshots',
      orderBy: 'date ASC, symbol ASC',
    );

    final payload = {
      'app': backupAppId,
      'version': backupVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'entries': entries,
      'conversions': conversions,
      'priceSnapshots': priceSnapshots,
      'historicalPriceSnapshots': historicalPrices,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  @override
  Future<void> restoreBackupJson(String jsonString) async {
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonString);
    } on FormatException {
      throw const ApiException('File cadangan bukan JSON yang valid.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ApiException('Format file cadangan tidak valid.');
    }
    if (decoded['app'] != backupAppId) {
      throw const ApiException('File ini bukan cadangan PiggyLog.');
    }
    final version = decoded['version'];
    if (version is! int || version > backupVersion || version < 1) {
      throw ApiException(
        'Versi cadangan ($version) tidak kompatibel dengan aplikasi ini.',
      );
    }

    final entries = (decoded['entries'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final conversions = (decoded['conversions'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final priceSnapshots =
        (decoded['priceSnapshots'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    final historicalPrices =
        (decoded['historicalPriceSnapshots'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();

    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('conversions');
      await txn.delete('price_snapshots');
      await txn.delete('historical_price_snapshots');

      for (final row in entries) {
        await txn.insert('entries', Map<String, Object?>.from(row));
      }
      for (final row in conversions) {
        await txn.insert('conversions', Map<String, Object?>.from(row));
      }
      for (final row in priceSnapshots) {
        await txn.insert('price_snapshots', Map<String, Object?>.from(row));
      }
      for (final row in historicalPrices) {
        await txn.insert(
          'historical_price_snapshots',
          Map<String, Object?>.from(row),
        );
      }

      // Ensure IDR fixed price is always present
      await txn.insert(
        'price_snapshots',
        {
          'symbol': 'idr',
          'idr_per_unit': 1.0,
          'source': 'fixed',
          'fetched_at': DateTime.now().toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    });
  }
}
