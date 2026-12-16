import { exec as ksuExec, toast as ksuToast } from 'kernelsu';
import { isManagerWebView } from './monet';
import type { HwuiMode, ReMode, SkiaVkStatus } from './types';

const CTL_PATH = '/data/adb/modules/skia_vulkan/scripts/skiavk-ctl.sh';
const STATUS_CACHE_KEY = 'skiavk_status_cache';
const LOGS_CACHE_KEY = 'skiavk_logs_cache';

const PREVIEW_STATUS: SkiaVkStatus = {
  version: 'v4.0.1',
  versionCode: 401,
  manager: 'KernelSU',
  deviceModel: 'SM-S911B',
  soc: 'kalama',
  sdk: '37',
  androidRelease: '17',
  driverPath: '/vendor/lib64/hw/vulkan.adreno.so',
  driverName: 'vulkan.adreno.so',
  roHardwareVulkan: 'adreno',
  roHwuiUseVulkan: 'unset',
  liveHwui: 'skiavk',
  liveRenderEngine: 'default',
  isGraphiteNative: false,
  cfgHwuiMode: 'skiavk',
  cfgReMode: 'off',
  cfgSfBackpressure: 1,
  appliedOnBoot: true,
  appliedHwui: 'skiavk',
  appliedRe: 'off',
  appliedBp: 1,
  needsReboot: false,
  guardStatus: 'normal',
  guardTripped: false,
  moduleDisabled: false,
  bootCounter: 0,
  lastCrashSummary: 'none',
};

let previewState: SkiaVkStatus = { ...PREVIEW_STATUS };
let previewLogs = [
  '[4s][skia_vulkan][INFO]: early boot: post-fs-data.sh started (hwui=skiavk, re=off).',
  '[4s][skia_vulkan][INFO]: early boot: properties injected (counter=0/3).',
  '[29s][skia_vulkan][INFO]: late boot: boot completed, guard disarmed (hwui=skiavk, re=off).',
].join('\n');

let pendingCfg: { hwui: HwuiMode; re: ReMode; bp: 0 | 1 } | null = null;
let cfgQueueRunning = false;
let cfgSaveTimer = 0;

export function getCachedBootState(): { status: SkiaVkStatus | null; logs: string } {
  try {
    const rawStatus = localStorage.getItem(STATUS_CACHE_KEY);
    const rawLogs = localStorage.getItem(LOGS_CACHE_KEY) || '';
    return {
      status: rawStatus ? (JSON.parse(rawStatus) as SkiaVkStatus) : null,
      logs: rawLogs,
    };
  } catch {
    return { status: null, logs: '' };
  }
}

export function saveStatusCache(status: SkiaVkStatus): void {
  try {
    localStorage.setItem(STATUS_CACHE_KEY, JSON.stringify(status));
  } catch {
    // Ignore storage error
  }
}

function saveLogsCache(logs: string): void {
  try {
    localStorage.setItem(LOGS_CACHE_KEY, logs);
  } catch {
    // Ignore storage error
  }
}

async function runCtl(args: string): Promise<string> {
  const { errno, stdout, stderr } = await ksuExec(`sh "${CTL_PATH}" ${args}`);
  if (errno !== 0) {
    throw new Error((stderr || stdout || `exit ${errno}`).trim());
  }
  return stdout.trim();
}

export function showToast(message: string): void {
  if (!isManagerWebView()) return;
  try {
    ksuToast(message);
  } catch {
    // No-op if toast bridge unavailable
  }
}

export async function fetchStatus(): Promise<{ status: SkiaVkStatus; preview: boolean }> {
  if (!isManagerWebView()) {
    return { status: { ...previewState }, preview: true };
  }
  const raw = await runCtl('status');
  const parsed = JSON.parse(raw) as SkiaVkStatus;
  saveStatusCache(parsed);
  return { status: parsed, preview: false };
}

export function computeNeedsReboot(
  s: SkiaVkStatus,
  hwui: HwuiMode,
  re: ReMode,
  bp: 0 | 1,
): boolean {
  if (s.appliedOnBoot) {
    if (hwui !== s.appliedHwui || re !== s.appliedRe) return true;
    if (re !== 'off' && bp !== s.appliedBp) return true;
    if ((hwui === 'skiavk' || hwui === 'skiagl') && s.liveHwui !== hwui) return true;
    return false;
  }
  const reMismatch =
    re === 'off'
      ? s.liveRenderEngine === 'skiavkthreaded' || s.liveRenderEngine === 'skiavk'
      : re !== s.liveRenderEngine;
  const hwuiMismatch =
    hwui === 'default'
      ? s.liveHwui !== 'default' && s.liveHwui !== ''
      : hwui !== s.liveHwui;
  return hwuiMismatch || reMismatch;
}

