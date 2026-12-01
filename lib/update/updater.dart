import 'dart:io' show Platform;
import 'dart:convert';
import 'dart:ffi' show Abi;

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// בדיקת עדכונים מול GitHub Releases. כל בנייה ב-GitHub מפרסמת גרסה עם תג build-<מספר>.
class UpdateInfo {
  final int build;
  final String name;
  final String notes;
  final Uri apkUrl;
  final String abi;
  const UpdateInfo(this.build, this.name, this.notes, this.apkUrl, [this.abi = 'arm64']);

  /// קישור קבוע שתמיד מוריד את הגרסה האחרונה — גם אם נוצרה גרסה חדשה בין הבדיקה להורדה.
  Uri get latestUrl => Uri.parse('https://github.com/${Updater.repo}/releases/latest/download/Aikeff-$abi.apk');
}

class Updater {
  static const repo = 'robokeff/robokeff-ai-play';

  /// מחזיר מספר בנייה מתג כמו "build-42", או null.
  static int? buildFromTag(String tag) {
    final m = RegExp(r'^build-(\d+)$').firstMatch(tag.trim());
    return m == null ? null : int.parse(m.group(1)!);
  }

  static int buildFromVersionCode(int code) => code % 1000;

  /// בוחר את ה-APK שמתאים למעבד; אם אין — APK כללי.
  static String? pickApk(List<String> names, String abi) {
    final apks = names.where((n) => n.endsWith('.apk')).toList();
    if (apks.isEmpty) return null;
    return apks.firstWhere((n) => n.endsWith('-$abi.apk'), orElse: () => apks.firstWhere((n) => !n.contains('-arm'), orElse: () => apks.first));
  }

  static Future<UpdateInfo?> check() async {
    if (!Platform.isAndroid) return null; // אייפון מתעדכן דרך TestFlight / App Store
    try {
      final info = await PackageInfo.fromPlatform();
      // ב-split-per-abi אנדרואיד מוסיף 1000/2000 למספר הבנייה — משווים רק את המספר עצמו
      final local = buildFromVersionCode(int.tryParse(info.buildNumber) ?? 0);
      final res = await http
          .get(Uri.parse('https://api.github.com/repos/$repo/releases/latest'), headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final remote = buildFromTag(j['tag_name'] as String? ?? '');
      if (remote == null || remote <= local) return null;
      final assets = (j['assets'] as List? ?? []).cast<Map<String, dynamic>>();
      final names = assets.map((a) => a['name'] as String).toList();
      final abi = Abi.current() == Abi.androidArm ? 'arm32' : 'arm64';
      final pick = pickApk(names, abi);
      if (pick == null) return null;
      final asset = assets.firstWhere((a) => a['name'] == pick);
      return UpdateInfo(remote, j['name'] as String? ?? 'גרסה $remote', j['body'] as String? ?? '',
          Uri.parse(asset['browser_download_url'] as String), abi);
    } catch (_) {
      return null; // בלי אינטרנט — ממשיכים כרגיל
    }
  }

  /// פותח את ההורדה; Android מציג "להתקין?" בסיומה.
  /// מוריד תמיד את האחרונה (קישור latest) — לא גרסה ישנה שנבדקה לפני כמה דקות.
  static Future<void> install(UpdateInfo u) => launchUrl(u.latestUrl, mode: LaunchMode.externalApplication);
}
