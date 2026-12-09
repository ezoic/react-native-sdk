import { beforeEach, describe, expect, it, jest } from '@jest/globals';

// Mock the native TurboModule so no real bridge is required.
jest.mock('../NativeEzoicAds', () => ({
  __esModule: true,
  default: {
    loadInterstitialAd: jest.fn(() => Promise.resolve()),
    showInterstitialAd: jest.fn(() => Promise.resolve()),
    destroyInterstitialAd: jest.fn(() => Promise.resolve()),
  },
}));

// Mock react-native's NativeEventEmitter with a controllable registry so tests
// can push lifecycle events and inspect how many subscriptions are live.
jest.mock('react-native', () => {
  const handlers: Array<{ event: string; cb: (e: unknown) => void }> = [];
  return {
    __emit: (event: string, payload: unknown) => {
      handlers.filter((h) => h.event === event).forEach((h) => h.cb(payload));
    },
    __handlerCount: () => handlers.length,
    NativeEventEmitter: class {
      addListener(event: string, cb: (e: unknown) => void) {
        const entry = { event, cb };
        handlers.push(entry);
        return {
          remove: () => {
            const i = handlers.indexOf(entry);
            if (i >= 0) handlers.splice(i, 1);
          },
        };
      }
    },
  };
});

import * as RN from 'react-native';
import NativeEzoicAds from '../NativeEzoicAds';
import { EzoicInterstitialAd } from '../EzoicInterstitialAd';

const emit = (RN as unknown as { __emit: (e: string, p: unknown) => void })
  .__emit;
const handlerCount = (RN as unknown as { __handlerCount: () => number })
  .__handlerCount;

const loadMock = NativeEzoicAds.loadInterstitialAd as jest.Mock;
const showMock = NativeEzoicAds.showInterstitialAd as jest.Mock;
const destroyMock = NativeEzoicAds.destroyInterstitialAd as jest.Mock<
  (id: string) => Promise<void>
>;

const INTERSTITIAL_EVENT = 'EzoicInterstitialAdEvent';

beforeEach(() => {
  loadMock.mockReset();
  showMock.mockReset();
  destroyMock.mockReset();
  destroyMock.mockImplementation(() => Promise.resolve());
  loadMock.mockImplementation(() => Promise.resolve());
  showMock.mockImplementation(() => Promise.resolve());
});

describe('EzoicInterstitialAd.load', () => {
  it('calls the native load and resolves an instance', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    expect(loadMock).toHaveBeenCalledWith('123');
    expect(ad.adUnitIdentifier).toBe('123');
    ad.destroy();
  });

  it('destroys the subscription and rethrows when the native load fails', async () => {
    const before = handlerCount();
    loadMock.mockImplementationOnce(() => Promise.reject(new Error('no fill')));
    await expect(EzoicInterstitialAd.load('123')).rejects.toThrow('no fill');
    // Failed load must not leak a subscription.
    expect(handlerCount()).toBe(before);
  });

  it('rejects with the native error unchanged, keeping userInfo.code', async () => {
    const nativeError = Object.assign(
      new Error('User consent is required to load ads.'),
      { code: 'EzoicAds', userInfo: { code: 5001 } }
    );
    loadMock.mockImplementationOnce(() => Promise.reject(nativeError));
    await expect(EzoicInterstitialAd.load('123')).rejects.toBe(nativeError);
    expect(nativeError.userInfo.code).toBe(5001);
  });
});

describe('EzoicInterstitialAd.show', () => {
  it('calls the native show and resolves void', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    await expect(ad.show()).resolves.toBeUndefined();
    expect(showMock).toHaveBeenCalledWith('123');
    ad.destroy();
  });

  it('rejects when the native show rejects', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    showMock.mockImplementationOnce(() => Promise.reject(new Error('boom')));
    await expect(ad.show()).rejects.toThrow('boom');
    ad.destroy();
  });
});

describe('EzoicInterstitialAd event routing', () => {
  it('routes each lifecycle event to the matching instance callback', async () => {
    const ad = await EzoicInterstitialAd.load('123');

    let shown = false;
    let impression = false;
    let clicked = false;
    let failedMessage: string | null = null;

    ad.setListeners({
      onShown: () => {
        shown = true;
      },
      onImpression: () => {
        impression = true;
      },
      onClicked: () => {
        clicked = true;
      },
      onFailedToShow: (error) => {
        failedMessage = error.message;
      },
    });

    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type: 'shown' });
    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type: 'impression' });
    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type: 'clicked' });
    emit(INTERSTITIAL_EVENT, {
      adUnitIdentifier: '123',
      type: 'failedToShow',
      message: 'bad',
    });

    expect(shown).toBe(true);
    expect(impression).toBe(true);
    expect(clicked).toBe(true);
    expect(failedMessage).toBe('bad');

    ad.destroy();
  });

  it('ignores events addressed to a different ad unit', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    let shown = false;
    ad.setListeners({
      onShown: () => {
        shown = true;
      },
    });

    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '999', type: 'shown' });
    expect(shown).toBe(false);

    ad.destroy();
  });

  it('surfaces the error code and auto-destroys on failedToShow', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    const before = handlerCount();

    let failed: { message: string; code?: number } | null = null;
    let shownAfterFail = false;
    ad.setListeners({
      onFailedToShow: (error) => {
        failed = error;
      },
      onShown: () => {
        shownAfterFail = true;
      },
    });

    emit(INTERSTITIAL_EVENT, {
      adUnitIdentifier: '123',
      type: 'failedToShow',
      message: 'boom',
      code: 7,
    });
    expect(failed).toEqual({ message: 'boom', code: 7 });
    // Auto-destroy on failedToShow removes the subscription.
    expect(handlerCount()).toBe(before - 1);

    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type: 'shown' });
    expect(shownAfterFail).toBe(false);
  });

  it('auto-destroys on dismissed and drops later events', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    const before = handlerCount();

    let dismissed = false;
    let shownAfterDismiss = false;
    ad.setListeners({
      onDismissed: () => {
        dismissed = true;
      },
      onShown: () => {
        shownAfterDismiss = true;
      },
    });

    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type: 'dismissed' });
    expect(dismissed).toBe(true);
    // Auto-destroy removes the subscription.
    expect(handlerCount()).toBe(before - 1);

    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type: 'shown' });
    expect(shownAfterDismiss).toBe(false);
  });
});

