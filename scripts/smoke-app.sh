#!/usr/bin/env bash
# Builds a throwaway React Native app that installs this repo's packages as
# npm tarballs, the way a publisher's app does:
#
#   scripts/smoke-app.sh <ads|cmp|both> <workdir> [android] [ios]
#
#   ads   @ezoic/react-native-sdk alone
#   cmp   @ezoic/react-native-cmp-sdk alone
#   both  both packages (one copy of each native framework expected)
#
# With no platform given it builds both. <workdir> is created (or reused) and
# holds the tarballs, the app and the iOS DerivedData. After each build it
# prints which native CMP copies ended up in the app and fails unless the CMP
# is in the app exactly when expected: always with the CMP package, and with
# the ads package alone unless EZOIC_SMOKE_INCLUDE_CMP=false. It also checks
# that Google's Meta Audience Network adapter is in the app exactly when
# expected: with the ads package unless EZOIC_SMOKE_INCLUDE_META=false, and
# that Google's InMobi adapter is in the app whenever the ads package is (it
# has no opt-out).
#
# Environment:
#   EZOIC_IOS_SDK_ZIP_DIR=<dir>   passed to scripts/fetch-ios-sdk.js while packing
#                                 (local, unreleased XCFramework zips)
#   EZOIC_SMOKE_MAVEN_LOCAL=1     add mavenLocal() to the generated app's Android
#                                 repositories (local, unreleased Maven artifacts)
#   EZOIC_SMOKE_RN_VERSION=<v>    React Native version of the app (default: the
#                                 repo's react-native devDependency)
#   EZOIC_SMOKE_INCLUDE_CMP=false set `"ezoic": { "includeCmp": false }` in the
#                                 app's package.json (the built-in CMP removal
#                                 flag); otherwise the key is left out
#   EZOIC_SMOKE_INCLUDE_META=false leave Meta Audience Network out: iOS sets
#                                 `"ezoic": { "includeMeta": false }` in the
#                                 app's package.json, Android adds the README's
#                                 Gradle exclude of com.google.ads.mediation:facebook
#                                 to android/app/build.gradle; otherwise neither
#   USE_FRAMEWORKS=static|dynamic Podfile linkage; defaults to static whenever the
#                                 ads package is installed (it requires it)
set -euo pipefail

variant="${1:-}"
workdir="${2:-}"
case "$variant" in ads | cmp | both) ;; *)
  echo "usage: $0 <ads|cmp|both> <workdir> [android] [ios]" >&2
  exit 2
  ;;
esac
[ -n "$workdir" ] || { echo "usage: $0 <ads|cmp|both> <workdir> [android] [ios]" >&2; exit 2; }
shift 2
platforms="${*:-android ios}"

repo="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$workdir"
workdir="$(cd "$workdir" && pwd)"
pkgs="$workdir/packages"
app="$workdir/EzoicSmoke"
rn_version="${EZOIC_SMOKE_RN_VERSION:-$(node -p "require('$repo/package.json').devDependencies['react-native']")}"

log() { printf '\n==> %s\n' "$*"; }
fail() { echo "smoke-app: FAIL: $*" >&2; exit 1; }

include_cmp_flag="${EZOIC_SMOKE_INCLUDE_CMP:-true}"
case "$include_cmp_flag" in true | false) ;; *)
  echo "EZOIC_SMOKE_INCLUDE_CMP must be true or false" >&2
  exit 2
  ;;
esac
# The CMP package always contains the CMP; the flag only removes it from the
# ads package.
expect_cmp=true
if [ "$variant" = ads ] && [ "$include_cmp_flag" = false ]; then expect_cmp=false; fi

include_meta_flag="${EZOIC_SMOKE_INCLUDE_META:-true}"
case "$include_meta_flag" in true | false) ;; *)
  echo "EZOIC_SMOKE_INCLUDE_META must be true or false" >&2
  exit 2
  ;;
