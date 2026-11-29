import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// בדיקת עדכונים מול GitHub Releases. כל בנייה ב-GitHub מפרסמת גרסה עם תג build-<מספר>.
class UpdateInfo {
  final int build;
  final String name;
  final String notes;
  final Uri apkUrl;
  const UpdateInfo(this.build, this.name, this.notes, this.apkUrl);
}

class Updater {
  static const repo = 'robokeff/robokeff-ai-play';

  /// מחזיר מספר בנייה מתג כמו "build-42", או null.
  static int? buildFromTag(String tag) {
    final m = RegExp(r'^build-(\d+)$').firstMatch(tag.trim());
    return m == null ? null : int.parse(m.group(1)!);
  }

  static Future<UpdateInfo?> check() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final local = int.tryParse(info.buildNumber) ?? 0;
      final res = await http
          .get(Uri.parse('https://api.github.com/repos/$repo/releases/latest'), headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final remote = buildFromTag(j['tag_name'] as String? ?? '');
      if (remote == null || remote <= local) return null;
      final assets = (j['assets'] as List? ?? []).cast<Map<String, dynamic>>();
      final apk = assets.where((a) => (a['name'] as String).endsWith('.apk')).toList();
      if (apk.isEmpty) return null;
      return UpdateInfo(remote, j['name'] as String? ?? 'גרסה $remote', j['body'] as String? ?? '',
          Uri.parse(apk.first['browser_download_url'] as String));
    } catch (_) {
      return null; // בלי אינטרנט — ממשיכים כרגיל
    }
  }

  /// פותח את ההורדה; Android מציג "להתקין?" בסיומה.
  static Future<void> install(UpdateInfo u) => launchUrl(u.apkUrl, mode: LaunchMode.externalApplication);
}
