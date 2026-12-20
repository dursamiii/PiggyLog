// ignore_for_file: deprecated_member_use

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup_service.dart';
import 'piggy_repository.dart';

void main() => runApp(const PiggyLogApp());

class PiggyLogApp extends StatefulWidget {
  const PiggyLogApp({this.repository, super.key});

  final PiggyRepository? repository;

  @override
  State<PiggyLogApp> createState() => _PiggyLogAppState();
}

class _PiggyLogAppState extends State<PiggyLogApp> {
  static const _themeModeKey = 'piggylog.theme_mode';

  ThemeMode _themeMode = ThemeMode.light;
  String? _themePreferenceError;

  @override
  void initState() {
    super.initState();
    _restoreThemeMode();
  }

  Future<void> _restoreThemeMode() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedMode = preferences.getString(_themeModeKey);
      if (!mounted) return;
      setState(() {
        _themeMode = savedMode == 'dark' ? ThemeMode.dark : ThemeMode.light;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _themePreferenceError = error.toString());
      }
    }
  }

  Future<void> _setDarkTheme(bool enabled) async {
    final previousMode = _themeMode;
    final newMode = enabled ? ThemeMode.dark : ThemeMode.light;
    setState(() {
      _themeMode = newMode;
      _themePreferenceError = null;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setString(
        _themeModeKey,
        enabled ? 'dark' : 'light',
      );
      if (!saved) throw StateError('Could not save the theme preference.');
    } catch (error) {
      if (mounted) {
        setState(() {
          _themeMode = previousMode;
          _themePreferenceError = error.toString();
        });
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PiggyLog',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff167c68),
        brightness: Brightness.light,
      ),
      useMaterial3: true,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
    ),
    darkTheme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff167c68),
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
    ),
    themeMode: _themeMode,
    home: SavingsPage(
      repository: widget.repository ?? LocalPiggyRepository(),
      darkThemeEnabled: _themeMode == ThemeMode.dark,
      themePreferenceError: _themePreferenceError,
      onDarkThemeChanged: _setDarkTheme,
    ),
  );
}

enum AssetType { idr, sar, usd, gold }

extension AssetTypeLabel on AssetType {
  String get label => switch (this) {
    AssetType.idr => 'IDR · Rupiah',
    AssetType.sar => 'SAR · Riyal',
    AssetType.usd => 'USD · US Dollar',
    AssetType.gold => 'Gold · Emas',
  };
  String get shortCode => switch (this) {
    AssetType.idr => 'IDR',
    AssetType.sar => 'SAR',
    AssetType.usd => 'USD',
    AssetType.gold => 'GOLD',
  };
  String get symbol => switch (this) {
    AssetType.idr => 'Rp ',
    AssetType.sar => 'SAR ',
    AssetType.usd => r'$ ',
    AssetType.gold => 'g ',
  };
}

class SavingEntry {
  const SavingEntry({
    this.id,
    required this.asset,
    required this.amount,
    required this.source,
    required this.date,
    this.costBasisIdr,
    this.kind = 'saving',
  });
  final int? id;
  final AssetType asset;
  final double amount;
  final String source;
  final DateTime date;
  final double? costBasisIdr;
  final String kind;

  Map<String, Object> toJson() => {
    if (id != null) 'id': id!,
    'asset': asset.name,
    'amount': amount,
    'source': source,
    'date': date.toIso8601String(),
    if (costBasisIdr != null) 'costBasisIdr': costBasisIdr!,
    'kind': kind,
  };

  factory SavingEntry.fromJson(Map<String, dynamic> json) => SavingEntry(
    id: json['id'] as int?,
    asset: AssetType.values.byName(json['asset'] as String),
    amount: (json['amount'] as num).toDouble(),
    source: json['source'] as String? ?? '',
    date: DateTime.parse(json['date'] as String),
    costBasisIdr: (json['costBasisIdr'] as num?)?.toDouble(),
    kind: json['kind'] as String? ?? 'saving',
  );

  Map<String, Object?> toApiJson() => {
    'asset': asset.name,
    'amount': amount,
    'source': source,
    'date': DateTime(date.year, date.month, date.day).toIso8601String(),
    if (costBasisIdr != null) 'cost_basis_idr': costBasisIdr!,
  };
}

