#!/usr/bin/env node
// Boot check for the Web export, used by .github/workflows/web.yml.
//
// Opens the exported game in headless Chrome or Chromium, waits until the
// engine has started and the start screen is drawn, starts a run with Enter and
// saves a screenshot of both. Fails on console errors, uncaught exceptions,
// failed requests, the loader's error notice or a canvas that stays blank.
//
//   node boot_check.cjs <url of index.html> <output directory>
//   (append ?leaderboard=off to keep the game from calling the online leaderboard)
//
// Needs Playwright (`npm install playwright-core`; NODE_PATH may point at it).
// BROWSER_CHANNEL=chrome uses the installed Google Chrome instead of
// Playwright's own Chromium, so CI does not have to download a browser.
'use strict';

const fs = require('fs');
const path = require('path');

const BOOT_TIMEOUT_MS = 120000;
const DRAW_TIMEOUT_MS = 30000;
// A blank canvas has one colour; the start screen has hundreds.
const MIN_COLOURS = 32;
// Mean difference per colour channel (0-255) between start screen and game.
const MIN_SCREEN_CHANGE = 4;

function loadPlaywright() {
  for (const name of ['playwright-core', 'playwright']) {
    try {
      return require(name);
    } catch (err) {
      if (err.code !== 'MODULE_NOT_FOUND') {
        throw err;
      }
    }
  }
  throw new Error('Playwright is not installed: npm install playwright-core');
}

// Colour count of a screenshot and its mean difference to another one,
// computed in the page so that no PNG decoder is needed here.
function imageStats(page, png, previousPng) {
  return page.evaluate(async ([current, previous]) => {
    async function pixels(base64) {
      const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
      const bitmap = await createImageBitmap(new Blob([bytes], { type: 'image/png' }));
      const width = 320;
      const height = Math.max(1, Math.round((bitmap.height * width) / bitmap.width));
      const canvas = new OffscreenCanvas(width, height);
      const context = canvas.getContext('2d');
      context.drawImage(bitmap, 0, 0, width, height);
      return context.getImageData(0, 0, width, height).data;
    }
    const a = await pixels(current);
    const colours = new Set();
    for (let i = 0; i < a.length; i += 4) {
      colours.add(((a[i] >> 3) << 10) | ((a[i + 1] >> 3) << 5) | (a[i + 2] >> 3));
    }
    let change = null;
    if (previous) {
      const b = await pixels(previous);
      let sum = 0;
      for (let i = 0; i < a.length; i += 4) {
        sum += Math.abs(a[i] - b[i]) + Math.abs(a[i + 1] - b[i + 1]) + Math.abs(a[i + 2] - b[i + 2]);
      }
      change = sum / ((a.length / 4) * 3);
    }
    return { colours: colours.size, change };
  }, [png.toString('base64'), previousPng ? previousPng.toString('base64') : null]);
}

async function main() {
  const [url, outDir] = process.argv.slice(2);
  if (!url || !outDir) {
    console.error('Usage: node boot_check.cjs <url> <output directory>');
    process.exit(2);
  }
  fs.mkdirSync(outDir, { recursive: true });

  const { chromium } = loadPlaywright();
  const browser = await chromium.launch({
    channel: process.env.BROWSER_CHANNEL || undefined,
    // WebGL 2 through SwiftShader: runners and containers have no GPU.
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
  });
  const problems = [];
  const consoleLines = [];
  try {
    const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
    page.on('console', (message) => {
      consoleLines.push(`[${message.type()}] ${message.text()}`);
      if (message.type() === 'error') {
        problems.push(`console error: ${message.text()}`);
      }
    });
    page.on('pageerror', (error) => problems.push(`uncaught exception: ${error.message}`));
    page.on('requestfailed', (request) => {
      problems.push(`request failed: ${request.url()} (${request.failure()?.errorText})`);
    });
    page.on('response', (response) => {
      if (response.status() >= 400) {
        problems.push(`HTTP ${response.status()}: ${response.url()}`);
      }
    });

    console.log(`Browser: ${browser.version()}`);
    console.log(`Opening ${url}`);
    await page.goto(url, { waitUntil: 'load' });
    const renderer = await page.evaluate(() => {
      const gl = document.createElement('canvas').getContext('webgl2');
      const info = gl && gl.getExtension('WEBGL_debug_renderer_info');
      return gl ? (info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER)) : 'none';
    });
    console.log(`WebGL 2 renderer: ${renderer}`);

    // The loader removes its overlay once the engine runs, or shows a notice.
    const started = Date.now();
    const boot = await page.waitForFunction(() => {
      const notice = document.getElementById('status-notice');
      if (notice && notice.style.display === 'block') {
        return { notice: notice.innerText };
      }
      return document.getElementById('status') ? false : { notice: null };
    }, null, { timeout: BOOT_TIMEOUT_MS, polling: 250 });
    const { notice } = await boot.jsonValue();
    if (notice) {
      throw new Error(`the loader shows an error: ${notice}`);
    }
    console.log(`Engine started after ${((Date.now() - started) / 1000).toFixed(1)} s`);

    // Wait until the start screen is drawn, then give it a moment to settle.
    let startScreen;
    let stats;
    const drawDeadline = Date.now() + DRAW_TIMEOUT_MS;
    do {
      await page.waitForTimeout(1000);
      startScreen = await page.screenshot();
      stats = await imageStats(page, startScreen);
    } while (stats.colours < MIN_COLOURS && Date.now() < drawDeadline);
    if (stats.colours < MIN_COLOURS) {
      throw new Error(`the canvas stays blank (${stats.colours} colours)`);
    }
    await page.waitForTimeout(2000);
    startScreen = await page.screenshot({ path: path.join(outDir, 'start-screen.png') });
    stats = await imageStats(page, startScreen);
    console.log(`Start screen: ${stats.colours} colours`);

    // The Play button has the focus: Enter starts a run.
    await page.keyboard.press('Enter');
    await page.waitForTimeout(3000);
    const inGame = await page.screenshot({ path: path.join(outDir, 'in-game.png') });
    stats = await imageStats(page, inGame, startScreen);
    console.log(`In game: ${stats.colours} colours, ${stats.change.toFixed(1)} mean change from the start screen`);
    if (stats.change < MIN_SCREEN_CHANGE) {
      problems.push('pressing Enter on the start screen did not change the screen');
    }
  } catch (error) {
    problems.push(error.message);
  } finally {
    fs.writeFileSync(path.join(outDir, 'console.log'), consoleLines.join('\n') + '\n');
    await browser.close();
  }

  console.log(`Console output (${consoleLines.length} lines) saved to ${path.join(outDir, 'console.log')}`);
  if (problems.length > 0) {
    for (const problem of problems) {
      console.error(`FAIL: ${problem}`);
    }
    process.exit(1);
  }
  console.log('Boot check passed.');
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
