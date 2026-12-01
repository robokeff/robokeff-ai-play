Pod::Spec.new do |s|
  s.name             = 'vision_hand'
  s.version          = '0.0.1'
  s.summary          = 'Apple Vision hand pose for Aikeff'
  s.homepage         = 'https://robokeff.co.il'
  s.license          = { :type => 'MIT' }
  s.author           = { 'RoboKeff' => 'info@robokeff.co.il' }
  s.source           = { :path => '.' }
  s.source_files     = 'vision_hand/Sources/vision_hand/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '14.0'
  s.swift_version    = '5.0'
  s.frameworks       = 'Vision', 'CoreVideo'
end
