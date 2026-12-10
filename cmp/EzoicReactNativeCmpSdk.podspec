require "json"

package = JSON.parse(File.read(File.join(__dir__, "package.json")))
ios_sdk = package["ezoic"]["iosSdk"]
frameworks = %w[EzoicConsentCoreBinary EzoicCmpSDKBinary].map { |name| "ios/Frameworks/#{name}.xcframework" }

missing = frameworks.reject { |framework| File.exist?(File.join(__dir__, framework, "Info.plist")) }
unless missing.empty?
  raise Pod::Informative, "EzoicReactNativeCmpSdk: #{missing.join(", ")} missing. " \
    "They ship in the npm package; in a git checkout run " \
    "`node ../scripts/fetch-ios-sdk.js --package .` in #{__dir__} to download EzoicCmpSDK #{ios_sdk["version"]}"
end

# The privacy manifest of a bundled framework (PrivacyInfo.xcprivacy at the
# framework root, from native 1.28.0), or nil when the bundled release has
# none. These `-cocoapods` frameworks are static: CocoaPods links them and
# copies nothing out of them, so the manifest would never reach the app or
# Xcode's privacy report. The podspec ships it in a resource bundle instead, as
# Google-Mobile-Ads-SDK does. Every slice carries the same manifest; ios-arm64
# is always present.
privacy_bundle = lambda do |framework|
  name = File.basename(framework, ".xcframework")
  path = "#{framework}/ios-arm64/#{name}.framework/PrivacyInfo.xcprivacy"
  File.file?(File.join(__dir__, path)) ? ["#{name.delete_suffix("Binary")}PrivacyInfo", [path]] : nil
end
privacy_bundles = frameworks.filter_map { |framework| privacy_bundle.call(framework) }.to_h

Pod::Spec.new do |s|
  s.name         = "EzoicReactNativeCmpSdk"
  s.version      = package["version"]
  s.summary      = package["description"]
  s.homepage     = package["homepage"]
  s.license      = package["license"]
  s.authors      = package["author"]

  s.platforms    = { :ios => min_ios_version_supported }
  s.source       = { :git => "https://github.com/ezoic/react-native-sdk.git", :tag => "v#{s.version}" }

  s.source_files = "ios/**/*.{h,m,mm,swift,cpp}"
  s.private_header_files = "ios/**/*.h"
  # Keep the xcframeworks' headers out of source_files / private_header_files.
  # exclude_files also filters vendored_frameworks and resource_bundles, so
  # exclude only those source extensions: not the bundles themselves, and not
  # the PrivacyInfo.xcprivacy files the resource bundles below take from them.
  s.exclude_files = "ios/Frameworks/*.xcframework/**/*.{h,m,mm,swift,cpp}"

  install_modules_dependencies(s)

  # Native Ezoic CMP (vends the `EzoicCmpSDKBinary` module, which re-exports
  # the `EzoicConsentCoreBinary` it imports), bundled in the npm package by
  # scripts/fetch-ios-sdk.js. Static frameworks with no pod dependencies. When
  # the app also has @ezoic/react-native-sdk, that pod depends on this one for
  # both frameworks instead of vendoring its own copies.
  s.vendored_frameworks = frameworks
  # One bundle per framework's PrivacyInfo.xcprivacy (see privacy_bundle above).
  s.resource_bundles = privacy_bundles unless privacy_bundles.empty?
  s.swift_version = "5.9"
end
