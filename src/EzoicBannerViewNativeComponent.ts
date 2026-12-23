import { codegenNativeComponent } from 'react-native';
import type { CodegenTypes, HostComponent, ViewProps } from 'react-native';

type LoadEvent = Readonly<{}>;
type ErrorEvent = Readonly<{ message: string; code: CodegenTypes.Int32 }>;
type SizeChangeEvent = Readonly<{
  width: CodegenTypes.Double;
  height: CodegenTypes.Double;
}>;

export interface NativeProps extends ViewProps {
  adUnitIdentifier: string;
  size?: string;
  // Collapse the native view when a load fails and no ad is displayed.
  collapseOnNoFill?: CodegenTypes.WithDefault<boolean, true>;
  // Wait until the banner is on screen or close to it before loading.
  lazyLoadEnabled?: CodegenTypes.WithDefault<boolean, true>;
  // Let smaller standard sizes that fit compete for a single or default size.
  automaticSizesEnabled?: CodegenTypes.WithDefault<boolean, true>;
  // Internal: the view's height follows the creative (no `height` in `style`),
  // so the native SDK must not take it as a limit on ad sizes.
  autoHeight?: CodegenTypes.WithDefault<boolean, false>;
  // Deprecated and ignored by the native view (Ezoic sets banner refresh).
  // Kept so the generated native props do not change.
  refreshIntervalSeconds?: CodegenTypes.WithDefault<CodegenTypes.Int32, -1>;
  refreshMaxCount?: CodegenTypes.WithDefault<CodegenTypes.Int32, -1>;
  onLoad?: CodegenTypes.BubblingEventHandler<LoadEvent> | null;
  onError?: CodegenTypes.BubblingEventHandler<ErrorEvent> | null;
  // Displayed ad size changed (dp/pt): the creative size after a successful
  // load, or 0x0 when the native view collapses on a terminal no-fill.
  onSizeChange?: CodegenTypes.DirectEventHandler<SizeChangeEvent> | null;
  onImpression?: CodegenTypes.BubblingEventHandler<LoadEvent> | null;
  // `onClick` is reserved by core ViewProps (a gesture handler), so the native
  // banner-click event is exposed as `onAdClick`. The public `EzoicBannerView`
  // component maps the user-facing `onClick` prop onto this.
  onAdClick?: CodegenTypes.BubblingEventHandler<LoadEvent> | null;
  onOpen?: CodegenTypes.BubblingEventHandler<LoadEvent> | null;
  onClose?: CodegenTypes.BubblingEventHandler<LoadEvent> | null;
}

export default codegenNativeComponent<NativeProps>(
  'EzoicBannerView'
) as HostComponent<NativeProps>;
