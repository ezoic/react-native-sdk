import { describe, expect, it, jest, beforeEach } from '@jest/globals';

// Persist collapsed state across re-invocations of the function component so
// we can fire `onSizeChange` and inspect the next render without a renderer.
const mockCollapse = { value: false as unknown, inited: false };

jest.mock('react', () => {
  const actual = jest.requireActual('react') as typeof import('react');
  return {
    ...actual,
    useState: (init: unknown) => {
      if (!mockCollapse.inited) {
        mockCollapse.value = init;
        mockCollapse.inited = true;
      }
      return [
        mockCollapse.value,
        (next: unknown) => {
          mockCollapse.value =
            typeof next === 'function'
              ? (next as (mockPrev: unknown) => unknown)(mockCollapse.value)
              : next;
        },
      ];
    },
  };
});

// The Fabric component has no renderer in the node test env, so mock
// react-native: `codegenNativeComponent` returns the component name (a stable
// element type), and the TurboModule / event-emitter machinery imported
// transitively by `../index` is stubbed so the module can load.
jest.mock('react-native', () => ({
  __esModule: true,
  codegenNativeComponent: (name: string) => name,
  TurboModuleRegistry: {
    getEnforcing: () => ({}),
  },
  NativeEventEmitter: class {
    addListener() {
      return { remove: () => {} };
    }
  },
}));

import { EzoicBannerView } from '../index';

beforeEach(() => {
  mockCollapse.value = false;
  mockCollapse.inited = false;
});

describe('EzoicBannerView defaults', () => {
  it('passes collapseOnNoFill true to the native component by default', () => {
    const el = EzoicBannerView({ adUnitIdentifier: '1' });
    expect(el.props.collapseOnNoFill).toBe(true);
  });

  it('forwards collapseOnNoFill={false} to the native component', () => {
    const el = EzoicBannerView({
      adUnitIdentifier: '1',
      collapseOnNoFill: false,
    });
    expect(el.props.collapseOnNoFill).toBe(false);
  });
});

describe('EzoicBannerView refresh settings', () => {
  it('never forwards the deprecated refresh props (Ezoic decides)', () => {
    for (const props of [
      {},
      { refreshIntervalSeconds: null, refreshMaxCount: null },
      { refreshIntervalSeconds: 0, refreshMaxCount: 0 },
      { refreshIntervalSeconds: 45, refreshMaxCount: 5 },
    ]) {
      const el = EzoicBannerView({ adUnitIdentifier: '1', ...props });
      expect(el.props.refreshIntervalSeconds).toBeUndefined();
      expect(el.props.refreshMaxCount).toBeUndefined();
    }
  });
});

describe('EzoicBannerView onSizeChange', () => {
  it('unwraps nativeEvent and forwards the payload', () => {
    const onSizeChange = jest.fn();
    const el = EzoicBannerView({ adUnitIdentifier: '1', onSizeChange });
    el.props.onSizeChange({ nativeEvent: { width: 300, height: 250 } });
    expect(onSizeChange).toHaveBeenCalledWith({ width: 300, height: 250 });
  });
});

