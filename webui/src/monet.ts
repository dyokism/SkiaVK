import { applyPaletteVars, buildPalettes, clearPaletteVars } from './palette';
import type { ThemeMode } from './types';

declare global {
  interface Window {
    ksu?: {
      exec: (cmd: string, options: string, callback: string) => void;
      toast?: (msg: string) => void;
      fullScreen?: (enable: boolean) => void;
    };
    apatch?: Window['ksu'];
    [key: string]: unknown;
  }
}

const THEME_STORAGE_KEY = 'skiavk_theme_mode';
const PALETTE_LIGHT_KEY = 'skiavk_palette_light';
const PALETTE_DARK_KEY = 'skiavk_palette_dark';
const PALETTE_SEED_KEY = 'skiavk_palette_seed';
const FALLBACK_SEED = '#1157CE';

export function isManagerWebView(): boolean {
  if (typeof window === 'undefined') return false;
  if (window.apatch && !window.ksu) {
    window.ksu = window.apatch;
  }
  return (
    typeof window.ksu !== 'undefined' ||
    window.location.hostname === 'mui.kernelsu.org'
  );
}

export function getSavedThemeMode(): ThemeMode {
  try {
    const raw = localStorage.getItem(THEME_STORAGE_KEY);
    if (raw === 'dark' || raw === 'light' || raw === 'auto') return raw;
  } catch {
    // Ignore storage restriction
  }
  return 'auto';
}

function readCachedPalettes(): { light: Record<string, string>; dark: Record<string, string> } | null {
  try {
    const lightRaw = localStorage.getItem(PALETTE_LIGHT_KEY);
    const darkRaw = localStorage.getItem(PALETTE_DARK_KEY);
    if (!lightRaw || !darkRaw) return null;
    return {
      light: JSON.parse(lightRaw) as Record<string, string>,
      dark: JSON.parse(darkRaw) as Record<string, string>,
    };
  } catch {
    return null;
  }
}

function syncMonetStylesheet(enable: boolean): void {
  const existing = document.getElementById('ksu-monet-css') as HTMLLinkElement | null;
  if (!enable) {
    existing?.remove();
    return;
  }
  if (!existing) {
    const link = document.createElement('link');
    link.id = 'ksu-monet-css';
    link.rel = 'stylesheet';
    link.type = 'text/css';
    link.href = '/internal/colors.css';
    document.head.appendChild(link);
  }
}

export function applyTheme(mode: ThemeMode): void {
  try {
    localStorage.setItem(THEME_STORAGE_KEY, mode);
  } catch {
    // Ignore storage restriction
  }

  const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
  const sysTheme = prefersDark ? 'dark' : 'light';
  const resolved = mode === 'auto' ? sysTheme : mode;

  document.documentElement.dataset.themeMode = mode;
  document.documentElement.dataset.themeResolved = resolved;
  document.documentElement.style.colorScheme = resolved;

  const cached = readCachedPalettes();
  if (cached) {
    syncMonetStylesheet(false);
    applyPaletteVars(cached[resolved]);
    return;
  }

  if (isManagerWebView() && resolved === sysTheme) {
    clearPaletteVars();
    syncMonetStylesheet(true);
    return;
  }

  syncMonetStylesheet(false);
  const fallback = buildPalettes(FALLBACK_SEED, 'TONAL_SPOT');
  applyPaletteVars(fallback[resolved]);
}

export async function syncDevicePalette(
  fetchSeed: () => Promise<{ seed: string; style: string }>,
): Promise<void> {
  let targetSeed = FALLBACK_SEED;
  let targetStyle = 'TONAL_SPOT';
  let cacheTag = 'preview';

  if (isManagerWebView()) {
    try {
      const res = await fetchSeed();
      if (!res.seed) return;
      targetSeed = `#${res.seed}`;
      targetStyle = res.style || 'TONAL_SPOT';
      cacheTag = `${res.seed}:${targetStyle}`;
    } catch {
      return;
    }
  }

  try {
    if (localStorage.getItem(PALETTE_SEED_KEY) === cacheTag && readCachedPalettes()) {
      return;
    }
    const palettes = buildPalettes(targetSeed, targetStyle);
    localStorage.setItem(PALETTE_LIGHT_KEY, JSON.stringify(palettes.light));
    localStorage.setItem(PALETTE_DARK_KEY, JSON.stringify(palettes.dark));
    localStorage.setItem(PALETTE_SEED_KEY, cacheTag);
    applyTheme(getSavedThemeMode());
  } catch {
    // Ignore storage errors
  }
}

export function initMonetBridge(onSystemThemeChange?: () => void): boolean {
  const inManager = isManagerWebView();
  if (inManager && !document.getElementById('ksu-insets-css')) {
    const insets = document.createElement('link');
    insets.id = 'ksu-insets-css';
    insets.rel = 'stylesheet';
    insets.type = 'text/css';
    insets.href = '/internal/insets.css';
    document.head.appendChild(insets);
  }

  applyTheme(getSavedThemeMode());

  window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => {
    if (getSavedThemeMode() === 'auto') {
      applyTheme('auto');
      onSystemThemeChange?.();
    }
  });

  return inManager;
}