describe('EzoicInterstitialAd double-load / double-show guards', () => {
  it('rejects a second load for an id already loaded/loading', async () => {
    const loaded = new Set<string>();
    loadMock.mockImplementation((...args: unknown[]) => {
      const id = args[0] as string;
      if (loaded.has(id)) {
        return Promise.reject(
          new Error(`An ad is already loaded/loading for ad unit ${id}`)
        );
      }
      loaded.add(id);
      return Promise.resolve();
    });

    const ad = await EzoicInterstitialAd.load('123');
    await expect(EzoicInterstitialAd.load('123')).rejects.toThrow(
      'already loaded/loading'
    );
    ad.destroy();
  });

  it('rejects a second show while the first is in flight; first settles', async () => {
    const ad = await EzoicInterstitialAd.load('123');

    let firstInFlight = false;
    let releaseFirst: (() => void) | undefined;
    showMock.mockImplementation(() => {
      if (firstInFlight) {
        return Promise.reject(
          new Error('A show is already in progress for ad unit 123')
        );
      }
      firstInFlight = true;
      return new Promise<void>((resolve) => {
        releaseFirst = () => resolve();
      });
    });

    const first = ad.show();
    await expect(ad.show()).rejects.toThrow('already in progress');

    releaseFirst?.();
    await expect(first).resolves.toBeUndefined();
    ad.destroy();
  });
});

describe('EzoicInterstitialAd.destroy', () => {
  it('releases the native ad of an unshown ad, once', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    ad.destroy();
    ad.destroy();
    expect(destroyMock).toHaveBeenCalledTimes(1);
    expect(destroyMock).toHaveBeenCalledWith('123');
  });

  it('lets the same ad unit load again after destroy', async () => {
    const loaded = new Set<string>();
    loadMock.mockImplementation((...args: unknown[]) => {
      const id = args[0] as string;
      if (loaded.has(id)) {
        return Promise.reject(new Error('already loaded/loading'));
      }
      loaded.add(id);
      return Promise.resolve();
    });
    destroyMock.mockImplementation((id: string) => {
      loaded.delete(id);
      return Promise.resolve();
    });

    const first = await EzoicInterstitialAd.load('123');
    first.destroy();
    const second = await EzoicInterstitialAd.load('123');
    expect(second.adUnitIdentifier).toBe('123');
    second.destroy();
  });

  it('swallows a native destroy rejection', async () => {
    destroyMock.mockImplementationOnce(() => Promise.reject(new Error('gone')));
    const ad = await EzoicInterstitialAd.load('123');
    expect(() => ad.destroy()).not.toThrow();
    await Promise.resolve();
  });

  it('skips the native call once the ad was shown', async () => {
    const ad = await EzoicInterstitialAd.load('123');
    await ad.show();
    ad.destroy();
    expect(destroyMock).not.toHaveBeenCalled();
  });

  it('skips the native call after a terminal event', async () => {
    for (const type of ['dismissed', 'failedToShow']) {
      const ad = await EzoicInterstitialAd.load('123');
      emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '123', type });
      ad.destroy();
    }
    expect(destroyMock).not.toHaveBeenCalled();
  });

  it('does not release native state when the load itself failed', async () => {
    loadMock.mockImplementationOnce(() =>
      Promise.reject(new Error('already loaded/loading'))
    );
    await expect(EzoicInterstitialAd.load('123')).rejects.toThrow('already');
    expect(destroyMock).not.toHaveBeenCalled();
  });
});

describe('EzoicInterstitialAd ad unit id canonical form (R2, R4)', () => {
  it('loads "012345" as "12345" and receives iOS events reported as "12345"', async () => {
    const ad = await EzoicInterstitialAd.load('012345');
    expect(loadMock).toHaveBeenCalledWith('12345');
    expect(ad.adUnitIdentifier).toBe('12345');
    const onDismissed = jest.fn();
    ad.setListeners({ onDismissed });

    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '12345', type: 'dismissed' });
    expect(onDismissed).toHaveBeenCalledTimes(1);
  });

  it('accepts a number', async () => {
    const ad = await EzoicInterstitialAd.load(12345);
    expect(loadMock).toHaveBeenCalledWith('12345');
    ad.destroy();
  });

  it('onFailedToShow defaults a missing code to 0', async () => {
    const ad = await EzoicInterstitialAd.load('7');
    const onFailedToShow =
      jest.fn<(e: { message: string; code: number }) => void>();
    ad.setListeners({ onFailedToShow });
    emit(INTERSTITIAL_EVENT, { adUnitIdentifier: '7', type: 'failedToShow' });
    expect(onFailedToShow).toHaveBeenCalledWith({ message: '', code: 0 });
  });
});
