import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggy_log/main.dart';
import 'package:piggy_log/piggy_repository.dart';

class _InMemoryPiggyRepository implements PiggyRepository {
  final List<Map<String, dynamic>> _entries = [];
  int _nextId = 1;

  @override
  Future<List<Map<String, dynamic>>> loadEntries() async =>
      List<Map<String, dynamic>>.from(_entries);

  @override
  Future<Map<String, dynamic>> createEntry(Map<String, Object?> entry) async {
    final created = <String, dynamic>{
      'id': _nextId++,
      'asset': entry['asset'],
      'amount': entry['amount'],
      'source': entry['source'] ?? '',
      'date': entry['date'],
      'costBasisIdr': (entry['amount'] as num).toDouble(),
      'kind': 'saving',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    _entries.add(created);
    return created;
  }

  @override
  Future<void> deleteEntry(int id) async {
    _entries.removeWhere((e) => e['id'] == id);
  }

  @override
  Future<Map<String, dynamic>> loadPrices() async => {
    'idr': {'idrPerUnit': 1.0, 'source': 'fixed'},
  };

  @override
  Future<Map<String, dynamic>> refreshPrices() => loadPrices();

  @override
  Future<Map<String, dynamic>> loadSummary() async {
    final total = _entries.fold<double>(
      0.0,
      (sum, e) => sum + (e['costBasisIdr'] as num).toDouble(),
    );
    return {
      'totalIdr': total,
      'profitIdr': 0.0,
      'profitPercent': 0.0,
    };
  }

  @override
  Future<Map<String, dynamic>> createConversion(
    Map<String, Object?> conversion,
  ) async => {};

  @override
  Future<String> exportBackupJson() async => '{}';

  @override
  Future<void> restoreBackupJson(String jsonString) async {}
}

void main() {
  testWidgets('PiggyLogApp renders dashboard and allows opening add sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      PiggyLogApp(repository: _InMemoryPiggyRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SavingsPage), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.text('Add saving'), findsOneWidget);
  });
}