class SavingsPage extends StatefulWidget {
  const SavingsPage({
    required this.repository,
    required this.darkThemeEnabled,
    required this.themePreferenceError,
    required this.onDarkThemeChanged,
    super.key,
  });

  final PiggyRepository repository;
  final bool darkThemeEnabled;
  final String? themePreferenceError;
  final Future<void> Function(bool enabled) onDarkThemeChanged;

  @override
  State<SavingsPage> createState() => _SavingsPageState();
}

class _SavingsPageState extends State<SavingsPage> {
  final _pageController = PageController(initialPage: 1);
  final List<SavingEntry> _entries = [];
  int _page = 1;
  double _totalIdr = 0;
  double _profitIdr = 0;
  double _profitPercent = 0;
  Map<String, dynamic> _prices = {};
  String? _syncError;
  bool _refreshingPrices = false;

  @override
  void initState() {
    super.initState();
    _initializeDashboard();
  }

  Future<void> _initializeDashboard() async {
    await Future.wait([_syncEntries(), _syncPrices(refreshLive: false)]);
    await _syncSummary();
    if (!mounted) return;
    await _syncPrices(refreshLive: true);
    await _syncSummary();
  }

  void _applySummary(Map<String, dynamic> summary) {
    if (!mounted) return;
    setState(() {
      _totalIdr = (summary['totalIdr'] as num?)?.toDouble() ?? 0;
      _profitIdr = (summary['profitIdr'] as num?)?.toDouble() ?? 0;
      _profitPercent = (summary['profitPercent'] as num?)?.toDouble() ?? 0;
    });
  }

  void _applyPrices(Map<String, dynamic> prices) {
    if (mounted) setState(() => _prices = prices);
  }

  void _setSyncError(String message) {
    if (mounted) setState(() => _syncError = message);
  }

  void _showError(String message, Object error) {
    if (!mounted) return;
    setState(() => _syncError = '$message: $error');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$message: $error')));
  }

  Future<void> _syncEntries() async {
    try {
      final entries = (await widget.repository.loadEntries())
          .map(SavingEntry.fromJson)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      if (!mounted) return;
      setState(() {
        _entries
          ..clear()
          ..addAll(entries);
      });
    } catch (error) {
      _setSyncError('Could not load local savings: $error');
    }
  }

  Future<void> _syncPrices({bool refreshLive = false}) async {
    try {
      final prices = refreshLive
          ? await widget.repository.refreshPrices()
          : await widget.repository.loadPrices();
      _applyPrices(prices);
    } catch (_) {
      // Keep cached prices when offline or if live fetch fails on startup.
    }
  }

  Future<void> _syncSummary() async {
    try {
      final summary = await widget.repository.loadSummary();
      _applySummary(summary);
    } catch (error) {
      _setSyncError('Could not load profit summary: $error');
    }
  }

  Future<void> _insertEntry(SavingEntry entry) async {
    try {
      final created = await widget.repository.createEntry(entry.toApiJson());
      final saved = SavingEntry.fromJson(created);
      if (!mounted) return;
      setState(() {
        _entries.add(saved);
        _entries.sort((a, b) => b.date.compareTo(a.date));
      });
      await _syncSummary();
    } catch (error) {
      _showError('Saving was not recorded', error);
    }
  }

