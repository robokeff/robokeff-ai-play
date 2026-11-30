import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/share/whatsapp_share.dart';

void main() {
  test('הודעת וואטסאפ כוללת שם וקישור הורדה', () {
    final m = WhatsAppShare.message(from: 'נועה');
    expect(m, contains('Aikeff'));
    expect(m, contains('נועה'));
    expect(m, contains(WhatsAppShare.downloadUrl));
  });
  test('בלי שם — בלי שורת המלצה', () => expect(WhatsAppShare.message(), isNot(contains('ממליץ'))));
  test('קישור wa.me מקודד נכון', () {
    final u = WhatsAppShare.link(from: 'איתי');
    expect(u.host, 'wa.me');
    expect(Uri.decodeComponent(u.query.substring(5)), WhatsAppShare.message(from: 'איתי'));
  });
}
