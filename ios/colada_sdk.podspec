#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint colada_sdk.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'colada_sdk'
  s.version          = '0.4.0'
  s.summary          = 'Flutter SDK for Colada mobile attribution and event tracking.'
  s.description      = <<-DESC
A Flutter bridge over the native Colada iOS SDK for mobile attribution and event tracking.
                       DESC
  s.homepage         = 'https://github.com/3laween/colada-sdk-flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Colada' => 'engineering@coladaapp.io' }
  s.source           = { :path => '.' }
  # Same sources the Swift Package Manager manifest compiles — see
  # colada_sdk/Package.swift. Both packaging formats must stay in step.
  s.source_files     = 'colada_sdk/Sources/colada_sdk/**/*.swift'
  s.dependency 'Flutter'
  # The native Colada iOS SDK, bundled with this plugin as a prebuilt dynamic
  # framework. CocoaPods Trunk has been read-only since 2 December 2026, so no
  # Colada version after 0.3.0 can be published there for a `s.dependency` to
  # resolve. CocoaPods embeds the framework in the app, with its privacy manifest.
  #
  # Swift Package Manager apps read colada_sdk/Package.swift instead, which pins
  # the same release from the public binary package. Change both together with
  # tool/update-ios-framework.sh; tool/check-ios-framework.sh fails CI if they
  # drift apart.
  s.vendored_frameworks = 'Frameworks/Colada.xcframework'
  s.platform = :ios, '13.0'
  s.swift_version = '5.9'
  # Flutter plugin convention. It applies to this plugin's own code only: the
  # vendored Colada.framework above is dynamic and is still embedded.
  s.static_framework = true

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