  Future<void> _deleteEntry(SavingEntry entry) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete saving?'),
        content: const Text('This entry will be removed from history.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (delete == true) {
      if (entry.kind != 'saving') {
        _showError(
          'This entry cannot be deleted directly',
          'It is a conversion record.',
        );
        return;
      }
      if (entry.id == null) return;
      try {
        await widget.repository.deleteEntry(entry.id!);
        if (mounted) setState(() => _entries.remove(entry));
        await _syncSummary();
      } catch (error) {
        _showError('Saving was not deleted', error);
      }
    }
  }

  Future<void> _exportBackup() async {
    try {
      final saved = await BackupService(widget.repository).exportBackup();
      if (!mounted || !saved) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadangan berhasil disimpan.')),
      );
    } catch (error) {
      _showError('Gagal menyimpan cadangan', error);
    }
  }

  Future<void> _restoreBackup() async {
    try {
      final restored = await BackupService(widget.repository).restoreBackup();
      if (!mounted || !restored) return;
      await Future.wait([_syncEntries(), _syncPrices(refreshLive: false)]);
      await _syncSummary();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data berhasil dipulihkan dari cadangan.')),
      );
    } catch (error) {
      _showError('Gagal memulihkan cadangan', error);
    }
  }

  Future<void> _refreshPrices() async {
    if (_refreshingPrices) return;
    setState(() => _refreshingPrices = true);
    try {
      final prices = await widget.repository.refreshPrices();
      _applyPrices(prices);
      await _syncSummary();
      if (mounted) setState(() => _syncError = null);
    } catch (error) {
      _showError('Could not refresh prices', error);
    } finally {
      if (mounted) setState(() => _refreshingPrices = false);
    }
  }

  Future<void> _convert() async {
    final conversion = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _ConvertSheet(),
    );
    if (conversion == null) return;
    try {
      await widget.repository.createConversion(conversion);
      await _syncEntries();
      await _syncSummary();
    } catch (error) {
      _showError('Conversion was not recorded', error);
    }
  }

  Future<void> _addSaving() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final entry = await showModalBottomSheet<SavingEntry>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      builder: (_) => const _AddSavingSheet(),
    );
    if (entry != null) await _insertEntry(entry);
  }

  void _go(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surface,
    body: Stack(
      children: [
        PageView(
          controller: _pageController,
          onPageChanged: (page) => setState(() => _page = page),
          children: [
            _PricesPage(
              prices: _prices,
              refreshing: _refreshingPrices,
              onRefresh: _refreshPrices,
            ),
            _HomePage(
              entries: _entries,
              totalIdr: _totalIdr,
              profitIdr: _profitIdr,
              profitPercent: _profitPercent,
              syncError: _syncError,
              onDelete: _deleteEntry,
              onConvert: _convert,
            ),
            _SettingsPage(
              darkThemeEnabled: widget.darkThemeEnabled,
              themePreferenceError: widget.themePreferenceError,
              onDarkThemeChanged: widget.onDarkThemeChanged,
              onExportBackup: _exportBackup,
              onRestoreBackup: _restoreBackup,
            ),
          ],
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: _BottomNav(page: _page, onTap: _go, onAdd: _addSaving),
        ),
      ],
    ),
  );
}

String _priceText(Map<String, dynamic> prices, String symbol) {
  final price = prices[symbol];
  if (price is! Map<String, dynamic> || price['idrPerUnit'] is! num) {
    return 'Unavailable';
  }
  return 'Rp ${_formatAmount((price['idrPerUnit'] as num).toDouble())}';
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.entries,
    required this.totalIdr,
    required this.profitIdr,
    required this.profitPercent,
    required this.syncError,
    required this.onDelete,
    required this.onConvert,
  });
  final List<SavingEntry> entries;
  final double totalIdr;
  final double profitIdr;
  final double profitPercent;
  final String? syncError;
  final ValueChanged<SavingEntry> onDelete;
  final VoidCallback onConvert;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 18, 24, 8),
          child: Text(
            'PiggyLog',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: _BalanceIsland(
            entries: entries,
            totalIdr: totalIdr,
            profitIdr: profitIdr,
            profitPercent: profitPercent,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'History',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
        if (syncError != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
            child: Text(
              'Using saved data · $syncError',
              key: const ValueKey('sync-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: entries.isEmpty
              ? const Center(child: Text('No savings yet'))
              : _HistoryList(entries: entries, onDelete: onDelete),
        ),
      ],
    ),
  );
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.entries, required this.onDelete});

  final List<SavingEntry> entries;
  final ValueChanged<SavingEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final sections = _groupHistoryByMonth(entries);
    final itemCount = sections.fold<int>(
      0,
      (count, section) => count + section.entries.length + 1,
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 120),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        var remainingIndex = index;
        for (final section in sections) {
          if (remainingIndex == 0) {
            return _HistoryMonthHeader(month: section.month);
          }
          remainingIndex--;
          if (remainingIndex < section.entries.length) {
            return _HistoryEntryTile(
              entry: section.entries[remainingIndex],
              onDelete: onDelete,
            );
          }
          remainingIndex -= section.entries.length;
        }
        throw StateError('History item index is out of range.');
      },
    );
  }
}

class _HistorySection {
  const _HistorySection({required this.month, required this.entries});

  final DateTime month;
  final List<SavingEntry> entries;
}

