import { icon } from './icons';
import type { AppState, HwuiMode, ReMode, ThemeMode } from './types';

const HWUI_IDX: Record<HwuiMode, number> = { skiavk: 0, skiagl: 1, default: 2 };
const RE_IDX: Record<ReMode, number> = { off: 0, skiavkthreaded: 1, skiavk: 2 };

export function mountApp(root: HTMLElement): void {
  root.innerHTML = `
    <header class="app-top-bar" id="top-bar">
      <div class="app-top-bar-inner">
        <h1>SkiaVK</h1>
        <div class="top-actions">
          <span class="version-pill" id="header-badge">v4.0.1</span>
          <md-icon-button id="theme-btn" aria-label="Switch theme">${icon('themeAuto', 20)}</md-icon-button>
          <md-icon-button id="refresh-btn" aria-label="Refresh telemetry">${icon('refresh', 20)}</md-icon-button>
        </div>
      </div>
    </header>

    <div class="banner-wrap" id="banner-wrap" hidden>
      <div class="banner" id="status-banner" data-tone="info" role="status">
        <span id="banner-text"></span>
      </div>
    </div>

    <div class="pages-viewport" id="pages-viewport">
      <div id="pages">
        <section class="page-pane" id="page-home" aria-label="Home">
          <article class="md-card hero-card">
            <h2 id="hero-title">Vulkan 2D pipeline active</h2>
            <p class="muted" id="hero-summary">Loading graphics pipeline telemetry...</p>
            <div class="hero-actions">
              <button class="btn btn-primary" id="hero-primary-btn" data-action="purge">
                <md-ripple></md-ripple>
                <span id="hero-primary-icon">${icon('sweep', 18)}</span>
                <span id="hero-primary-label">Purge shader cache</span>
              </button>
              <button class="btn btn-tonal" data-action="go-pipeline">
                <md-ripple></md-ripple>
                <span>${icon('tune', 18)}</span>
                <span>Configure</span>
              </button>
            </div>
          </article>

          <article class="md-card">
            <div class="card-header">
              <h2>Graphics telemetry</h2>
              <span class="version-pill" id="device-pill">Android</span>
            </div>
            <div class="telemetry-grid">
              <div class="tile"><span class="tile-label">Live HWUI</span><span class="tile-value" id="t-hwui">-</span></div>
              <div class="tile"><span class="tile-label">Live RenderEngine</span><span class="tile-value" id="t-re">-</span></div>
              <div class="tile"><span class="tile-label">Vulkan HAL</span><span class="tile-value" id="t-driver">-</span></div>
              <div class="tile"><span class="tile-label">Platform</span><span class="tile-value" id="t-platform">-</span></div>
              <div class="tile"><span class="tile-label">Root Manager</span><span class="tile-value" id="t-manager">-</span></div>
              <div class="tile"><span class="tile-label">Bootloop Guard</span><span class="tile-value" id="t-guard">-</span></div>
            </div>
            <div class="switch-row">
              <div>
                <h3>Crash buffer watchdog</h3>
                <p class="muted" id="crash-summary">No GPU faults logged</p>
              </div>
              <button class="btn btn-tonal" data-action="reset-guard">
                <md-ripple></md-ripple>
                <span>${icon('shield', 18)}</span>
                <span>Reset</span>
              </button>
            </div>
          </article>
        </section>

        <section class="page-pane page--suppressed" id="page-pipeline" aria-label="Pipeline">
          <article class="md-card">
            <h2>Rendering pipeline</h2>
            <div class="control-group">
              <h3>Application HWUI</h3>
              <p class="muted">Selects the 2D Skia backend injected into debug.hwui.renderer at early boot.</p>
              <div class="segmented" id="hwui-seg" role="group" aria-label="HWUI renderer mode" style="--seg-idx:0;">
                <span class="seg-indicator" aria-hidden="true"></span>
                <button class="seg-btn" data-hwui="skiavk" aria-pressed="true"><md-ripple></md-ripple>SkiaVK</button>
                <button class="seg-btn" data-hwui="skiagl" aria-pressed="false"><md-ripple></md-ripple>SkiaGL</button>
                <button class="seg-btn" data-hwui="default" aria-pressed="false"><md-ripple></md-ripple>Default</button>
              </div>
            </div>

            <div class="control-group">
              <h3>SurfaceFlinger RenderEngine</h3>
              <p class="muted" id="re-note">Vulkan RenderEngine composition depends on vendor fence handling and may flicker on some drivers.</p>
              <div class="segmented" id="re-seg" role="group" aria-label="RenderEngine backend mode" style="--seg-idx:0;">
                <span class="seg-indicator" aria-hidden="true"></span>
                <button class="seg-btn" data-re="off" aria-pressed="true"><md-ripple></md-ripple>Default</button>
                <button class="seg-btn" data-re="skiavkthreaded" aria-pressed="false"><md-ripple></md-ripple>Threaded</button>
                <button class="seg-btn" data-re="skiavk" aria-pressed="false"><md-ripple></md-ripple>Single</button>
              </div>
            </div>

            <div class="switch-row">
              <div>
                <h3>Fence backpressure sync</h3>
                <p class="muted">Enforces GPU backpressure flags when RenderEngine override is active.</p>
              </div>
              <md-switch icons id="bp-switch" aria-label="Fence backpressure sync"></md-switch>
            </div>
          </article>
        </section>

        <section class="page-pane page--suppressed" id="page-logs" aria-label="Logs">
          <article class="md-card">
            <div class="card-header">
              <h2>Runtime log</h2>
              <div class="hero-actions">
                <button class="btn btn-tonal" data-action="copy-logs"><md-ripple></md-ripple><span>${icon('copy', 18)}</span><span>Copy</span></button>
                <button class="btn btn-tonal" data-action="clear-logs"><md-ripple></md-ripple><span>${icon('delete', 18)}</span><span>Clear</span></button>
              </div>
            </div>
            <pre class="log-box" id="log-box" data-mono="true"><code id="log-code">Loading logs...</code></pre>
          </article>
        </section>
      </div>
    </div>

    <nav class="nav-bar" id="nav-bar" role="navigation" aria-label="Primary navigation">
      <div class="nav-indicator" id="nav-indicator" aria-hidden="true"></div>
      <button class="nav-tab nav-tab--active" data-page="home" aria-current="page">
        <md-ripple></md-ripple>${icon('home', 20)}<span class="nav-label">Home</span>
      </button>
      <button class="nav-tab" data-page="pipeline">
        <md-ripple></md-ripple>${icon('tune', 20)}<span class="nav-label">Pipeline</span>
      </button>
      <button class="nav-tab" data-page="logs">
        <md-ripple></md-ripple>${icon('terminal', 20)}<span class="nav-label">Logs</span>
      </button>
    </nav>

    <md-dialog id="reboot-dialog" aria-labelledby="reboot-title">
      <div slot="headline" id="reboot-title">Reboot device now?</div>
      <div slot="content">Android reads HWUI and RenderEngine properties during early init. Rebooting applies your saved pipeline settings.</div>
      <div slot="actions">
        <button class="btn btn-tonal" data-action="close-reboot"><md-ripple></md-ripple>Cancel</button>
        <button class="btn btn-primary" data-action="confirm-reboot"><md-ripple></md-ripple>Reboot</button>
      </div>
    </md-dialog>
  `;
}

