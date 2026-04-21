import 'package:shared_preferences/shared_preferences.dart';

class UsageService {
  static const String _keyCount = 'copy_count';
  static const String _keyUnlocked = 'is_unlocked';
  static const int freeLimit = 10;
  static const int softWarnAt = 8; // show banner from this copy onward

  static Future<int> getCopyCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyCount) ?? 0;
  }

  static Future<bool> isUnlocked() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyUnlocked) ?? false;
  }

  static Future<void> unlock() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyUnlocked, true);
  }

  /// Increments count, returns new count
  static Future<int> incrementCount() async {
    final prefs = await SharedPreferences.getInstance();
    final count = (prefs.getInt(_keyCount) ?? 0) + 1;
    await prefs.setInt(_keyCount, count);
    return count;
  }

  /// Returns remaining free copies (0 if exhausted)
  static Future<int> remaining() async {
    final count = await getCopyCount();
    final remaining = freeLimit - count;
    return remaining < 0 ? 0 : remaining;
  }

  /// Should show soft banner (bottom bar warning)
  static bool shouldShowSoftBanner(int count) {
    return count >= softWarnAt && count < freeLimit;
  }

  /// Should block and show full paywall
  static bool shouldShowPaywall(int count) {
    return count >= freeLimit;
  }
}
