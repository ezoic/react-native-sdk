import { describe, expect, it } from '@jest/globals';
import { readFileSync } from 'fs';
import { join } from 'path';

// Both packages ship from one tag at one version, and the core and CMP
// frameworks the ads package bundles must be the ones the CMP package bundles.

const root = join(__dirname, '..', '..');
const read = (...parts: string[]) => readFileSync(join(root, ...parts), 'utf8');
const ads = JSON.parse(read('package.json'));
const cmp = JSON.parse(read('cmp', 'package.json'));

const SHA256 = /^([0-9a-f]{64}|TODO-RELEASE)$/;

describe('package pins', () => {
  it('ships both packages at the same version', () => {
    expect(cmp.version).toBe(ads.version);
  });

  it('keeps package-lock.json at the package version', () => {
    const lock = JSON.parse(read('package-lock.json'));
    expect(lock.version).toBe(ads.version);
    expect(lock.packages[''].version).toBe(ads.version);
  });

  // The Android and iOS SDKs are versioned separately (Android 1.22.2 with
  // iOS 1.23.1), so neither has to match the package version, but both
  // packages must pin the same native release on each platform.
  it('bundles the same native iOS SDK release in both packages', () => {
    expect(cmp.ezoic.iosSdk.version).toBe(ads.ezoic.iosSdk.version);
  });

  it('bundles core, ads and CMP in the ads package and core and CMP in the CMP package', () => {
    expect(Object.keys(ads.ezoic.iosSdk.sha256)).toEqual([
      'EzoicConsentCoreBinary',
      'EzoicAdsSDKBinary',
      'EzoicCmpSDKBinary',
    ]);
    expect(Object.keys(cmp.ezoic.iosSdk.sha256)).toEqual([
      'EzoicConsentCoreBinary',
      'EzoicCmpSDKBinary',
    ]);
  });

  it('pins every framework to a sha256 or the release placeholder', () => {
    for (const sha of [
      ...Object.values(ads.ezoic.iosSdk.sha256),
      ...Object.values(cmp.ezoic.iosSdk.sha256),
    ]) {
      expect(sha).toMatch(SHA256);
    }
  });

  it.each(['EzoicConsentCoreBinary', 'EzoicCmpSDKBinary'])(
    'pins the same %s in both packages',
    (framework) => {
      expect(cmp.ezoic.iosSdk.sha256[framework]).toBe(
        ads.ezoic.iosSdk.sha256[framework]
      );
    }
  );

  // The podspec adds every podDependencies entry unconditionally and the Meta
  // pods only without `"ezoic": { "includeMeta": false }`, so the Meta adapter
  // must stay out of podDependencies. Exact: the dist Package.swift pins
  // googleads-mobile-ios-mediation-meta exactly (tag 6.21.100 = 6.21.1.0).
  it("pins Google's Meta adapter exactly, apart from the unconditional pods", () => {
    const { podDependencies, metaPodDependencies } = ads.ezoic.iosSdk;
    expect(metaPodDependencies).toEqual({
      GoogleMobileAdsMediationFacebook:
        expect.stringMatching(/^\d+\.\d+\.\d+\.\d+$/),
    });
    for (const name of Object.keys(metaPodDependencies)) {
      expect(podDependencies).not.toHaveProperty(name);
    }
    expect(cmp.ezoic.iosSdk.metaPodDependencies).toBeUndefined();
  });

  // InMobi has no opt-out, so its adapter is an unconditional pod. Exact: the
  // dist Package.swift pins googleads-mobile-ios-mediation-inmobi exactly (tag
  // 11.5.000 = 11.5.0.0), and that adapter needs Google Mobile Ads 13.3+.
  it("pins Google's InMobi adapter exactly with Google Mobile Ads 13.3 or later", () => {
    const { podDependencies, metaPodDependencies } = ads.ezoic.iosSdk;
    expect(podDependencies.GoogleMobileAdsMediationInMobi).toMatch(
      /^\d+\.\d+\.\d+\.\d+$/
    );
    expect(metaPodDependencies).not.toHaveProperty(
      'GoogleMobileAdsMediationInMobi'
    );
    const gma = /^~> (\d+)\.(\d+)$/.exec(
      podDependencies['Google-Mobile-Ads-SDK']
    );
    expect(gma).not.toBeNull();
    expect(Number(gma![1])).toBe(13);
    expect(Number(gma![2])).toBeGreaterThanOrEqual(3);
    expect(cmp.ezoic.iosSdk.podDependencies).toBeUndefined();
  });

  it('pins the same native Android SDK release in both packages', () => {
    const version = (gradle: string, artifact: string) =>
      new RegExp(`"com\\.ezoic\\.sdk:${artifact}:([^"]+)"`).exec(gradle)?.[1];
    const adsAndroid = version(
      read('android', 'build.gradle'),
      'ezoic-ads-sdk'
    );
    expect(adsAndroid).toMatch(/^\d+\.\d+\.\d+$/);
    expect(
      version(read('cmp', 'android', 'build.gradle'), 'ezoic-cmp-sdk')
    ).toBe(adsAndroid);
  });
});

describe('CMP package copies', () => {
  it('keeps the consent outcome parser identical to the ads package', () => {
    expect(read('cmp', 'src', 'EzoicConsent.ts')).toBe(
      read('src', 'EzoicConsent.ts')
    );
  });

  it('ships the same LICENSE', () => {
    expect(read('cmp', 'LICENSE')).toBe(read('LICENSE'));
  });

  it('publishes from this repository', () => {
    expect(cmp.repository).toEqual({ ...ads.repository, directory: 'cmp' });
  });
});
