"""מכין את תיקיית android שנוצרה ע"י flutter create: הרשאות, minSdk, שם, חתימה קבועה."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
man = root / 'android/app/src/main/AndroidManifest.xml'
m = man.read_text(encoding='utf-8')
perms = '''
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.CAMERA"/>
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
m = re.sub(r'android:label="[^"]*"', 'android:label="Robokeff AI Play"', m, count=1)
if '<data android:scheme="https"' not in m:
    q = '''    <queries>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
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
g.write_text(s, encoding='utf-8')
print('android patched')
