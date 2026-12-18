require "json"

package = JSON.parse(File.read(File.join(__dir__, "package.json")))
ios_sdk = package["ezoic"]["iosSdk"]

core_framework = "ios/Frameworks/EzoicConsentCoreBinary.xcframework"
ads_framework = "ios/Frameworks/EzoicAdsSDKBinary.xcframework"
cmp_framework = "ios/Frameworks/EzoicCmpSDKBinary.xcframework"
# The pod of @ezoic/react-native-cmp-sdk, which vendors EzoicConsentCoreBinary
# and EzoicCmpSDKBinary itself.
cmp_pod = "EzoicReactNativeCmpSdk"

# The app's package.json (the first one above the Podfile's directory), or nil.
# RN evaluates podspecs while the Podfile is still loading, so this is where the
# app's settings are.
app_package = lambda do
  return nil unless defined?(Pod::Config)
  dir = Pod::Config.instance.installation_root.to_s
  until File.exist?(File.join(dir, "package.json"))
    parent = File.dirname(dir)
    return nil if parent == dir
    dir = parent
  end
  app = JSON.parse(File.read(File.join(dir, "package.json")))
  app.is_a?(Hash) ? app : nil
rescue JSON::ParserError
  nil
end.call || {}

# EzoicAdsSDKBinary links against EzoicConsentCoreBinary, so the app needs
# exactly one copy of it (and of the CMP, when included). CocoaPods rejects two
# pods vendoring the same framework, and React Native autolinks only the app's
# own dependencies, so this package can't require the CMP package. When the app
# depends on the CMP package too, its pod (autolinked the same way) provides
# both frameworks and this pod depends on it; otherwise this pod vendors them.
# Same dependency keys as RN's autolinking.
uses_cmp_pod = %w[dependencies peerDependencies devDependencies].any? do |key|
  deps = app_package[key]
  deps.is_a?(Hash) && deps.key?("@ezoic/react-native-cmp-sdk")
end

# `"ezoic": { "includeCmp": false }` in the app's package.json leaves the
# built-in CMP out: no EzoicCmpSDKBinary, no reference to it. Absent or true
# includes it. The CMP package always contains the CMP, so with it the flag has
# no effect.
ezoic_settings = app_package["ezoic"].is_a?(Hash) ? app_package["ezoic"] : {}
include_cmp = ezoic_settings["includeCmp"] != false
if !include_cmp && uses_cmp_pod
  Pod::UI.warn "EzoicReactNativeSdk: \"ezoic\": { \"includeCmp\": false } has no effect " \
    "while the app depends on @ezoic/react-native-cmp-sdk, which contains the CMP."
  include_cmp = true
end

# `"ezoic": { "includeMeta": false }` in the app's package.json leaves Meta
# Audience Network out: no GoogleMobileAdsMediationFacebook pod (Google's Meta
# adapter, which brings FBAudienceNetwork), no reference to it. Absent or true
# includes it. Apps whose primary audience is children under 13 must set it
# (Meta's COPPA policy).
include_meta = ezoic_settings["includeMeta"] != false

vendored = if uses_cmp_pod
  [ads_framework]
elsif include_cmp
  [core_framework, ads_framework, cmp_framework]
else
  [core_framework, ads_framework]
end

missing = vendored.reject do |framework|
  File.exist?(File.join(__dir__, framework, "Info.plist"))
end
unless missing.empty?
  raise Pod::Informative, "EzoicReactNativeSdk: #{missing.join(", ")} missing. " \
    "They ship in the npm package; in a git checkout run `npm install` or " \
    "`node scripts/fetch-ios-sdk.js` in #{__dir__} to download EzoicAdsSDK #{ios_sdk["version"]}"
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
privacy_bundles = vendored.filter_map { |framework| privacy_bundle.call(framework) }.to_h

Pod::Spec.new do |s|
  s.name         = "EzoicReactNativeSdk"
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

  # The ads binary finds the built-in CMP at runtime by its Objective-C class
  # name and never references it, so a static link would leave the CMP out.
  # ios/EzoicCmpLink.swift references it, compiled only with EZOIC_INCLUDE_CMP.
  # Google Mobile Ads likewise creates the Meta adapter by class name only;
  # ios/EzoicMetaLink.swift references it, compiled only with
  # EZOIC_INCLUDE_META. ios/EzoicInMobiLink.m references Google's InMobi
  # adapter's class symbol (it has no public header) and needs no condition:
  # InMobi is always included.
  # Set before install_modules_dependencies, which merges into this hash.
  conditions = []
  conditions << "EZOIC_INCLUDE_CMP" if include_cmp
  conditions << "EZOIC_INCLUDE_META" if include_meta
  unless conditions.empty?
    s.pod_target_xcconfig = {
      "SWIFT_ACTIVE_COMPILATION_CONDITIONS" => "$(inherited) #{conditions.join(" ")}"
    }
  end

  install_modules_dependencies(s)

  # Native Ezoic Ads SDK (vends the `EzoicAdsSDKBinary` module, which re-exports
  # `EzoicConsentCoreBinary`) and, unless excluded, the built-in CMP
  # (`EzoicCmpSDKBinary`), bundled in the npm package by scripts/fetch-ios-sdk.js
  # instead of the EzoicAdsSDK pod. These are the `-cocoapods` builds: static
  # frameworks that link the host's PrebidMobile / GoogleMobileAds / DTBiOSSDK
  # rather than embedding them.
  s.vendored_frameworks = vendored
  # One bundle per vendored framework's PrivacyInfo.xcprivacy (see
  # privacy_bundle above). A framework the CMP pod vendors ships its manifest
  # from that pod.
  s.resource_bundles = privacy_bundles unless privacy_bundles.empty?
  if uses_cmp_pod
    # Same native SDK version on both sides: the ads binary is built against
    # this exact core binary.
    s.dependency cmp_pod, package["version"]
  end

  # Pins from package.json `ezoic.iosSdk.podDependencies`; they must match what
  # the bundled binary was built against (PrebidMobile's Swift ABI is exact).
  # They include Google's InMobi mediation adapter
  # (GoogleMobileAdsMediationInMobi, which brings the dynamic InMobiSDK), the
  # version the dist Package.swift pins; every app gets it, and it needs Google
  # Mobile Ads 13.3 or later.
  ios_sdk["podDependencies"].each do |name, requirement|
    s.dependency name, requirement
  end
  # Meta Audience Network (GAM SDK Bidding): Google's Meta mediation adapter
  # and, through it, FBAudienceNetwork, from `ezoic.iosSdk.metaPodDependencies`
  # (the versions the dist Package.swift pins). The `-cocoapods` ads binary
  # never links the adapter, so this pod adds it, unless the app opts out.
  if include_meta
    ios_sdk["metaPodDependencies"].each do |name, requirement|
      s.dependency name, requirement
    end
  end
  s.swift_version = "5.9"
end