function setText(id: string, text: string): void {
  const el = document.getElementById(id);
  if (el && el.textContent !== text) el.textContent = text;
}

function themeIconName(mode: ThemeMode): 'themeAuto' | 'themeDark' | 'themeLight' {
  if (mode === 'dark') return 'themeDark';
  if (mode === 'light') return 'themeLight';
  return 'themeAuto';
}

let lastThemeIcon = '';
let lastHeroIcon = '';

function setIconIfChanged(el: HTMLElement | null, name: Parameters<typeof icon>[0], size: number, prev: string): string {
  if (!el || prev === name) return prev;
  el.innerHTML = icon(name, size);
  return name;
}

export function patchDom(state: AppState): void {
  const themeBtn = document.getElementById('theme-btn');
  if (themeBtn) {
    lastThemeIcon = setIconIfChanged(themeBtn, themeIconName(state.themeMode), 20, lastThemeIcon);
    themeBtn.setAttribute('aria-label', `Theme: ${state.themeMode}`);
  }

  const refreshBtn = document.getElementById('refresh-btn');
  refreshBtn?.classList.toggle('is-spinning', state.isRefreshing);

  const bannerWrap = document.getElementById('banner-wrap');
  const banner = document.getElementById('status-banner');
  const msg = state.bannerMessage || (state.isPreviewMode ? 'Browser preview mode: showing simulated Galaxy S23 telemetry.' : null);
  if (bannerWrap && banner) {
    bannerWrap.hidden = !msg;
    if (msg) {
      banner.dataset.tone = state.bannerMessage ? state.bannerTone : 'info';
      setText('banner-text', msg);
    }
  }

  setText('log-code', state.logs.trim() || 'No runtime logs recorded yet.');

  const s = state.status;
  if (!s) return;

  setText('header-badge', `${s.version} · ${s.manager}`);
  setText('device-pill', s.deviceModel || 'Android');
  setText('t-hwui', s.liveHwui || 'default');
  setText('t-re', s.liveRenderEngine || 'default');
  setText('t-driver', s.driverName);
  setText('t-platform', `${s.soc} (API ${s.sdk})`);
  setText('t-manager', s.manager);
  setText('t-guard', `${s.guardStatus} (${s.bootCounter}/3)`);
  setText('crash-summary', s.lastCrashSummary === 'none' ? 'No GPU faults logged' : s.lastCrashSummary);

  const heroBtn = document.getElementById('hero-primary-btn');
  const heroIcon = document.getElementById('hero-primary-icon');
  if (s.guardTripped || s.moduleDisabled) {
    setText('hero-title', 'Bootloop guard tripped');
    setText('hero-summary', 'Module injection is paused after repeated incomplete boots. Reset the guard to re-enable.');
    if (heroBtn) { heroBtn.className = 'btn btn-danger'; heroBtn.dataset.action = 'reset-guard'; }
    lastHeroIcon = setIconIfChanged(heroIcon, 'shield', 18, lastHeroIcon);
    setText('hero-primary-label', 'Reset guard');
  } else if (s.needsReboot) {
    setText('hero-title', 'Reboot required to apply');
    setText('hero-summary', `Saved config (${s.cfgHwuiMode}, RE: ${s.cfgReMode}) differs from active boot properties.`);
    if (heroBtn) { heroBtn.className = 'btn btn-primary'; heroBtn.dataset.action = 'open-reboot'; }
    lastHeroIcon = setIconIfChanged(heroIcon, 'restart', 18, lastHeroIcon);
    setText('hero-primary-label', 'Reboot device');
  } else {
    setText('hero-title', 'Vulkan 2D pipeline active');
    setText('hero-summary', `Apps render with ${s.liveHwui} on ${s.driverName}.`);
    if (heroBtn) { heroBtn.className = 'btn btn-primary'; heroBtn.dataset.action = 'purge'; }
    lastHeroIcon = setIconIfChanged(heroIcon, 'sweep', 18, lastHeroIcon);
    setText('hero-primary-label', 'Purge shader cache');
  }

  const hwuiSeg = document.getElementById('hwui-seg');
  hwuiSeg?.style.setProperty('--seg-idx', String(HWUI_IDX[s.cfgHwuiMode]));
  hwuiSeg?.querySelectorAll<HTMLButtonElement>('[data-hwui]').forEach((b) => {
    b.setAttribute('aria-pressed', String(b.dataset.hwui === s.cfgHwuiMode));
  });

  const reSeg = document.getElementById('re-seg');
  reSeg?.style.setProperty('--seg-idx', String(RE_IDX[s.cfgReMode]));
  reSeg?.querySelectorAll<HTMLButtonElement>('[data-re]').forEach((b) => {
    b.setAttribute('aria-pressed', String(b.dataset.re === s.cfgReMode));
  });

  setText(
    're-note',
    s.isGraphiteNative
      ? 'Native Skia Graphite detected on this ROM. Keep Default unless testing legacy Ganesh Vulkan.'
      : 'Vulkan RenderEngine composition depends on vendor fence handling and may flicker on some drivers.',
  );

  const bpSwitch = document.getElementById('bp-switch') as (HTMLElement & { selected: boolean }) | null;
  if (bpSwitch && bpSwitch.selected !== (s.cfgSfBackpressure === 1)) {
    bpSwitch.selected = s.cfgSfBackpressure === 1;
  }
}
