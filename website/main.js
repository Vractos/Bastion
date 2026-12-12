// Bastion website: the moving parts of the home page.
//
// 1. The hero desk is drawn at 1200 × 760 and scaled to fit its frame. On a phone it shows
//    part of the desk, and a camera follows the action.
// 2. The hero's story: the window's Start button presses itself and a 50-minute locked
//    session starts; ⌘-Tab tries three browsers, each on Bastion's blocked page; then
//    Bastion's window comes back. Every countdown shows the same session.
// 3. Arch: the browsers travel along an arch around Bastion's gate.
// 4. Ledger: blocking x.com applies at once; unblocking it waits 24 hours, live.
// 5. The install command's Copy button (and its analytics event).
// 6. The rune: the door of the closing mark lights up once.
//
// With Reduce Motion on, every wait is skipped, so each part shows its finished state.

'use strict';

const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)').matches;
const clockTime = new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' });
const menuClock = new Intl.DateTimeFormat(undefined, { weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' });
const longDate = new Intl.DateTimeFormat(undefined, { weekday: 'long', day: 'numeric', month: 'long' });

const SESSION_MINUTES = 50;
// Must match PolicyLimits.defaultLooseningCooldown in
// Packages/BastionCore/Sources/BastionCore/Service/PolicyLimits.swift (24 hours).
const COOLDOWN_MS = 24 * 60 * 60 * 1000;

// "49:59", or "1:02:03" past an hour.
function formatCountdown(totalSeconds) {
  const s = Math.max(0, totalSeconds);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, '0');
  return h ? `${h}:${String(m).padStart(2, '0')}:${sec}` : `${m}:${sec}`;
}

// "23:59:41", always with hours.
function formatCooldown(ms) {
  const total = Math.max(0, Math.ceil(ms / 1000));
  const pad = (n) => String(n).padStart(2, '0');
  return `${pad(Math.floor(total / 3600))}:${pad(Math.floor((total % 3600) / 60))}:${pad(total % 60)}`;
}

// A cancellable chain of waits. A cancelled run rejects its pending wait, which ends the
// sequence that awaited it; callers catch that rejection with isCancelled.
class Cancelled extends Error {}
const isCancelled = (error) => error instanceof Cancelled;
function makeRun() {
  const timers = new Set();
  let cancelled = false;
  return {
    wait(ms) {
      return new Promise((resolve, reject) => {
        if (cancelled) { reject(new Cancelled()); return; }
        const timer = setTimeout(() => {
          timers.delete(timer);
          if (cancelled) reject(new Cancelled()); else resolve();
        }, reducedMotion ? 0 : ms);
        timers.add(timer);
      });
    },
    cancel() { cancelled = true; timers.forEach(clearTimeout); timers.clear(); },
  };
}
function reportUnlessCancelled(error) {
  if (!isCancelled(error)) console.error('Bastion website:', error);
}

// Calls fn every second, on the second, so every countdown changes digit together.
function everySecond(fn) {
  const tick = () => { fn(Date.now()); setTimeout(tick, 1000 - (Date.now() % 1000)); };
  tick();
}

// Runs fn once, when at least `threshold` of the element is on screen.
function whenVisible(element, threshold, fn) {
  if (!('IntersectionObserver' in window)) { fn(); return; }
  const observer = new IntersectionObserver((entries) => {
    if (entries.some((entry) => entry.isIntersecting)) { observer.disconnect(); fn(); }
  }, { threshold });
  observer.observe(element);
}

const setText = (root, selector, text) => root.querySelectorAll(selector).forEach((el) => { el.textContent = text; });

// ---------- 1. The desk: scaling and camera ----------

const DESK = { width: 1200, height: 760 };
// How much of the desk's width a phone shows, in desk points.
const PHONE_SPAN = 640;

// Returns a function that points the camera at a place on the desk. It only matters on a
// phone: elsewhere the whole desk is visible.
function setUpCamera(frame, desk) {
  const phone = matchMedia('(max-width: 720px)');
  const clamp = (value, max) => Math.max(0, Math.min(max, value));
  let target = { x: 0, y: 0 };
  const apply = () => {
    const span = phone.matches ? PHONE_SPAN : DESK.width;
    const x = phone.matches ? clamp(target.x - span / 2, DESK.width - span) : 0;
    const y = phone.matches ? clamp(target.y - span / 2, DESK.height - span) : 0;
    frame.style.setProperty('--desk-scale', String(frame.clientWidth / span));
    desk.style.setProperty('--cam-x', String(x));
    desk.style.setProperty('--cam-y', String(y));
  };
  const look = (x, y) => { target = { x, y }; apply(); };
  new ResizeObserver(apply).observe(frame);
  // Two frames, so the first placement is not animated.
  requestAnimationFrame(() => requestAnimationFrame(() => frame.setAttribute('data-ready', '')));
  return look;
}

// ---------- 2. The hero's story ----------

function setUpHero() {
  const desk = document.querySelector('[data-desk]');
  if (!desk) return;
  const frame = desk.parentElement;
  const look = setUpCamera(frame, desk);
  const bastionWindow = desk.querySelector('.win');
  const switcher = desk.querySelector('[data-switcher]');
  const browsers = [...desk.querySelectorAll('[data-browser]')];
  const progress = desk.querySelector('[data-progress]');
  const session = { startedAt: 0, endsAt: 0 };

  const showClock = (now) => {
    setText(desk, '[data-clock]', menuClock.format(now));
    setText(desk, '[data-date]', `${longDate.format(now)} · ${clockTime.format(now)}`);
  };
  everySecond((now) => {
    showClock(new Date(now));
    if (!session.endsAt) return;
    const left = formatCountdown(Math.ceil((session.endsAt - now) / 1000));
    setText(desk, '[data-count], [data-count-short]', left);
    progress.style.transform = `scaleX(${Math.min(1, (now - session.startedAt) / (session.endsAt - session.startedAt))})`;
  });
  setText(desk, '[data-ends-preview]', clockTime.format(new Date(Date.now() + SESSION_MINUTES * 60 * 1000)));

  async function startSession(run) {
    const button = desk.querySelector('[data-start]');
    const glyph = desk.querySelector('[data-glyph]');
    button.setAttribute('data-pressed', '');
    await run.wait(140);
    button.removeAttribute('data-pressed');
    session.startedAt = Date.now();
    session.endsAt = session.startedAt + SESSION_MINUTES * 60 * 1000;
    setText(desk, '[data-ends]', clockTime.format(new Date(session.endsAt)));
    setText(desk, '[data-started]', clockTime.format(new Date(session.startedAt)));
    desk.setAttribute('data-session', '');
    desk.querySelector('[data-body="idle"]').setAttribute('data-hidden', '');
    desk.querySelector('[data-body="running"]').removeAttribute('data-hidden');
    // The menu bar item acknowledges the change, as a click on it would look.
    glyph.setAttribute('data-pressed', '');
    await run.wait(420);
    glyph.removeAttribute('data-pressed');
  }

  // The app in front owns the menu bar; the other windows' traffic lights turn grey.
  function bringToFront(window, name) {
    setText(desk, '.menus b', name);
    let top = 0;
    const windows = [bastionWindow, ...browsers];
    for (const other of windows) {
      top = Math.max(top, Number(other.style.zIndex));
      other.querySelector('.lights').toggleAttribute('data-inactive', other !== window);
    }
    window.style.zIndex = String(top + 1);
  }

  // ⌘-Tab from the app in front to another one. The switcher lists the most recent app
  // first, as macOS does, so the list is reordered after each switch.
  async function switchTo(run, app) {
    const slots = [...switcher.children];
    const pick = (slot) => slots.forEach((other) => other.toggleAttribute('data-on', other === slot));
    const target = slots.findIndex((slot) => slot.dataset.app === app);
    pick(slots[1]);
    switcher.setAttribute('data-on', '');
    for (let i = 1; i < target; i += 1) {
      await run.wait(220);
      pick(slots[i + 1]);
    }
    await run.wait(480);
    switcher.removeAttribute('data-on');
    // Reorder once it has faded out.
    run.wait(160).then(() => switcher.prepend(slots[target]), reportUnlessCancelled);
  }

  async function load(run, browser) {
    if (reducedMotion) return;
    const bar = browser.querySelector('.loadbar');
    bar.animate([{ transform: 'scaleX(0)', opacity: 1 }, { transform: 'scaleX(0.7)', opacity: 1 }], { duration: 320, easing: 'cubic-bezier(0.23, 1, 0.32, 1)', fill: 'forwards' });
    await run.wait(320);
    bar.animate([{ transform: 'scaleX(0.7)', opacity: 1 }, { transform: 'scaleX(1)', opacity: 0 }], { duration: 240, easing: 'ease-out', fill: 'forwards' });
  }

  async function play(run) {
    await run.wait(1000);
    await startSession(run);
    look(540, 340);
    await run.wait(1200);
    for (const browser of browsers) {
      await switchTo(run, browser.dataset.app);
      browser.removeAttribute('data-hidden');
      bringToFront(browser, browser.dataset.browser);
      look(browser.offsetLeft + 320, browser.offsetTop + browser.offsetHeight / 2);
      await run.wait(300);
      await load(run, browser);
      browser.querySelector('[data-shield]').setAttribute('data-on', '');
      await run.wait(1250);
    }
    await switchTo(run, 'bastion');
    bringToFront(bastionWindow, 'Bastion');
    look(540, 340);
  }

  look(540, 560);
  // On a desktop the window starts below the fold; wait until most of it is on screen, so
  // the press and the door are seen.
  const run = makeRun();
  whenVisible(frame, 0.55, () => { play(run).catch(reportUnlessCancelled); });
}

// ---------- 3. Arch: the browsers travel around the gate ----------

// Must match the arch drawn in index.html and the resting places in styles.css: legs at
// x = 52 and 348, and a half circle of radius 148 centred on (200, 188).
const ARCH = { x: 200, y: 188, radius: 148 };
const ARCH_LOOP_MS = 56000;

function setUpArch() {
  const arch = document.querySelector('[data-arch]');
  if (!arch || reducedMotion || !('IntersectionObserver' in window)) return;
  const tiles = [...arch.querySelectorAll('li')];
  // One loop is eight steps of 45°: four on the half circle, two on each leg. The card cuts
  // the legs off, so a tile jumps from the end to the start unseen.
  const curve = Math.PI * ARCH.radius;
  const leg = curve / 2;
  const total = curve + 2 * leg;
  const at = (x, y, distance) => ({ transform: `translate(${x}px, ${y}px)`, offset: distance / total });
  const keyframes = [at(ARCH.x - ARCH.radius, ARCH.y + leg, 0)];
  const samples = 48;
  for (let i = 0; i <= samples; i += 1) {
    const angle = Math.PI * (1 - i / samples);
    keyframes.push(at(ARCH.x + ARCH.radius * Math.cos(angle), ARCH.y - ARCH.radius * Math.sin(angle), leg + curve * (i / samples)));
  }
  keyframes.push(at(ARCH.x + ARCH.radius, ARCH.y + leg, total));
  const animations = tiles.map((tile, i) => tile.animate(keyframes, { duration: ARCH_LOOP_MS, iterations: Infinity, iterationStart: i / tiles.length }));

  // It rests off screen, and under the pointer so the logos can be looked at.
  let visible = false;
  let hovered = false;
  const update = () => animations.forEach((animation) => { if (visible && !hovered) animation.play(); else animation.pause(); });
  new IntersectionObserver((entries) => { visible = entries.at(-1).isIntersecting; update(); }).observe(arch);
  const card = arch.closest('.card');
  card.addEventListener('pointerenter', (event) => { if (event.pointerType === 'mouse') { hovered = true; update(); } });
  card.addEventListener('pointerleave', () => { hovered = false; update(); });
  update();
}

// ---------- 4. Ledger: closing is instant, opening takes time ----------

function setUpLedger() {
  const ledger = document.querySelector('[data-ledger]');
  if (!ledger) return;
  const stateLabel = ledger.querySelector('[data-state]');
  const action = ledger.querySelector('[data-action]');
  const log = ledger.querySelector('[data-log]');
  const opensAt = (endsAt) => `tomorrow at ${clockTime.format(new Date(endsAt))}`;
  let state = 'open'; // 'open' | 'blocked' | 'waiting'
  let pending = null; // { endsAt, row } while an unblock waits

  function addRow(html) {
    log.querySelector('.log-empty')?.remove();
    const row = document.createElement('li');
    row.className = 'log-row';
    row.setAttribute('data-enter', '');
    row.innerHTML = html;
    log.prepend(row);
    while (log.children.length > 4) log.lastElementChild.remove();
    // Two frames, so the browser paints the start state before the transition.
    requestAnimationFrame(() => requestAnimationFrame(() => row.removeAttribute('data-enter')));
    return row;
  }

  function render() {
    if (state === 'open') {
      stateLabel.textContent = 'Open';
      action.textContent = 'Block x.com';
      action.className = 'btn';
      action.disabled = false;
    } else if (state === 'blocked') {
      stateLabel.textContent = 'Blocked';
      action.textContent = 'Unblock x.com';
      action.className = 'btn quiet';
      action.disabled = false;
    } else {
      stateLabel.textContent = `Blocked · opens ${opensAt(pending.endsAt)}`;
      action.textContent = 'Waiting';
      action.className = 'btn quiet';
      action.disabled = true;
    }
  }

  action.addEventListener('click', () => {
    if (state === 'open') {
      state = 'blocked';
      window.bastionAnalytics?.capture('demo_block_toggled', { action: 'block' });
      window.bastionAnalytics?.log('info', 'ledger demo: block applied', { action: 'block' });
      addRow(`<span class="dot green"></span>
        <div class="log-main"><span class="log-title">Block x.com</span><span class="log-sub">Blocking more · applied now</span></div>
        <div class="log-trail"><span class="done">Done</span></div>`);
    } else if (state === 'blocked') {
      state = 'waiting';
      window.bastionAnalytics?.capture('demo_block_toggled', { action: 'unblock_requested' });
      const endsAt = Date.now() + COOLDOWN_MS;
      const row = addRow(`<span class="dot amber"></span>
        <div class="log-main"><span class="log-title">Unblock x.com</span><span class="log-sub">Blocking less · applies ${opensAt(endsAt)}</span></div>
        <div class="log-trail"><span class="count num">${formatCooldown(COOLDOWN_MS)}</span><button class="link" type="button" data-cancel>Cancel</button></div>`);
      row.querySelector('[data-cancel]').addEventListener('click', () => {
        // Cancelling an unblock blocks more, so it applies at once.
        state = 'blocked';
        window.bastionAnalytics?.capture('demo_block_toggled', { action: 'unblock_cancelled' });
        pending = null;
        row.querySelector('.dot').className = 'dot';
        row.querySelector('.log-sub').textContent = 'Cancelled · x.com stays blocked';
        row.querySelector('.log-trail').innerHTML = '<span class="done">Kept</span>';
        render();
        action.focus();
      });
      pending = { endsAt, row };
    }
    render();
  });

  everySecond((now) => {
    if (!pending) return;
    const left = pending.endsAt - now;
    if (left <= 0) {
      pending.row.querySelector('.dot').className = 'dot green';
      pending.row.querySelector('.log-trail').innerHTML = '<span class="done">Applied</span>';
      pending = null;
      state = 'open';
      render();
      return;
    }
    pending.row.querySelector('.count').textContent = formatCooldown(left);
  });
  render();
}

// ---------- 5. Copy the install command ----------

function setUpCopy() {
  const button = document.querySelector('[data-copy]');
  const command = document.querySelector('[data-command]');
  if (!button || !command) return;
  let reset = null;
  const say = (text) => {
    button.textContent = text;
    clearTimeout(reset);
    reset = setTimeout(() => { button.textContent = 'Copy'; }, 2000);
  };
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(command.textContent.trim());
      say('Copied');
      window.bastionAnalytics?.capture('install_command_copied', { method: 'clipboard' });
    } catch (error) {
      // No clipboard access (a page served over plain HTTP, or a refused permission):
      // select the command so the visitor can copy it themselves.
      console.warn('Bastion website: could not copy the install command.', error);
      window.bastionAnalytics?.log('warn', 'install command copy failed, fell back to selection', { error_name: error?.name });
      const range = document.createRange();
      range.selectNodeContents(command);
      const selection = getSelection();
      selection.removeAllRanges();
      selection.addRange(range);
      say('Selected');
      window.bastionAnalytics?.capture('install_command_copied', { method: 'selected' });
    }
  });
}

// ---------- 6. The rune: the door of the closing mark lights up once ----------

function setUpRune() {
  const rune = document.querySelector('[data-rune]');
  // With Reduce Motion the CSS default (lit, at rest) stays as it is.
  if (!rune || reducedMotion || !('IntersectionObserver' in window)) return;
  rune.setAttribute('data-armed', '');
  whenVisible(rune, 0.9, () => {
    rune.removeAttribute('data-armed');
    rune.setAttribute('data-lit', '');
  });
}

setUpHero();
setUpArch();
setUpLedger();
setUpCopy();
setUpRune();
