"""מכין את תיקיית ios שנוצרה ע"י flutter create: שם, הרשאות (מצלמה, מיקרופון, דיבור, Bluetooth),
לאורך בלבד, iOS 15.5 (ML Kit) ו-Podfile עם ההרשאות של permission_handler."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
ios = root / 'ios'

# ---- Info.plist ----
pl = ios / 'Runner/Info.plist'
s = pl.read_text(encoding='utf-8')
keys = {
    'NSCameraUsageDescription': 'המצלמה מזהה תנועות יד, פנים, גוף, צבעים וכרטיסים כדי להזיז את הרובוט.',
    'NSMicrophoneUsageDescription': 'המיקרופון שומע פקודות קוליות לרובוט.',
    'NSSpeechRecognitionUsageDescription': 'זיהוי דיבור הופך פקודות קוליות לתנועות של הרובוט.',
    'NSBluetoothAlwaysUsageDescription': 'Bluetooth מחבר את האפליקציה לרובוט M5.',
    'NSBluetoothPeripheralUsageDescription': 'Bluetooth מחבר את האפליקציה לרובוט M5.',
}
add = ''
for k, v in keys.items():
    if k not in s:
        add += f'\t<key>{k}</key>\n\t<string>{v}</string>\n'
s = re.sub(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)', r'\1Aikeff\2', s, count=1)
# לאורך בלבד (כמו באנדרואיד)
s = re.sub(r'<key>UISupportedInterfaceOrientations</key>\s*<array>.*?</array>',
           '<key>UISupportedInterfaceOrientations</key>\n\t<array>\n\t\t<string>UIInterfaceOrientationPortrait</string>\n\t</array>',
           s, count=1, flags=re.S)
if 'ITSAppUsesNonExemptEncryption' not in s:
    add += '\t<key>ITSAppUsesNonExemptEncryption</key>\n\t<false/>\n'
idx = s.rfind('</dict>')
s = s[:idx] + add + s[idx:]
pl.write_text(s, encoding='utf-8')

# ---- גרסת iOS מינימלית ----
pbx = ios / 'Runner.xcodeproj/project.pbxproj'
p = pbx.read_text(encoding='utf-8')
p = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.5;', p)
pbx.write_text(p, encoding='utf-8')

# ---- Podfile ----
(ios / 'Podfile').write_text('''platform :ios, '15.5'

ENV['COCOAPODS_DISABLE_STATS'] = 'true'

project 'Runner', {
  'Debug' => :debug,
  'Profile' => :release,
  'Release' => :release,
}

def flutter_root
  generated_xcode_build_settings_path = File.expand_path(File.join('..', 'Flutter', 'Generated.xcconfig'), __FILE__)
  unless File.exist?(generated_xcode_build_settings_path)
    raise "#{generated_xcode_build_settings_path} must exist. Run flutter pub get first"
  end
  File.foreach(generated_xcode_build_settings_path) do |line|
    matches = line.match(/FLUTTER_ROOT\\=(.*)/)
    return matches[1].strip if matches
  end
  raise "FLUTTER_ROOT not found in #{generated_xcode_build_settings_path}"
end

require File.expand_path(File.join('packages', 'flutter_tools', 'bin', 'podhelper'), flutter_root)

flutter_ios_podfile_setup

target 'Runner' do
  use_frameworks!
  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
  target 'RunnerTests' do
    inherit! :search_paths
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'
      defs = config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] || ['$(inherited)']
      defs = [defs] if defs.is_a?(String)
      # permission_handler: רק ההרשאות שהאפליקציה צריכה
      defs += ['PERMISSION_CAMERA=1', 'PERMISSION_MICROPHONE=1', 'PERMISSION_SPEECH_RECOGNIZER=1', 'PERMISSION_BLUETOOTH=1']
      config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] = defs
    end
  end
end
''', encoding='utf-8')
print('ios patched')