List<_HistorySection> _groupHistoryByMonth(List<SavingEntry> entries) {
  final sortedEntries = List<SavingEntry>.of(entries)
    ..sort((a, b) => b.date.compareTo(a.date));
  final sections = <_HistorySection>[];
  for (final entry in sortedEntries) {
    final month = DateTime(entry.date.year, entry.date.month);
    if (sections.isEmpty || sections.last.month != month) {
      sections.add(_HistorySection(month: month, entries: [entry]));
    } else {
      sections.last.entries.add(entry);
    }
  }
  return sections;
}

class _HistoryMonthHeader extends StatelessWidget {
  const _HistoryMonthHeader({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
      child: Row(
        children: [
          Text(
            '${months[month.month - 1]} ${month.year}',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: colors.outlineVariant)),
        ],
      ),
    );
  }
}

class _HistoryEntryTile extends StatelessWidget {
  const _HistoryEntryTile({required this.entry, required this.onDelete});

  final SavingEntry entry;
  final ValueChanged<SavingEntry> onDelete;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPress: () => onDelete(entry),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: _AssetAvatar(asset: entry.asset),
      title: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          entry.source.isEmpty ? 'Saving' : entry.source,
          textAlign: TextAlign.left,
        ),
      ),
      subtitle: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          '${entry.asset.shortCode} · ${_formatDate(entry.date)}',
          textAlign: TextAlign.left,
        ),
      ),
      trailing: Text(
        '${entry.asset.symbol}${_formatAmount(entry.amount)}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class _AssetAvatar extends StatelessWidget {
  const _AssetAvatar({required this.asset});

  final AssetType asset;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final Widget mark = switch (asset) {
      AssetType.idr => Text(
        'Rp',
        style: TextStyle(
          color: colors.onSecondaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
      AssetType.sar => Text(
        'ر.س',
        style: TextStyle(
          color: colors.onTertiaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
      AssetType.usd => Icon(
        Icons.attach_money,
        color: colors.onPrimaryContainer,
      ),
      AssetType.gold => const CustomPaint(
        size: Size(25, 21),
        painter: _GoldBarPainter(),
      ),
    };
    final background = switch (asset) {
      AssetType.idr => colors.secondaryContainer,
      AssetType.sar => colors.tertiaryContainer,
      AssetType.usd => colors.primaryContainer,
      AssetType.gold => colors.surfaceContainerHighest,
    };
    return CircleAvatar(backgroundColor: background, child: mark);
  }
}

class _GoldBarPainter extends CustomPainter {
  const _GoldBarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Path()
      ..moveTo(size.width * .2, size.height * .18)
      ..lineTo(size.width * .8, size.height * .18)
      ..lineTo(size.width * .98, size.height * .88)
      ..lineTo(size.width * .02, size.height * .88)
      ..close();
    canvas.drawPath(
      bar,
      Paint()
        ..color = const Color(0xffe6ad3d)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      bar,
      Paint()
        ..color = const Color(0xffa66a13)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawLine(
      Offset(size.width * .28, size.height * .4),
      Offset(size.width * .72, size.height * .4),
      Paint()
        ..color = const Color(0xffffe5a5)
        ..strokeWidth = 1.4,
    );
    canvas.drawLine(
      Offset(size.width * .18, size.height * .68),
      Offset(size.width * .82, size.height * .68),
      Paint()
        ..color = const Color(0xffbc8122)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _GoldBarPainter oldDelegate) => false;
}

class _BalanceIsland extends StatelessWidget {
  const _BalanceIsland({
    required this.entries,
    required this.totalIdr,
    required this.profitIdr,
    required this.profitPercent,
  });

  final List<SavingEntry> entries;
  final double totalIdr;
  final double profitIdr;
  final double profitPercent;

  @override
  Widget build(BuildContext context) {
    final balances = <AssetType, double>{};
    for (final entry in entries) {
      balances.update(
        entry.asset,
        (amount) => amount + entry.amount,
        ifAbsent: () => entry.amount,
      );
    }
    balances.removeWhere((_, amount) => amount.abs() < 1e-9);

    return Container(
      key: const ValueKey('balance-island'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOTAL SAVINGS',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              letterSpacing: 1.2,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Rp ${_formatAmount(totalIdr)}',
            style: Theme.of(context).textTheme.headlineLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            '${profitIdr >= 0 ? '+' : '-'}Rp ${_formatAmount(profitIdr.abs())} profit · ${profitPercent >= 0 ? '+' : ''}${profitPercent.toStringAsFixed(2)}% overall',
            key: const ValueKey('profit-summary'),
            style: TextStyle(
              color: profitIdr >= 0
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (balances.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              key: const ValueKey('currency-balances'),
              spacing: 12,
              runSpacing: 4,
              children: balances.entries.map((balance) {
                final amount = balance.value;
                return Text(
                  '${balance.key.shortCode} ${_formatAmount(amount)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _PricesPage extends StatelessWidget {
  const _PricesPage({
    required this.prices,
    required this.refreshing,
    required this.onRefresh,
  });

  final Map<String, dynamic> prices;
  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => _SimplePage(
    title: 'Price updates',
    icon: Icons.trending_up,
    children: [
      _PriceTile(label: 'Gold · per gram', value: _priceText(prices, 'gold')),
      _PriceTile(label: 'USD · 1 USD', value: _priceText(prices, 'usd')),
      _PriceTile(label: 'SAR · 1 SAR', value: _priceText(prices, 'sar')),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const ValueKey('refresh-prices-button'),
        onPressed: refreshing ? null : onRefresh,
        icon: refreshing
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh),
        label: Text(refreshing ? 'Updating…' : 'Refresh prices'),
      ),
    ],
  );
}

class _PriceTile extends StatelessWidget {
  const _PriceTile({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(label),
      trailing: Text(
        value,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({
    required this.darkThemeEnabled,
    required this.themePreferenceError,
    required this.onDarkThemeChanged,
    required this.onExportBackup,
    required this.onRestoreBackup,
  });

  final bool darkThemeEnabled;
  final String? themePreferenceError;
  final Future<void> Function(bool enabled) onDarkThemeChanged;
  final Future<void> Function() onExportBackup;
  final Future<void> Function() onRestoreBackup;

  @override
  Widget build(BuildContext context) => _SimplePage(
    title: 'Settings',
    icon: Icons.tune,
    children: [
      const ListTile(title: Text('Currency display'), trailing: Text('IDR')),
      SwitchListTile(
        key: const ValueKey('dark-theme-switch'),
        title: const Text('Dark theme'),
        subtitle: Text(
          themePreferenceError == null
              ? 'Use a darker appearance'
              : 'Could not load or save theme preference: $themePreferenceError',
        ),
        secondary: const Icon(Icons.dark_mode_outlined),
        value: darkThemeEnabled,
        onChanged: (enabled) async {
          try {
            await onDarkThemeChanged(enabled);
          } catch (error) {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Could not save theme preference: $error'),
              ),
            );
          }
        },
      ),
      const Divider(),
      ListTile(
        key: const ValueKey('export-backup-tile'),
        leading: const Icon(Icons.backup_outlined),
        title: const Text('Backup data'),
        subtitle: const Text(
          'Save a JSON backup to device storage (survives uninstall)',
        ),
        onTap: onExportBackup,
      ),
      ListTile(
        key: const ValueKey('restore-backup-tile'),
        leading: const Icon(Icons.restore_outlined),
        title: const Text('Restore data'),
        subtitle: const Text('Restore savings & prices from a JSON backup'),
        onTap: () async {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Restore backup?'),
              content: const Text(
                'Current local data will be replaced with the selected backup file.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Restore'),
                ),
              ],
            ),
          );
          if (confirmed == true) await onRestoreBackup();
        },
      ),
    ],
  );
}

class _SimplePage extends StatelessWidget {
  const _SimplePage({
    required this.title,
    required this.icon,
    required this.children,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon),
              const SizedBox(width: 12),
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ...children,
        ],
      ),
    ),
  );
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.page,
    required this.onTap,
    required this.onAdd,
  });
  final int page;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = colorScheme.primary.withOpacity(.14);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: ClipRRect(
        key: const ValueKey('bottom-navigation'),
        borderRadius: BorderRadius.circular(36),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer.withOpacity(.94),
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: colorScheme.outlineVariant, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 22,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slot = constraints.maxWidth / 3;
                const indicatorWidth = 86.0;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      left: slot * page + (slot - indicatorWidth) / 2,
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: indicatorWidth,
                          height: 48,
                          decoration: BoxDecoration(
                            color: active,
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: IconButton(
                            key: const ValueKey('prices-tab'),
                            onPressed: () => onTap(0),
                            icon: const Icon(Icons.trending_up),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              reverseDuration: const Duration(
                                milliseconds: 180,
                              ),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale: Tween<double>(
                                        begin: .88,
                                        end: 1,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                              child: page == 1
                                  ? SizedBox(
                                      key: const ValueKey('add-tab'),
                                      width: 86,
                                      height: 48,
                                      child: FilledButton(
                                        onPressed: onAdd,
                                        style: FilledButton.styleFrom(
                                          shape: const StadiumBorder(),
                                          padding: EdgeInsets.zero,
                                        ),
                                        child: const Icon(Icons.add),
                                      ),
                                    )
                                  : SizedBox(
                                      key: const ValueKey('home-tab'),
                                      width: 86,
                                      height: 48,
                                      child: IconButton(
                                        onPressed: () => onTap(1),
                                        icon: const Icon(
                                          Icons.account_balance_wallet_outlined,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: IconButton(
                            key: const ValueKey('settings-tab'),
                            onPressed: () => onTap(2),
                            icon: const Icon(Icons.tune),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ConvertSheet extends StatefulWidget {
  const _ConvertSheet();

  @override
  State<_ConvertSheet> createState() => _ConvertSheetState();
}

class _ConvertSheetState extends State<_ConvertSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  AssetType _fromAsset = AssetType.idr;
  AssetType _toAsset = AssetType.usd;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, <String, Object?>{
      'from_asset': _fromAsset.name,
      'to_asset': _toAsset.name,
      'amount': _parseAmount(_amountController.text),
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: colorScheme.outlineVariant),
    );
    final decoration = InputDecoration(
      filled: true,
      fillColor: colorScheme.surfaceContainerHighest,
      border: outline,
      enabledBorder: outline,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Convert assets',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<AssetType>(
              key: const ValueKey('convert-from-asset'),
              value: _fromAsset,
              decoration: decoration.copyWith(labelText: 'From'),
              items: AssetType.values
                  .map(
                    (asset) => DropdownMenuItem(
                      value: asset,
                      child: Text(asset.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _fromAsset = value;
                  if (_fromAsset == _toAsset) {
                    _toAsset = AssetType.values.firstWhere(
                      (asset) => asset != value,
                    );
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('convert-amount-field'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: decoration.copyWith(
                labelText: 'Amount',
                prefixText: _fromAsset.symbol,
              ),
              validator: (value) {
                final raw = (value ?? '').trim();
                final valid = RegExp(r'^\d+(?:[.,]\d+)?$').hasMatch(raw);
                if (!valid || _parseAmount(raw) <= 0) {
                  return 'Enter a valid amount';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<AssetType>(
              key: const ValueKey('convert-to-asset'),
              value: _toAsset,
              decoration: decoration.copyWith(labelText: 'To'),
              items: AssetType.values
                  .map(
                    (asset) => DropdownMenuItem(
                      value: asset,
                      child: Text(asset.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _toAsset = value;
                  if (_toAsset == _fromAsset) {
                    _fromAsset = AssetType.values.firstWhere(
                      (asset) => asset != value,
                    );
                  }
                });
              },
            ),
            const SizedBox(height: 18),
            FilledButton(
              key: const ValueKey('submit-conversion-button'),
              onPressed: _save,
              child: const Text('Convert'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddSavingSheet extends StatefulWidget {
  const _AddSavingSheet();
  @override
  State<_AddSavingSheet> createState() => _AddSavingSheetState();
}

class _AddSavingSheetState extends State<_AddSavingSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _sourceController = TextEditingController();
  AssetType _asset = AssetType.idr;
  bool _goldMode = false;
  bool _today = true;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amountController.dispose();
    _sourceController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      SavingEntry(
        asset: _goldMode ? AssetType.gold : _asset,
        amount: _parseAmount(_amountController.text),
        source: _sourceController.text.trim(),
        date: _date,
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDate: _date,
    );
    if (picked != null)
      setState(() {
        _date = picked;
        _today = false;
      });
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + inset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add savings', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 18),
            _CashGoldToggle(
              selectedGold: _goldMode,
              onChanged: (gold) => setState(() => _goldMode = gold),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 370,
              child: _CashFields(
                asset: _goldMode ? AssetType.gold : _asset,
                availableAssets: _goldMode
                    ? const [AssetType.gold]
                    : const [AssetType.idr, AssetType.sar, AssetType.usd],
                today: _today,
                date: _date,
                amountController: _amountController,
                sourceController: _sourceController,
                onAssetChanged: (asset) => setState(() {
                  if (!_goldMode) _asset = asset;
                }),
                onTodayChanged: (today) => setState(() {
                  _today = today;
                  if (today) _date = DateTime.now();
                }),
                onPickDate: _pickDate,
                onSave: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CashGoldToggle extends StatelessWidget {
  const _CashGoldToggle({required this.selectedGold, required this.onChanged});
  final bool selectedGold;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = colorScheme.primary;
    return GestureDetector(
      key: const ValueKey('cash-gold-toggle'),
      onHorizontalDragEnd: (
        _,
      ) {}, // Gold input locked until price flow is ready.
      child: Container(
        height: 56,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(28),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              AnimatedAlign(
                alignment: selectedGold
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: Container(
                  width: constraints.maxWidth / 2 - 2,
                  height: 48,
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x12000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ModeButton(
                      label: 'Cash',
                      active: !selectedGold,
                      color: accent,
                      onTap: () => onChanged(false),
                    ),
                  ),
                  Expanded(
                    child: _ModeButton(
                      label: 'Gold · locked',
                      active: false,
                      color: colorScheme.onSurfaceVariant,
                      onTap: () {},
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      shape: const StadiumBorder(),
      foregroundColor: active
          ? color
          : Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    child: Text(
      label,
      style: TextStyle(fontWeight: active ? FontWeight.w700 : FontWeight.w500),
    ),
  );
}

class _CashFields extends StatelessWidget {
  const _CashFields({
    required this.asset,
    required this.availableAssets,
    required this.today,
    required this.date,
    required this.amountController,
    required this.sourceController,
    required this.onAssetChanged,
    required this.onTodayChanged,
    required this.onPickDate,
    required this.onSave,
  });
  final AssetType asset;
  final List<AssetType> availableAssets;
  final bool today;
  final DateTime date;
  final TextEditingController amountController, sourceController;
  final ValueChanged<AssetType> onAssetChanged;
  final ValueChanged<bool> onTodayChanged;
  final VoidCallback onPickDate, onSave;
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: colorScheme.outlineVariant, width: 1),
    );
    final fieldDecoration = InputDecoration(
      filled: true,
      fillColor: colorScheme.surfaceContainerHighest,
      border: outline,
      enabledBorder: outline,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 1.6,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<AssetType>(
          value: asset,
          decoration: fieldDecoration.copyWith(labelText: 'Currency'),
          items: availableAssets
              .map(
                (item) =>
                    DropdownMenuItem(value: item, child: Text(item.label)),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) onAssetChanged(value);
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: today ? null : onPickDate,
                borderRadius: BorderRadius.circular(18),
                child: InputDecorator(
                  decoration: fieldDecoration.copyWith(
                    labelText: 'Date',
                    fillColor: today
                        ? colorScheme.surfaceContainer
                        : colorScheme.surfaceContainerHighest,
                  ),
                  child: Text(_formatDate(date)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxTheme(
                  data: CheckboxThemeData(
                    shape: const CircleBorder(),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  child: Checkbox(
                    value: today,
                    onChanged: (value) => onTodayChanged(value ?? false),
                  ),
                ),
                const Text('Today', style: TextStyle(fontSize: 12)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey('amount-field'),
          controller: amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: fieldDecoration.copyWith(
            labelText: 'Amount',
            prefixText: asset.symbol,
          ),
          validator: (value) {
            final raw = (value ?? '').trim();
            final amount = RegExp(r'^\d+(?:[.,]\d+)?$').hasMatch(raw)
                ? _parseAmount(raw)
                : double.nan;
            return !amount.isFinite || amount <= 0
                ? 'Enter a valid amount'
                : null;
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: sourceController,
          decoration: fieldDecoration.copyWith(
            labelText: 'Source (optional)',
            hintText: 'Where did it come from?',
          ),
        ),
        const Spacer(),
        FilledButton(
          onPressed: onSave,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: const StadiumBorder(),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

String _formatAmount(double amount) {
  final raw = amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  final parts = raw.split('.');
  final grouped = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return parts.length == 1 ? grouped : '$grouped,${parts.last}';
}

double _parseAmount(String value) =>
    double.parse(value.trim().replaceAll('.', '').replaceAll(',', '.'));
String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
