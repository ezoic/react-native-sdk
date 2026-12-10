import { describe, expect, it } from '@jest/globals';
import {
  normalizeConfig,
  normalizeSize,
  coerceAdUnitId,
  initialBannerHeight,
  mapRewardResult,
  styleSetsHeight,
} from '../helpers';

describe('normalizeConfig', () => {
  it('passes through domain and defaults nothing it should not', () => {
    expect(normalizeConfig({ domain: 'example.com' })).toEqual({
      domain: 'example.com',
    });
  });
  it('keeps explicit flags', () => {
    expect(
      normalizeConfig({ domain: 'x.com', debugEnabled: true, testMode: false })
    ).toEqual({ domain: 'x.com', debugEnabled: true, testMode: false });
  });
  it('keeps the 1.13 pageview and consent flags', () => {
    expect(
      normalizeConfig({
        domain: 'x.com',
        autoTrackPageviews: false,
        cmpEnabled: false,
        autoPresentConsent: false,
      })
    ).toEqual({
      domain: 'x.com',
      autoTrackPageviews: false,
      cmpEnabled: false,
      autoPresentConsent: false,
    });
  });
  it('keeps appPaid, including false', () => {
    expect(normalizeConfig({ domain: 'x.com', appPaid: false })).toEqual({
      domain: 'x.com',
      appPaid: false,
    });
    expect(normalizeConfig({ domain: 'x.com', appPaid: true })).toEqual({
      domain: 'x.com',
      appPaid: true,
    });
  });
  it('omits appPaid when unset so nothing is sent to bidders', () => {
    expect(normalizeConfig({ domain: 'x.com' })).not.toHaveProperty('appPaid');
  });
  it('omits the 1.13 flags when unset so native defaults (true) apply', () => {
    const out = normalizeConfig({ domain: 'x.com' });
    expect(out).not.toHaveProperty('autoTrackPageviews');
    expect(out).not.toHaveProperty('cmpEnabled');
    expect(out).not.toHaveProperty('autoPresentConsent');
  });
  it('throws when domain is missing', () => {
    // @ts-expect-error intentionally invalid
    expect(() => normalizeConfig({})).toThrow(/domain/i);
  });
});

describe('normalizeSize', () => {
  it('returns a single WxH string unchanged', () => {
    expect(normalizeSize('300x250')).toBe('300x250');
  });
  it('trims whitespace in a list', () => {
    expect(normalizeSize('300x250, 320x50')).toBe('300x250,320x50');
  });
  it('returns empty string for undefined', () => {
    expect(normalizeSize(undefined)).toBe('');
  });
});

describe('coerceAdUnitId', () => {
  it('keeps a numeric string', () => {
    expect(coerceAdUnitId('12345')).toBe('12345');
  });
  it('coerces a number to string', () => {
    expect(coerceAdUnitId(12345)).toBe('12345');
  });
  it('canonicalises to the integer both natives parse (leading zeros, spaces, +)', () => {
    expect(coerceAdUnitId('012345')).toBe('12345');
    expect(coerceAdUnitId('000')).toBe('0');
    expect(coerceAdUnitId(' 42 ')).toBe('42');
    expect(coerceAdUnitId('+7')).toBe('7');
    expect(coerceAdUnitId('-0')).toBe('0');
  });
  it('keeps precision beyond Number.MAX_SAFE_INTEGER', () => {
    expect(coerceAdUnitId('0012345678901234567890')).toBe(
      '12345678901234567890'
    );
  });
  it('passes non-integers through for native to reject', () => {
    expect(coerceAdUnitId('abc')).toBe('abc');
    expect(coerceAdUnitId('0x10')).toBe('0x10');
    expect(coerceAdUnitId('1.5')).toBe('1.5');
    expect(coerceAdUnitId('')).toBe('');
  });
});

describe('initialBannerHeight', () => {
  it('is the tallest requested size', () => {
    expect(initialBannerHeight('300x250')).toBe(250);
    expect(initialBannerHeight('320x50, 300x250')).toBe(250);
  });
  it('is 50 without a usable size (the native phone default, 320x50)', () => {
    expect(initialBannerHeight(undefined)).toBe(50);
    expect(initialBannerHeight('')).toBe(50);
    expect(initialBannerHeight('fluid')).toBe(50);
  });
});

describe('styleSetsHeight', () => {
  it('reads objects, arrays and nested arrays; later entries win', () => {
    expect(styleSetsHeight(undefined)).toBe(false);
    expect(styleSetsHeight({ width: 300 })).toBe(false);
    expect(styleSetsHeight({ height: 0 })).toBe(true);
    expect(styleSetsHeight([{ width: 1 }, [null, { height: 20 }]])).toBe(true);
    expect(styleSetsHeight([{ height: 20 }, { height: undefined }])).toBe(
      false
    );
    expect(styleSetsHeight([false, { height: '50%' }])).toBe(true);
  });
});

describe('mapRewardResult', () => {
  it('returns the reward when earned', () => {
    expect(
      mapRewardResult({ earned: true, type: 'coins', amount: 10 })
    ).toEqual({ type: 'coins', amount: 10 });
  });
  it('returns null when not earned', () => {
    expect(mapRewardResult({ earned: false, type: '', amount: 0 })).toBeNull();
  });
  it('returns null for missing result', () => {
    expect(mapRewardResult(null)).toBeNull();
    expect(mapRewardResult(undefined)).toBeNull();
  });
});
