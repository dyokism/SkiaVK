import {
  argbFromHex,
  type DynamicScheme,
  Hct,
  hexFromArgb,
  MaterialDynamicColors,
  SchemeContent,
  SchemeExpressive,
  SchemeFidelity,
  SchemeFruitSalad,
  SchemeMonochrome,
  SchemeNeutral,
  SchemeRainbow,
  SchemeTonalSpot,
  SchemeVibrant,
} from '@material/material-color-utilities';

const mdc = new MaterialDynamicColors();

type SchemeCtor = new (hct: Hct, isDark: boolean, contrastLevel: number) => DynamicScheme;

const STYLE_MAP: Record<string, SchemeCtor> = {
  TONAL_SPOT: SchemeTonalSpot,
  VIBRANT: SchemeVibrant,
  EXPRESSIVE: SchemeExpressive,
  SPRITZ: SchemeNeutral,
  RAINBOW: SchemeRainbow,
  FRUIT_SALAD: SchemeFruitSalad,
  MONOCHROMATIC: SchemeMonochrome,
  CONTENT: SchemeContent,
  FIDELITY: SchemeFidelity,
};

function extractSchemeVars(scheme: DynamicScheme): Record<string, string> {
  return {
    '--md-sys-color-primary': hexFromArgb(mdc.primary().getArgb(scheme)),
    '--md-sys-color-on-primary': hexFromArgb(mdc.onPrimary().getArgb(scheme)),
    '--md-sys-color-primary-container': hexFromArgb(mdc.primaryContainer().getArgb(scheme)),
    '--md-sys-color-on-primary-container': hexFromArgb(mdc.onPrimaryContainer().getArgb(scheme)),
    '--md-sys-color-secondary-container': hexFromArgb(mdc.secondaryContainer().getArgb(scheme)),
    '--md-sys-color-on-secondary-container': hexFromArgb(mdc.onSecondaryContainer().getArgb(scheme)),
    '--md-sys-color-surface': hexFromArgb(mdc.surface().getArgb(scheme)),
    '--md-sys-color-surface-container-low': hexFromArgb(mdc.surfaceContainerLow().getArgb(scheme)),
    '--md-sys-color-surface-container': hexFromArgb(mdc.surfaceContainer().getArgb(scheme)),
    '--md-sys-color-surface-container-high': hexFromArgb(mdc.surfaceContainerHigh().getArgb(scheme)),
    '--md-sys-color-surface-container-highest': hexFromArgb(mdc.surfaceContainerHighest().getArgb(scheme)),
    '--md-sys-color-on-surface': hexFromArgb(mdc.onSurface().getArgb(scheme)),
    '--md-sys-color-on-surface-variant': hexFromArgb(mdc.onSurfaceVariant().getArgb(scheme)),
    '--md-sys-color-outline': hexFromArgb(mdc.outline().getArgb(scheme)),
    '--md-sys-color-outline-variant': hexFromArgb(mdc.outlineVariant().getArgb(scheme)),
    '--md-sys-color-error': hexFromArgb(mdc.error().getArgb(scheme)),
    '--md-sys-color-error-container': hexFromArgb(mdc.errorContainer().getArgb(scheme)),
    '--md-sys-color-on-error-container': hexFromArgb(mdc.onErrorContainer().getArgb(scheme)),
  };
}

export const PALETTE_VAR_KEYS = Object.keys(
  extractSchemeVars(new SchemeTonalSpot(Hct.fromInt(argbFromHex('#1157CE')), true, 0)),
);

export function buildPalettes(
  seedHex: string,
  style: string,
): { light: Record<string, string>; dark: Record<string, string> } {
  const normalized = seedHex.startsWith('#') ? seedHex : `#${seedHex}`;
  const hct = Hct.fromInt(argbFromHex(normalized));
  const Ctor = STYLE_MAP[style] || SchemeTonalSpot;
  return {
    light: extractSchemeVars(new Ctor(hct, false, 0)),
    dark: extractSchemeVars(new Ctor(hct, true, 0)),
  };
}

export function applyPaletteVars(vars: Record<string, string>): void {
  const style = document.documentElement.style;
  for (const [k, v] of Object.entries(vars)) {
    style.setProperty(k, v);
  }
}

export function clearPaletteVars(): void {
  const style = document.documentElement.style;
  for (const k of PALETTE_VAR_KEYS) {
    style.removeProperty(k);
  }
}