export async function updateConfig(
  hwui: HwuiMode,
  re: ReMode,
  backpressure: 0 | 1,
): Promise<{ cfgHwuiMode: HwuiMode; cfgReMode: ReMode; cfgSfBackpressure: 0 | 1 }> {
  if (!isManagerWebView()) {
    previewState = {
      ...previewState,
      cfgHwuiMode: hwui,
      cfgReMode: re,
      cfgSfBackpressure: backpressure,
      needsReboot: computeNeedsReboot(previewState, hwui, re, backpressure),
    };
    return { cfgHwuiMode: hwui, cfgReMode: re, cfgSfBackpressure: backpressure };
  }
  const raw = await runCtl(`set-config "${hwui}" "${re}" "${backpressure}"`);
  const parsed = JSON.parse(raw) as {
    ok?: boolean;
    error?: string;
    cfgHwuiMode?: HwuiMode;
    cfgReMode?: ReMode;
    cfgSfBackpressure?: 0 | 1;
  };
  if (parsed.ok === false) throw new Error(parsed.error || 'Config save failed');
  return {
    cfgHwuiMode: parsed.cfgHwuiMode ?? hwui,
    cfgReMode: parsed.cfgReMode ?? re,
    cfgSfBackpressure: parsed.cfgSfBackpressure ?? backpressure,
  };
}

export function enqueueConfigSave(
  hwui: HwuiMode,
  re: ReMode,
  bp: 0 | 1,
  onSynced: (saved: { cfgHwuiMode: HwuiMode; cfgReMode: ReMode; cfgSfBackpressure: 0 | 1 }) => void,
  onError: (err: unknown) => void,
): void {
  pendingCfg = { hwui, re, bp };
  if (cfgQueueRunning) return;
  window.clearTimeout(cfgSaveTimer);
  cfgSaveTimer = window.setTimeout(() => {
    cfgSaveTimer = 0;
    if (cfgQueueRunning || !pendingCfg) return;
    cfgQueueRunning = true;

    void (async () => {
      try {
        while (pendingCfg) {
          const next = pendingCfg;
          pendingCfg = null;
          const synced = await updateConfig(next.hwui, next.re, next.bp);
          if (!pendingCfg) onSynced(synced);
        }
      } catch (err) {
        onError(err);
      } finally {
        cfgQueueRunning = false;
      }
    })();
  }, 340);
}

export async function purgeShaderCache(): Promise<number> {
  if (!isManagerWebView()) return 14;
  const raw = await runCtl('purge-cache');
  const parsed = JSON.parse(raw) as { ok: boolean; purged?: number; error?: string };
  if (!parsed.ok) throw new Error(parsed.error || 'Cache purge failed');
  return parsed.purged ?? 0;
}

export async function resetBootloopGuard(): Promise<SkiaVkStatus> {
  if (!isManagerWebView()) {
    previewState = {
      ...previewState,
      guardTripped: false,
      moduleDisabled: false,
      guardStatus: 'normal',
      bootCounter: 0,
      lastCrashSummary: 'none',
    };
    return { ...previewState };
  }
  const raw = await runCtl('reset-guard');
  const parsed = JSON.parse(raw) as SkiaVkStatus;
  saveStatusCache(parsed);
  return parsed;
}

export async function fetchLogs(): Promise<string> {
  if (!isManagerWebView()) return previewLogs;
  const out = await runCtl('logs');
  saveLogsCache(out);
  return out;
}

export async function clearLogs(): Promise<void> {
  if (!isManagerWebView()) {
    previewLogs = '[0s][skia_vulkan][INFO]: runtime log cleared by user.';
    return;
  }
  await runCtl('clear-logs');
}

export async function triggerReboot(): Promise<void> {
  if (!isManagerWebView()) {
    showToast('Preview mode: reboot skipped');
    return;
  }
  await runCtl('reboot');
}

export async function fetchMonetSeed(): Promise<{ seed: string; style: string }> {
  if (!isManagerWebView()) {
    return { seed: '', style: 'TONAL_SPOT' };
  }
  const raw = await runCtl('monet');
  return JSON.parse(raw) as { seed: string; style: string };
}
