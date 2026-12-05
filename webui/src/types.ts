export type HwuiMode = 'skiavk' | 'skiagl' | 'default';
export type ReMode = 'off' | 'skiavkthreaded' | 'skiavk';
export type PageId = 'home' | 'pipeline' | 'logs';
export type ThemeMode = 'auto' | 'dark' | 'light';
export type UiLifecycleState = 'idle' | 'loading' | 'empty' | 'error' | 'degraded';

export interface SkiaVkStatus {
  version: string;
  versionCode: number;
  manager: string;
  deviceModel: string;
  soc: string;
  sdk: string;
  androidRelease: string;
  driverPath: string;
  driverName: string;
  roHardwareVulkan: string;
  roHwuiUseVulkan: string;
  liveHwui: string;
  liveRenderEngine: string;
  isGraphiteNative: boolean;
  cfgHwuiMode: HwuiMode;
  cfgReMode: ReMode;
  cfgSfBackpressure: 0 | 1;
  appliedOnBoot?: boolean;
  appliedHwui?: string;
  appliedRe?: string;
  appliedBp?: 0 | 1;
  needsReboot: boolean;
  guardStatus: string;
  guardTripped: boolean;
  moduleDisabled: boolean;
  bootCounter: number;
  lastCrashSummary: string;
}

export interface AppState {
  lifecycle: UiLifecycleState;
  activePage: PageId;
  themeMode: ThemeMode;
  isRefreshing: boolean;
  status: SkiaVkStatus | null;
  logs: string;
  bannerMessage: string | null;
  bannerTone: 'info' | 'warn' | 'error';
  errorDetail: string | null;
  isPreviewMode: boolean;
}
