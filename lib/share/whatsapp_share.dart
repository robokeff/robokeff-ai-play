import 'package:url_launcher/url_launcher.dart';

/// שיתוף האפליקציה בוואטסאפ: פותח את וואטסאפ עם הודעה מוכנה וקישור הורדה.
class WhatsAppShare {
  /// קישור קבוע (רב־פעמי) שמוריד תמיד את הגרסה האחרונה — בלי לעבור בדף הקוד.
  static const downloadUrl = 'https://github.com/robokeff/robokeff-ai-play/releases/latest/download/Aikeff-arm64.apk';

  static String message({String? from}) => [
        '🤖 הכירו את Aikeff של רובוכיף!',
        'אפליקציה לילדים שמזיזה רובוט בתנועות יד, פנים, גוף, צבעים וכרטיסים — דרך המצלמה של הטלפון.',
        if (from != null && from.isNotEmpty) '$from ממליץ/ה לנסות 😊',
        '',
        'להורדה לאנדרואיד:',
        downloadUrl,
      ].join('\n');

  static Uri link({String? from}) => Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message(from: from))}');

  /// מחזיר false אם לא הצליח לפתוח את וואטסאפ.
  static Future<bool> share({String? from}) async {
    try {
      return await launchUrl(link(from: from), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