esac
# Meta comes with the ads package only.
expect_meta=false
if [ "$variant" != cmp ] && [ "$include_meta_flag" = true ]; then expect_meta=true; fi
# InMobi comes with the ads package, always.
expect_inmobi=false
if [ "$variant" != cmp ]; then expect_inmobi=true; fi

log "Packing ($variant)"
rm -rf "$pkgs" && mkdir -p "$pkgs"
tarballs=()
if [ "$variant" != cmp ]; then
  (cd "$repo" && npm pack --silent --pack-destination "$pkgs" >/dev/null)
  tarballs+=("$pkgs"/ezoic-react-native-sdk-*.tgz)
fi
if [ "$variant" != ads ]; then
  (cd "$repo/cmp" && npm pack --silent --pack-destination "$pkgs" >/dev/null)
  tarballs+=("$pkgs"/ezoic-react-native-cmp-sdk-*.tgz)
fi

if [ ! -d "$app" ]; then
  log "Creating a React Native $rn_version app"
  (cd "$workdir" && npx --yes @react-native-community/cli@latest init EzoicSmoke \
    --version "$rn_version" --pm npm --skip-install --skip-git-init --install-pods false)
fi

log "Installing ${tarballs[*]##*/}"
cd "$app"
npm uninstall --silent @ezoic/react-native-sdk @ezoic/react-native-cmp-sdk >/dev/null 2>&1 || true
npm install --silent --legacy-peer-deps "${tarballs[@]}"

log "App package.json: includeCmp=$include_cmp_flag includeMeta=$include_meta_flag (CMP expected in the app: $expect_cmp, Meta: $expect_meta)"
INCLUDE_CMP="$include_cmp_flag" INCLUDE_META="$include_meta_flag" node -e '
const fs = require("fs");
const pkg = JSON.parse(fs.readFileSync("package.json", "utf8"));
for (const [key, env] of [["includeCmp", "INCLUDE_CMP"], ["includeMeta", "INCLUDE_META"]]) {
  if (process.env[env] === "false") {
    pkg.ezoic = { ...(pkg.ezoic || {}), [key]: false };
  } else if (pkg.ezoic) {
    delete pkg.ezoic[key];
    if (Object.keys(pkg.ezoic).length === 0) delete pkg.ezoic;
  }
}
fs.writeFileSync("package.json", JSON.stringify(pkg, null, 2) + "\n");
'

{
  echo "import { useEffect, useState } from 'react';"
  echo "import { Button, SafeAreaView, Text } from 'react-native';"
  [ "$variant" != cmp ] && echo "import { EzoicAds } from '@ezoic/react-native-sdk';"
  [ "$variant" != ads ] && echo "import { EzoicCmp } from '@ezoic/react-native-cmp-sdk';"
  cat <<'EOF'

export default function App() {
  const [status, setStatus] = useState('starting');
  useEffect(() => {
EOF
  if [ "$variant" = cmp ]; then
    cat <<'EOF'
    EzoicCmp.initialize('example.com', { debugEnabled: true });
    EzoicCmp.presentConsentIfRequired().then((o) => setStatus(JSON.stringify(o)));
EOF
  else
    cat <<'EOF'
    EzoicAds.setAppContent({ language: 'en', genre: 'News' });
    EzoicAds.initialize({ domain: 'example.com', appPaid: false, debugEnabled: true })
      .then(() => Promise.all([EzoicAds.isBuiltInCmpIncluded(), EzoicAds.isPrivacyOptionsRequired()]))
      .then(([cmp, v]) => setStatus(`built-in CMP included: ${cmp}, privacy options required: ${v}`))
      .catch((e) => setStatus(String(e)));
EOF
  fi
  cat <<'EOF'
  }, []);
  return (
    <SafeAreaView>
      <Text>{status}</Text>
EOF
  if [ "$variant" = cmp ]; then
    echo "      <Button title=\"Privacy choices\" onPress={() => EzoicCmp.presentConsentSettings()} />"
  else
    echo "      <Button title=\"Privacy choices\" onPress={() => EzoicAds.presentConsentSettings()} />"
  fi
  [ "$variant" = both ] && echo "      <Button title=\"Reset\" onPress={() => EzoicCmp.resetConsent()} />"
  cat <<'EOF'
    </SafeAreaView>
  );
}
EOF
} > App.tsx

