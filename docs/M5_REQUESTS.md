# בקשות מאתר "מתכנתים בכיף" — פרוטוקול הבקר M5-RCU

**למי:** מי שמתחזק את קוד האתר "מתכנתים בכיף" (או את סביבת הפיתוח שבנתה אותו).
**מטרה:** לקבל את הפקודות המדויקות שהאתר שולח לבקר ZMROBO M5-RCU ב־Bluetooth, כדי שאפליקציית Robokeff AI Play תוכל להזיז את הרובוט בבטחה.
**חשוב:** אין לנחש ערכים. כל ערך שנמסר צריך להיות מועתק מהקוד הפועל או מוקלט מתקשורת אמיתית עם בקר.

---

## 1. מה כבר ידוע (לא צריך לשלוח שוב)

| נושא | ערך | מקור |
|---|---|---|
| שירות BLE | `0xFFE0` | קוד החיבור הקודם |
| מאפיין BLE | `0xFFE1` (notify + write) | קוד החיבור הקודם |
| מבנה מסגרת | 20 בייטים: `86 AB 14 · קטגוריה · op · אורך · 13 בייטי מידע · CF` | לוגים מ־28.10.2026 |
| checksum | לא נמצא checksum | לוגים |
| בקשת זיהוי | `86 AB 14 E8 80 10 00×13 CF` | קוד החיבור הקודם |
| תשובת זיהוי | `op 0x81`, טקסט `M5V662BMAIN` או `M5V652BDEBUG` | לוגים |
| תשובות נוספות | `op 0x87`, `op 0x90` (מלאות אפסים) | לוגים, משמעות לא ידועה |
| קושחה | MicroPython 3.4.0, מודול `rcu` (118 פונקציות), `sensor` (40) | סריקת USB |

---

## 2. מה אנחנו מבקשים

### א. חיבור
1. האם האתר מסנן התקנים לפי שם או לפי שירות? מה השם שהבקר מפרסם (`namePrefix`)?
2. האם כותבים עם `writeValueWithResponse` או `writeValueWithoutResponse`?
3. האם יש שלב "לחיצת יד" (handshake) אחרי הזיהוי, לפני שליחת פקודות?
4. מה המשמעות של התשובות `op 0x87` ו־`op 0x90`?
5. האם הבקר שולח ACK על כל פקודה? איך הוא נראה?
6. מה הקצב המרבי של פקודות (כמה בשנייה) ומה ה־timeout בין פקודה לתשובה?

### ב. מנועים — הכי חשוב
לכל פקודה: הבייטים המלאים (20 בייטים), ומה כל בייט אומר.

| # | פעולה | דוגמה שצריך לקבל |
|---|---|---|
| 1 | מנוע M1 במהירות X קדימה | בייטים מלאים ל־X=30, ‏X=50, ‏X=100 |
| 2 | מנוע M1 אחורה | כנ"ל |
| 3 | מנוע M2 קדימה / אחורה | כנ"ל |
| 4 | שני המנועים יחד (נסיעה קדימה) | מהירות 30 |
| 5 | פנייה במקום (M1 קדימה, M2 אחורה) | מהירות 30 |
| 6 | **עצירת מנוע בודד** | M1, M2 |
| 7 | **עצירת כל המנועים** | — |
| 8 | **עצירה כללית של הבקר** (`SetRcuStop`, אם קיימת ב־BLE) | — |
| 9 | נסיעה מוגבלת בזמן (למשל שנייה אחת) | אם קיים בפרוטוקול |
| 10 | טווח מהירות (מינימום/מקסימום) ואיך מקודד מספר שלילי | — |

### ג. אור, צליל ומסך
| # | פעולה |
|---|---|
| 11 | נורת LED בצבע (אדום, ירוק, כחול, RGB חופשי) + כיבוי |
| 12 | צפצוף / צליל בתדר / מנגינה |
| 13 | הבעת פנים או טקסט על מסך הבקר |

### ד. חיישנים
לכל חיישן: הבקשה ששולחים, דוגמת תשובה גולמית (hex), ואיך מפרשים את הערך.
| # | חיישן | יציאה |
|---|---|---|
| 14 | הטיה (`GetTiltAxis`, ערוצים X/Y/Z) | P1 |
| 15 | מרחק אולטרסוני (`GetUltrasound`) | — |
| 16 | חיישן צבע (`GetColorSensor`) | — |
| 17 | כפתורי הבקר (שמאל/ימין) | — |
| 18 | חיישן קו (`GetTraceV2I2C`) | — |
| 19 | מקודדי מנוע (`GetMotorCode`) | — |

