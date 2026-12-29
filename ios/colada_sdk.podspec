Pod::Spec.new do |s|
  s.name             = 'colada_sdk'
  s.version          = '0.4.3'
  s.summary          = 'Flutter SDK for Colada mobile attribution and event tracking.'
  s.description      = <<-DESC
A Flutter bridge over the native Colada iOS SDK for mobile attribution and event tracking.
                       DESC
  s.homepage         = 'https://github.com/3laween/colada-sdk-flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Colada' => 'engineering@coladaapp.io' }
  s.source           = { :path => '.' }
  s.source_files     = 'colada_sdk/Sources/colada_sdk/**/*.swift'
  s.dependency 'Flutter'
  s.vendored_frameworks = 'Frameworks/Colada.xcframework'
  s.platform = :ios, '13.0'
  s.swift_version = '5.9'
  s.static_framework = true

  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