build_android() {
  log "Android: assembleDebug"
  local gradle=android/build.gradle
  # The Ezoic SDKs need the Kotlin 2.2 Gradle plugin (see README "Android").
  sed -i.bak -E 's/kotlinVersion = "[^"]+"/kotlinVersion = "2.2.21"/' "$gradle"
  sed -i.bak -E 's/classpath\("org\.jetbrains\.kotlin:kotlin-gradle-plugin"\)/classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.21")/' "$gradle"
  if [ "${EZOIC_SMOKE_MAVEN_LOCAL:-}" = 1 ] && ! grep -q mavenLocal "$gradle"; then
    printf '\nallprojects {\n    repositories {\n        mavenLocal()\n    }\n}\n' >> "$gradle"
  fi
  rm -f "$gradle.bak"
  # Android has no includeMeta flag: an app leaves Meta out with the Gradle
  # exclude from the README, added here between markers (removed on reuse).
  local app_gradle=android/app/build.gradle
  sed -i.bak '/^\/\/ ezoic-smoke-meta-begin$/,/^\/\/ ezoic-smoke-meta-end$/d' "$app_gradle"
  rm -f "$app_gradle.bak"
  if [ "$include_meta_flag" = false ]; then
    cat >> "$app_gradle" <<'GRADLE'
// ezoic-smoke-meta-begin
configurations.configureEach {
    exclude group: "com.google.ads.mediation", module: "facebook"
}
// ezoic-smoke-meta-end
GRADLE
  fi
  (cd android && ./gradlew --quiet assembleDebug)
  log "Android: Ezoic dependencies of the app"
  (cd android && ./gradlew --quiet :app:dependencies --configuration debugRuntimeClasspath) |
    grep -E 'ezoic|mediation:(facebook|inmobi)' || true
  log "Android: EzoicCmp, Meta and InMobi adapter class definitions in the APK"
  local apk dex dexdump count=0 meta=0 inmobi=0 descriptors
  apk="$(ls android/app/build/outputs/apk/debug/*.apk | head -1)"
  dexdump="$(ls -d "${ANDROID_HOME:?set ANDROID_HOME}"/build-tools/*/ | tail -1)dexdump"
  dex="$(mktemp -d)"
  unzip -q -o "$apk" 'classes*.dex' -d "$dex"
  for f in "$dex"/*.dex; do
    descriptors="$("$dexdump" "$f" 2>/dev/null | grep "Class descriptor  : " || true)"
    count=$((count + $(grep -c "'Lcom/ezoic/ads/sdk/privacy/cmp/EzoicCmp;'" <<< "$descriptors" || true)))
    meta=$((meta + $(grep -c "'Lcom/google/ads/mediation/facebook/FacebookMediationAdapter;'" <<< "$descriptors" || true)))
    inmobi=$((inmobi + $(grep -c "'Lcom/google/ads/mediation/inmobi/InMobiMediationAdapter;'" <<< "$descriptors" || true)))
  done
  rm -rf "$dex"
  echo "$apk: EzoicCmp $count, FacebookMediationAdapter $meta, InMobiMediationAdapter $inmobi"
  if [ "$expect_inmobi" = true ]; then
    [ "$inmobi" -eq 1 ] || fail "expected one InMobiMediationAdapter class in the APK, found $inmobi"
  else
    [ "$inmobi" -eq 0 ] || fail "the APK has $inmobi InMobiMediationAdapter classes without the ads package"
  fi
  if [ "$expect_meta" = true ]; then
    [ "$meta" -eq 1 ] || fail "expected one FacebookMediationAdapter class in the APK, found $meta"
  else
    [ "$meta" -eq 0 ] || fail "Meta excluded, but the APK has $meta FacebookMediationAdapter classes"
  fi
  if [ "$expect_cmp" = true ]; then
    [ "$count" -eq 1 ] || fail "expected one EzoicCmp class in the APK, found $count"
  else
    [ "$count" -eq 0 ] || fail "includeCmp=false, but the APK has $count EzoicCmp classes"
    local deps
    deps="$(cd android && ./gradlew --quiet :app:dependencies --configuration debugRuntimeClasspath)"
    grep -q 'com.ezoic.sdk:ezoic-consent-core' <<< "$deps" || fail "ezoic-consent-core missing from the app"
  fi
}

build_ios() {
  local linkage="${USE_FRAMEWORKS:-}"
  if [ -z "$linkage" ] && [ "$variant" != cmp ]; then linkage=static; fi
  log "iOS: pod install (USE_FRAMEWORKS=${linkage:-<unset>})"
  if [ -n "$linkage" ]; then
    (cd ios && USE_FRAMEWORKS="$linkage" RCT_NEW_ARCH_ENABLED=1 pod install)
  else
    (cd ios && unset USE_FRAMEWORKS && RCT_NEW_ARCH_ENABLED=1 pod install)
  fi
  log "iOS: simulator build"
  local dd="$workdir/DerivedData"
  xcodebuild -quiet -workspace ios/EzoicSmoke.xcworkspace -scheme EzoicSmoke \
    -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$dd" build
  log "iOS: pods vendoring an Ezoic framework"
  grep -l 'Ezoic[A-Za-z]*Binary' ios/Pods/Target\ Support\ Files/*/*-xcframeworks.sh |
    while read -r script; do
      echo "$(basename "$(dirname "$script")"): $(grep -oE 'Ezoic[A-Za-z]*Binary\.xcframework' "$script" | sort -u | tr '\n' ' ')"
    done
  log "iOS: EzoicCmpSDKBinary.framework copies in the build"
  find "$dd/Build/Products" -type d -name 'EzoicCmpSDKBinary.framework' | sed "s#$dd/##"
  local binary="$dd/Build/Products/Debug-iphonesimulator/EzoicSmoke.app/EzoicSmoke.debug.dylib"
  [ -f "$binary" ] || binary="$dd/Build/Products/Debug-iphonesimulator/EzoicSmoke.app/EzoicSmoke"
  echo "CmpController class definitions in the app binary: $(nm -U "$binary" | grep -c '__DATA__TtC17EzoicCmpSDKBinary13CmpController$' || true)"
  # The ads binary finds the CMP by this Objective-C class name at runtime and
  # never references it, so a missing link reference fails silently: check it.
  local provider cmp_symbols
  provider="$(nm -U "$binary" | grep -c ' _OBJC_CLASS_\$_EZBuiltInCmpProvider$' || true)"
  cmp_symbols="$(nm "$binary" | grep -c 'EzoicCmpSDKBinary' || true)"
  echo "EZBuiltInCmpProvider class definitions in the app binary: $provider"
  echo "EzoicCmpSDKBinary symbols in the app binary: $cmp_symbols"
  if [ "$expect_cmp" = true ]; then
    [ "$provider" -eq 1 ] || fail "expected EZBuiltInCmpProvider in the app binary, found $provider"
  else
    [ "$provider" -eq 0 ] || fail "includeCmp=false, but the app binary defines EZBuiltInCmpProvider"
    [ "$cmp_symbols" -eq 0 ] || fail "includeCmp=false, but the app binary has $cmp_symbols EzoicCmpSDKBinary symbols"
    [ -z "$(find "$dd/Build/Products" -type d -name 'EzoicCmpSDKBinary.framework')" ] ||
      fail "includeCmp=false, but EzoicCmpSDKBinary.framework is in the build"
  fi
  # Google Mobile Ads creates the Meta adapter by class name only, so a missing
  # link reference would also fail silently. The app's -ObjC (CocoaPods' default)
  # loads the adapter anyway, so also check the pod's own reference to it. The
  # adapter is static; FBAudienceNetwork is a dynamic framework in the app.
  local products="$dd/Build/Products/Debug-iphonesimulator"
  local pod_binary="$products/EzoicReactNativeSdk/EzoicReactNativeSdk.framework/EzoicReactNativeSdk"
  local adapter adapter_refs fb_framework meta_pod
  adapter="$(nm -U "$binary" | grep -c ' _OBJC_CLASS_\$_GADMediationAdapterFacebook$' || true)"
  adapter_refs="$(nm -u "$pod_binary" | grep -c '_OBJC_CLASS_\$_GADMediationAdapterFacebook$' || true)"
  fb_framework="$(find "$products/EzoicSmoke.app" -type d -name 'FBAudienceNetwork.framework' | wc -l | tr -d ' ')"
  meta_pod="$(grep -c '^  - GoogleMobileAdsMediationFacebook ' ios/Podfile.lock || true)"
  echo "GADMediationAdapterFacebook class definitions in the app binary: $adapter"
  echo "GADMediationAdapterFacebook references in the EzoicReactNativeSdk pod: $adapter_refs"
  echo "FBAudienceNetwork.framework in the app: $fb_framework"
  echo "GoogleMobileAdsMediationFacebook in Podfile.lock: $meta_pod"
  if [ "$expect_meta" = true ]; then
    [ "$adapter" -eq 1 ] || fail "expected GADMediationAdapterFacebook in the app binary, found $adapter"
    [ "$adapter_refs" -ge 1 ] || fail "the EzoicReactNativeSdk pod does not reference GADMediationAdapterFacebook"
    [ "$fb_framework" -eq 1 ] || fail "expected FBAudienceNetwork.framework in the app, found $fb_framework"
  else
    [ "$adapter" -eq 0 ] || fail "Meta excluded, but the app binary defines GADMediationAdapterFacebook"
    [ "$adapter_refs" -eq 0 ] || fail "Meta excluded, but the EzoicReactNativeSdk pod references GADMediationAdapterFacebook"
    [ "$fb_framework" -eq 0 ] || fail "Meta excluded, but FBAudienceNetwork.framework is in the app"
    [ "$meta_pod" -eq 0 ] || fail "Meta excluded, but Podfile.lock has GoogleMobileAdsMediationFacebook"
  fi
  # InMobi the same way, always with the ads package. InMobiSDK is a dynamic
  # framework in the app.
  local inmobi inmobi_refs inmobi_framework
  inmobi="$(nm -U "$binary" | grep -c ' _OBJC_CLASS_\$_GADMediationAdapterInMobi$' || true)"
  inmobi_refs=0
  if [ -f "$pod_binary" ]; then
    inmobi_refs="$(nm -u "$pod_binary" | grep -c '_OBJC_CLASS_\$_GADMediationAdapterInMobi$' || true)"
  fi
  inmobi_framework="$(find "$products/EzoicSmoke.app" -type d -name 'InMobiSDK.framework' | wc -l | tr -d ' ')"
  echo "GADMediationAdapterInMobi class definitions in the app binary: $inmobi"
  echo "GADMediationAdapterInMobi references in the EzoicReactNativeSdk pod: $inmobi_refs"
  echo "InMobiSDK.framework in the app: $inmobi_framework"
  if [ "$expect_inmobi" = true ]; then
    [ "$inmobi" -eq 1 ] || fail "expected GADMediationAdapterInMobi in the app binary, found $inmobi"
    [ "$inmobi_refs" -ge 1 ] || fail "the EzoicReactNativeSdk pod does not reference GADMediationAdapterInMobi"
    [ "$inmobi_framework" -eq 1 ] || fail "expected InMobiSDK.framework in the app, found $inmobi_framework"
  else
    [ "$inmobi" -eq 0 ] || fail "the app binary defines GADMediationAdapterInMobi without the ads package"
  fi
}

for platform in $platforms; do
  case "$platform" in
    android) build_android ;;
    ios) build_ios ;;
    *) echo "unknown platform $platform" >&2; exit 2 ;;
  esac
done
log "Done: $variant, includeCmp=$include_cmp_flag, includeMeta=$include_meta_flag, InMobi expected=$expect_inmobi ($platforms)"