### ה. בטיחות
20. האם הבקר עוצר את המנועים לבד כשחיבור ה־Bluetooth נקטע? אחרי כמה זמן?
21. אם לא — האם אפשר להתקין על הבקר סקריפט MicroPython קטן שעוצר כשלא מגיעה פקודה תוך חצי שנייה?
22. בלוג מופיעים `>>>` ו־`raw REPL` על ערוץ ה־Bluetooth. האם אפשר לשלוח שורות MicroPython דרך FFE1 (למשל `rcu.SetMotorStop()`)? אם כן — מה חתימות הפונקציות (`SetMotorSpeed`, `SetMotorStop`, `SetRcuStop`, `SetLedColor`, `SetInBeep`)?

### ו. גרסאות
23. האם יש הבדל בפרוטוקול בין `M5V662BMAIN` ל־`M5V652BDEBUG`?
24. האם הבקר תומך ב־BLE בלבד, או גם ב־Bluetooth Classic (SPP)? (חשוב ל־iPhone/iPad)

---

## 3. הדרך הקלה: להקליט את מה שהאתר שולח

אם קשה לחלץ את הקוד, אפשר להקליט את הפקודות בזמן שימוש רגיל באתר:

1. פותחים את "מתכנתים בכיף" ב־Chrome במחשב.
2. לוחצים F12 ← לשונית **Console**.
3. מדביקים את הקוד הזה ולוחצים Enter **לפני** שמתחברים לבקר:

```js
(() => {
  const log = [];
  const hex = (v) => Array.from(new Uint8Array(v.buffer ?? v, v.byteOffset ?? 0, v.byteLength), (b) => b.toString(16).padStart(2, '0')).join(' ');
  const P = BluetoothRemoteGATTCharacteristic.prototype;
  for (const name of ['writeValue', 'writeValueWithResponse', 'writeValueWithoutResponse']) {
    const orig = P[name];
    if (!orig) continue;
    P[name] = function (data) {
      const row = { at: new Date().toISOString(), dir: 'tx', method: name, uuid: this.uuid, hex: hex(data), note: window.__m5note || '' };
      log.push(row); console.log('%cM5 TX', 'color:#2457F5;font-weight:bold', row.note, row.hex);
      return orig.call(this, data);
    };
  }
  const origStart = P.startNotifications;
  P.startNotifications = async function () {
    this.addEventListener('characteristicvaluechanged', (e) => {
      const row = { at: new Date().toISOString(), dir: 'rx', uuid: this.uuid, hex: hex(e.target.value), note: window.__m5note || '' };
      log.push(row); console.log('%cM5 RX', 'color:#1F8A5B', row.hex);
    });
    return origStart.call(this);
  };
  window.m5note = (t) => { window.__m5note = t; console.log('— עכשיו מקליטים:', t); };
  window.m5save = () => {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([JSON.stringify({ kind: 'm5-tx-rx-capture', rows: log }, null, 2)], { type: 'application/json' }));
    a.download = 'm5-capture-' + Date.now() + '.json'; a.click();
  };
  console.log('מקליט פקודות M5. לפני כל בלוק כתבו m5note("שם הפעולה"), ובסוף m5save()');
})();
```

4. מתחברים לבקר כרגיל.
5. **הרימו את הרובוט כך שהגלגלים באוויר.**
6. לפני כל בדיקה כותבים בקונסול, למשל: `m5note("M1 קדימה מהירות 30")`, ואז מריצים באתר את הבלוק המתאים.
7. חוזרים על זה לכל השורות בטבלאות 1–19.
8. בסוף כותבים `m5save()`, ונשמר קובץ JSON. שולחים אותו אלינו.

---

## 4. איך להחזיר את התשובות

עדיף קובץ JSON בפורמט הזה (או טבלה עם אותם שדות):

```json
{
  "controller": "M5V662BMAIN",
  "write": "withResponse",
  "commands": [
    {
      "name": "M1 forward",
      "params": { "speed": 30 },
      "hex": "86 ab 14 ?? ?? ?? ...",
      "bytes": { "3": "category", "4": "op", "5": "motor id", "6": "speed" },
      "reply_hex": "86 ab 14 ...",
      "source": "file.js line 123 / capture",
      "tested_on_robot": true
    }
  ],
  "sensors": [
    { "name": "ultrasound", "request_hex": "…", "reply_hex": "…", "decode": "bytes 6-7 little-endian, cm" }
  ],
  "safety": { "auto_stop_on_disconnect": "yes/no/unknown", "after_ms": null }
}
```

לכל ערך ציינו מאיפה הוא הגיע: מהקוד (שם קובץ ושורה) או מהקלטה, והאם הוא נבדק על רובוט אמיתי.

---

## 5. סדר עדיפויות

1. **עצירה** (שורות 6–8, 20) — בלי זה לא מפעילים מנועים.
2. **נסיעה ופנייה** (שורות 1–5, 10).
3. ACK, קצב ו־timeouts (שאלות 5–6).
4. אור וצליל (11–13).
5. חיישנים (14–19).
6. REPL וגרסאות (22–24).

תודה! — צוות Robokeff
