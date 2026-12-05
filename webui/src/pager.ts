import type { PageId } from './types';

const PAGE_ORDER: PageId[] = ['home', 'pipeline', 'logs'];

export interface PagerController {
  switchPage: (page: PageId, animate?: boolean) => void;
  refreshIndicator: () => void;
}

export function initPager(
  viewport: HTMLElement,
  track: HTMLElement,
  navBar: HTMLElement,
  navIndicator: HTMLElement,
  onPageChange: (page: PageId) => void,
): PagerController {
  const panes = Array.from(track.querySelectorAll<HTMLElement>('.page-pane'));
  const tabs = Array.from(navBar.querySelectorAll<HTMLButtonElement>('.nav-tab'));
  let activeIndex = 0;
  let suppressTimer = 0;

  const updateIndicator = (): void => {
    const activeTab = tabs[activeIndex];
    if (!activeTab) return;
    requestAnimationFrame(() => {
      const left = activeTab.offsetLeft;
      const width = activeTab.offsetWidth;
      navIndicator.style.width = `${width}px`;
      navIndicator.style.transform = `translate3d(${left}px, 0, 0)`;
    });
  };

  const applySuppression = (keepIndices: number[]): void => {
    panes.forEach((pane, idx) => {
      pane.classList.toggle('page--suppressed', !keepIndices.includes(idx));
    });
  };

  const switchToIndex = (nextIndex: number, animate = true): void => {
    const clamped = Math.max(0, Math.min(PAGE_ORDER.length - 1, nextIndex));
    window.clearTimeout(suppressTimer);

    const prevIndex = activeIndex;
    activeIndex = clamped;
    applySuppression(prevIndex === clamped ? [clamped] : [prevIndex, clamped]);

    tabs.forEach((tab, idx) => {
      const isActive = idx === clamped;
      tab.classList.toggle('nav-tab--active', isActive);
      if (isActive) {
        tab.setAttribute('aria-current', 'page');
      } else {
        tab.removeAttribute('aria-current');
      }
    });

    track.classList.remove('is-swiping');
    track.style.transition = animate ? 'transform 320ms cubic-bezier(0.2, 0, 0, 1)' : 'none';
    track.style.transform = `translate3d(-${clamped * 100}%, 0, 0)`;

    updateIndicator();
    onPageChange(PAGE_ORDER[clamped]);

    if (!animate) {
      applySuppression([clamped]);
      return;
    }

    suppressTimer = window.setTimeout(() => {
      applySuppression([activeIndex]);
    }, 340);
  };

  const observer = new ResizeObserver(updateIndicator);
  tabs.forEach((t) => observer.observe(t));
  window.addEventListener('resize', updateIndicator);

  tabs.forEach((tab, idx) => {
    tab.addEventListener('click', () => {
      if (idx !== activeIndex) {
        switchToIndex(idx, true);
        if (window.scrollY > 40) {
          window.scrollTo({ top: 0, behavior: 'smooth' });
        }
      }
    });
  });

  // 120Hz touch-swipe pager
  let startX = 0;
  let startY = 0;
  let startTime = 0;
  let lastDx = 0;
  let axis: 'none' | 'x' | 'y' = 'none';

  viewport.addEventListener(
    'touchstart',
    (e) => {
      if (e.touches.length !== 1) return;
      const target = e.target as HTMLElement | null;
      if (target?.closest('.segmented, md-switch, pre.log-box, md-dialog')) {
        axis = 'y';
        return;
      }
      startX = e.touches[0].clientX;
      startY = e.touches[0].clientY;
      startTime = performance.now();
      lastDx = 0;
      axis = 'none';
    },
    { passive: true },
  );

  viewport.addEventListener(
    'touchmove',
    (e) => {
      if (axis === 'y' || e.touches.length !== 1) return;
      const dx = e.touches[0].clientX - startX;
      const dy = e.touches[0].clientY - startY;

      if (axis === 'none') {
        if (Math.abs(dy) > 10 && Math.abs(dy) >= Math.abs(dx)) {
          axis = 'y';
          return;
        }
        if (Math.abs(dx) > 10 && Math.abs(dx) > Math.abs(dy) * 1.2) {
          axis = 'x';
          window.clearTimeout(suppressTimer);
          const neighbors = [activeIndex];
          if (activeIndex > 0) neighbors.push(activeIndex - 1);
          if (activeIndex < PAGE_ORDER.length - 1) neighbors.push(activeIndex + 1);
          applySuppression(neighbors);
          track.classList.add('is-swiping');
          track.style.transition = 'none';
        } else {
          return;
        }
      }

      lastDx = dx;
      const vw = viewport.clientWidth || 360;
      const atStartEdge = activeIndex === 0 && dx > 0;
      const atEndEdge = activeIndex === PAGE_ORDER.length - 1 && dx < 0;
      const dampedDx = atStartEdge || atEndEdge ? dx * 0.28 : dx;
      const pct = -activeIndex * 100 + (dampedDx / vw) * 100;
      track.style.transform = `translate3d(${pct}%, 0, 0)`;
    },
    { passive: true },
  );

  const finishSwipe = (): void => {
    if (axis !== 'x') {
      axis = 'none';
      return;
    }
    axis = 'none';
    const vw = viewport.clientWidth || 360;
    const dt = Math.max(16, performance.now() - startTime);
    const velocity = lastDx / dt;
    let target = activeIndex;
    if (lastDx < -vw * 0.22 || velocity < -0.35) {
      target = Math.min(PAGE_ORDER.length - 1, activeIndex + 1);
    } else if (lastDx > vw * 0.22 || velocity > 0.35) {
      target = Math.max(0, activeIndex - 1);
    }
    switchToIndex(target, true);
  };

  viewport.addEventListener('touchend', finishSwipe, { passive: true });
  viewport.addEventListener('touchcancel', finishSwipe, { passive: true });

  switchToIndex(0, false);

  return {
    switchPage: (page, animate = true) => {
      const idx = PAGE_ORDER.indexOf(page);
      if (idx !== -1) switchToIndex(idx, animate);
    },
    refreshIndicator: updateIndicator,
  };
}
