import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WidgetClockConfig {
  const WidgetClockConfig({
    this.cityName = 'Madiun',
    this.timezone = 'Asia/Jakarta',
    this.use24Hour = true,
  });

  final String cityName;
  final String timezone;
  final bool use24Hour;

  WidgetClockConfig copyWith({
    String? cityName,
    String? timezone,
    bool? use24Hour,
  }) => WidgetClockConfig(
    cityName: cityName ?? this.cityName,
    timezone: timezone ?? this.timezone,
    use24Hour: use24Hour ?? this.use24Hour,
  );
}

class TimezoneOption {
  const TimezoneOption(this.label, this.iana);
  final String label;
  final String iana;
}

const List<TimezoneOption> kTimezoneOptions = [
  TimezoneOption('Madiun / Jakarta (WIB · UTC+7)', 'Asia/Jakarta'),
  TimezoneOption('Surabaya (WIB · UTC+7)', 'Asia/Jakarta'),
  TimezoneOption('Bandung (WIB · UTC+7)', 'Asia/Jakarta'),
  TimezoneOption('Makassar / Bali (WITA · UTC+8)', 'Asia/Makassar'),
  TimezoneOption('Jayapura (WIT · UTC+9)', 'Asia/Jayapura'),
  TimezoneOption('Singapore (SGT · UTC+8)', 'Asia/Singapore'),
  TimezoneOption('Kuala Lumpur (MYT · UTC+8)', 'Asia/Kuala_Lumpur'),
  TimezoneOption('Tokyo (JST · UTC+9)', 'Asia/Tokyo'),
  TimezoneOption('Seoul (KST · UTC+9)', 'Asia/Seoul'),
  TimezoneOption('Riyadh (AST · UTC+3)', 'Asia/Riyadh'),
  TimezoneOption('Dubai (GST · UTC+4)', 'Asia/Dubai'),
  TimezoneOption('London (GMT/BST)', 'Europe/London'),
  TimezoneOption('Paris / Berlin (CET/CEST)', 'Europe/Paris'),
  TimezoneOption('New York (EST/EDT)', 'America/New_York'),
  TimezoneOption('Los Angeles (PST/PDT)', 'America/Los_Angeles'),
  TimezoneOption('Sydney (AEST/AEDT)', 'Australia/Sydney'),
];

class WidgetSyncService {
  static const _channel = MethodChannel('com.example.savetrail_app/widget');
  static const _targetKey = 'piggylog.target_idr';
  static const _cityKey = 'piggylog.widget_city';
  static const _timezoneKey = 'piggylog.widget_timezone';
  static const _use24hKey = 'piggylog.widget_24h';

  static Future<double?> loadTargetIdr() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getDouble(_targetKey);
    if (value == null || value <= 0 || !value.isFinite) return null;
    return value;
  }

  static Future<void> saveTargetIdr(double? targetIdr) async {
    final prefs = await SharedPreferences.getInstance();
    if (targetIdr == null || targetIdr <= 0 || !targetIdr.isFinite) {
      await prefs.remove(_targetKey);
    } else {
      await prefs.setDouble(_targetKey, targetIdr);
    }
  }

  static Future<WidgetClockConfig> loadClockConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return WidgetClockConfig(
      cityName: prefs.getString(_cityKey) ?? 'Madiun',
      timezone: prefs.getString(_timezoneKey) ?? 'Asia/Jakarta',
      use24Hour: prefs.getBool(_use24hKey) ?? true,
    );
  }

  static Future<void> saveClockConfig(WidgetClockConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cityKey, config.cityName);
    await prefs.setString(_timezoneKey, config.timezone);
    await prefs.setBool(_use24hKey, config.use24Hour);
  }

  static Future<void> updateWidget({
    double? currentIdr,
    double? targetIdr,
    WidgetClockConfig? clockConfig,
  }) async {
    try {
      await _channel.invokeMethod<void>('updateWidget', {
        if (currentIdr != null) 'currentIdr': currentIdr,
        if (targetIdr != null) 'targetIdr': targetIdr,
        if (clockConfig != null) 'cityName': clockConfig.cityName,
        if (clockConfig != null) 'timezone': clockConfig.timezone,
        if (clockConfig != null) 'use24Hour': clockConfig.use24Hour,
      });
    } on MissingPluginException {
      // Ignored on non-Android platforms or in widget tests.
    } catch (_) {
      // Never block UI if widget update fails.
    }
  }
}