describe('EzoicBannerView collapse style', () => {
  it('sets style height 0 after a {height: 0} size event and restores after a non-zero size', () => {
    const style = { width: 300, height: 250 };
    const onSizeChange = jest.fn();
    let el = EzoicBannerView({ adUnitIdentifier: '1', style, onSizeChange });
    expect(el.props.style).toEqual(style);

    el.props.onSizeChange({ nativeEvent: { width: 0, height: 0 } });
    expect(onSizeChange).toHaveBeenCalledWith({ width: 0, height: 0 });
    el = EzoicBannerView({ adUnitIdentifier: '1', style, onSizeChange });
    expect(el.props.style).toEqual([style, { height: 0 }]);

    el.props.onSizeChange({ nativeEvent: { width: 300, height: 250 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', style, onSizeChange });
    expect(el.props.style).toEqual(style);
  });

  it('does not collapse style when collapseOnNoFill={false}', () => {
    const style = { width: 300, height: 250 };
    let el = EzoicBannerView({
      adUnitIdentifier: '1',
      style,
      collapseOnNoFill: false,
    });
    el.props.onSizeChange({ nativeEvent: { width: 0, height: 0 } });
    el = EzoicBannerView({
      adUnitIdentifier: '1',
      style,
      collapseOnNoFill: false,
    });
    expect(el.props.style).toEqual(style);
    expect(el.props.collapseOnNoFill).toBe(false);
  });
});

describe('EzoicBannerView height without a style height (R1)', () => {
  it('starts at the size prop height, then takes the reported height', () => {
    const style = { width: 300 };
    let el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250', style });
    expect(el.props.style).toEqual([style, { height: 250 }]);

    el.props.onSizeChange({ nativeEvent: { width: 320, height: 100 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250', style });
    expect(el.props.style).toEqual([style, { height: 100 }]);
  });

  it('starts at 50 without a size prop or style', () => {
    const el = EzoicBannerView({ adUnitIdentifier: '1' });
    expect(el.props.style).toEqual([undefined, { height: 50 }]);
  });

  it('collapses to 0 and comes back at the last reported height', () => {
    let el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250' });
    el.props.onSizeChange({ nativeEvent: { width: 300, height: 250 } });
    el.props.onSizeChange({ nativeEvent: { width: 0, height: 0 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250' });
    expect(el.props.style).toEqual([undefined, { height: 0 }]);

    el.props.onSizeChange({ nativeEvent: { width: 320, height: 50 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250' });
    expect(el.props.style).toEqual([undefined, { height: 50 }]);
  });

  it('keeps the reported height when collapseOnNoFill is off', () => {
    let el = EzoicBannerView({
      adUnitIdentifier: '1',
      size: '300x250',
      collapseOnNoFill: false,
    });
    el.props.onSizeChange({ nativeEvent: { width: 0, height: 0 } });
    el = EzoicBannerView({
      adUnitIdentifier: '1',
      size: '300x250',
      collapseOnNoFill: false,
    });
    expect(el.props.style).toEqual([undefined, { height: 250 }]);
  });

  it('never overrides a height the host style sets', () => {
    const style = [{ width: 300 }, { height: 120 }];
    let el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250', style });
    expect(el.props.style).toBe(style);
    el.props.onSizeChange({ nativeEvent: { width: 300, height: 250 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250', style });
    expect(el.props.style).toBe(style);
  });

  it('a new size or ad unit starts over (not collapsed, new initial height)', () => {
    let el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250' });
    el.props.onSizeChange({ nativeEvent: { width: 0, height: 0 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '320x50' });
    expect(el.props.style).toEqual([undefined, { height: 50 }]);

    el.props.onSizeChange({ nativeEvent: { width: 320, height: 50 } });
    el = EzoicBannerView({ adUnitIdentifier: '2', size: '300x250' });
    expect(el.props.style).toEqual([undefined, { height: 250 }]);
  });
});

describe('EzoicBannerView adUnitIdentifier (R2, R4)', () => {
  it('accepts a number and sends the canonical string', () => {
    expect(
      EzoicBannerView({ adUnitIdentifier: 12345 }).props.adUnitIdentifier
    ).toBe('12345');
    expect(
      EzoicBannerView({ adUnitIdentifier: '012345' }).props.adUnitIdentifier
    ).toBe('12345');
  });
});

describe('EzoicBannerView loadInProgress (3007)', () => {
  it('a 3007 report is no event: no onError, no collapse; the running load still lands', () => {
    const onError = jest.fn();
    let el = EzoicBannerView({
      adUnitIdentifier: '1',
      size: '300x250',
      onError,
    });
    el.props.onError({ nativeEvent: { message: 'busy', code: 3007 } });
    expect(onError).not.toHaveBeenCalled();
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250', onError });
    expect(el.props.style).toEqual([undefined, { height: 250 }]);

    el.props.onSizeChange({ nativeEvent: { width: 320, height: 100 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250', onError });
    expect(el.props.style).toEqual([undefined, { height: 100 }]);

    el.props.onError({ nativeEvent: { message: 'no fill', code: 1 } });
    expect(onError).toHaveBeenCalledWith({ message: 'no fill', code: 1 });
  });
});

describe('EzoicBannerView loading options', () => {
  it('defaults to the native defaults and forwards an opt-out', () => {
    let el = EzoicBannerView({ adUnitIdentifier: '1' });
    expect(el.props.lazyLoadEnabled).toBe(true);
    expect(el.props.automaticSizesEnabled).toBe(true);

    el = EzoicBannerView({
      adUnitIdentifier: '1',
      lazyLoadEnabled: false,
      automaticSizesEnabled: false,
    });
    expect(el.props.lazyLoadEnabled).toBe(false);
    expect(el.props.automaticSizesEnabled).toBe(false);
  });

  it('tells native the height is not a limit only while it follows the ad', () => {
    let el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250' });
    el.props.onSizeChange({ nativeEvent: { width: 300, height: 50 } });
    el = EzoicBannerView({ adUnitIdentifier: '1', size: '300x250' });
    expect(el.props.style).toEqual([undefined, { height: 50 }]);
    expect(el.props.autoHeight).toBe(true);

    el = EzoicBannerView({ adUnitIdentifier: '1', style: { height: 100 } });
    expect(el.props.autoHeight).toBe(false);
  });
});
