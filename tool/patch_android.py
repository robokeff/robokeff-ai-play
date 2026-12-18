"""מכין את תיקיית android שנוצרה ע"י flutter create: הרשאות, minSdk, שם, חתימה קבועה."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
man = root / 'android/app/src/main/AndroidManifest.xml'
m = man.read_text(encoding='utf-8')
perms = '''
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-feature android:name="android.hardware.camera" android:required="false"/>
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="false"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30"/>
'''
if 'android.permission.CAMERA' not in m:
    m = re.sub(r'(<manifest[^>]*>)', r'\1' + perms, m, count=1)
m = re.sub(r'android:label="[^"]*"', 'android:label="Aikeff"', m, count=1)
if '<data android:scheme="https"' not in m:
    q = '''    <queries>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
        <intent><action android:name="android.speech.RecognitionService"/></intent>
    </queries>
'''
    m = m.replace('</manifest>', q + '</manifest>')
man.write_text(m, encoding='utf-8')

g = root / 'android/app/build.gradle.kts'
s = g.read_text(encoding='utf-8')
s = re.sub(r'minSdk\s*=\s*[^\n]+', 'minSdk = 24', s, count=1)
if 'keystoreProperties' not in s:
    s = 'import java.util.Properties\nimport java.io.FileInputStream\n\n' + s
    s = s.replace('android {', '''val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {''', 1)
    s = s.replace('    buildTypes {', '''    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {''', 1)
    s = s.replace('signingConfig = signingConfigs.getByName("debug")',
                  'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")', 1)
# R8 shrinking breaks MediaPipe/ML Kit native bindings (JNI looks classes up by name) — keep everything.
if 'isMinifyEnabled = false' not in s:
    s = s.replace('signingConfig = if (keystorePropertiesFile.exists())',
                  'isMinifyEnabled = false\n            isShrinkResources = false\n            signingConfig = if (keystorePropertiesFile.exists())', 1)
g.write_text(s, encoding='utf-8')
import shutil
for d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']:
    src = root / f'assets/icon/ic_launcher_{d}.png'
    dst = root / f'android/app/src/main/res/mipmap-{d}/ic_launcher.png'
    if src.exists() and dst.parent.exists():
        shutil.copyfile(src, dst)
# סיבוב המסך (Surface.ROTATION_*) לדארט — כדי לסובב את תמונת המצלמה וזיהוי היד כשהמסך לרוחב
for act in (root / 'android/app/src/main').rglob('MainActivity.kt'):
    pkg = re.search(r'^package\s+([\w.]+)', act.read_text(encoding='utf-8'), re.M).group(1)
    act.write_text(f'''package {pkg}

import android.os.Build
import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {{
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "robokeff/display").setMethodCallHandler {{ call, result ->
            if (call.method == "rotation") {{
                val d = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display
                        else windowManager.defaultDisplay
                result.success(d?.rotation ?: Surface.ROTATION_0)
            }} else {{
                result.notImplemented()
            }}
        }}
    }}
}}
''', encoding='utf-8')
print('android patched')
