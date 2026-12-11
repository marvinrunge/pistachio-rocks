#!/usr/bin/env node
// Check of the downloads page (download/index.html), used by
// .github/workflows/web.yml next to the boot check.
//
// Opens the page in headless Chrome or Chromium with a made-up newest release
// (GitHub's API is not called) and fails on console errors, uncaught
// exceptions, failed requests, a missing font or icon, or download buttons
// that do not show the release's files. Saves a screenshot.
//
//   node download_check.cjs <url of download/index.html> <output directory>
//
// Needs Playwright (`npm install playwright-core`; NODE_PATH may point at it).
// BROWSER_CHANNEL=chrome uses the installed Google Chrome.
'use strict';

const fs = require('fs');
const path = require('path');

const ASSETS = [
  'Pistachio-android.apk',
  'Pistachio-windows-x86_64.zip',
  'Pistachio-macos.zip',
  'Pistachio-linux-x86_64.tar.gz',
  'Pistachio-web.zip',
];
const RELEASE = {
  tag_name: 'v9.8.7',
  published_at: '2026-01-02T12:00:00Z',
  // Without the macOS build, which must then read "Coming soon".
  assets: ASSETS.filter((name) => name !== 'Pistachio-macos.zip').map((name, i) => ({ name, size: (i + 1) * 20e6 })),
};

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

async function main() {
  const [url, outDir] = process.argv.slice(2);
  if (!url || !outDir) {
    throw new Error('usage: node download_check.cjs <url> <output directory>');
  }
  fs.mkdirSync(outDir, { recursive: true });
  const { chromium } = loadPlaywright();
  const browser = await chromium.launch({ channel: process.env.BROWSER_CHANNEL || undefined });
  const problems = [];
  try {
    const context = await browser.newContext({
      viewport: { width: 1280, height: 900 },
      userAgent: 'Mozilla/5.0 (Linux; Android 9; AFTKA Build/PS7633) AppleWebKit/537.36 (KHTML, like Gecko) Silk/131 Chrome/131 Safari/537.36',
    });
    const page = await context.newPage();
    page.on('console', (message) => {
      if (message.type() === 'error') problems.push(`console error: ${message.text()}`);
    });
    page.on('pageerror', (error) => problems.push(`uncaught exception: ${error.message}`));
    page.on('requestfailed', (request) => problems.push(`request failed: ${request.url()}`));
    page.on('response', (response) => {
      if (response.status() >= 400) problems.push(`HTTP ${response.status()}: ${response.url()}`);
    });
    await page.route('https://api.github.com/**', (route) =>
      route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify(RELEASE) }));

    await page.goto(url, { waitUntil: 'load' });
    await page.waitForFunction(() => document.getElementById('release').textContent.includes('9.8.7'), null, { timeout: 10000 });
    await page.evaluate(() => document.fonts.ready);

    const state = await page.evaluate(() => ({
      font: document.fonts.check('20px Fredoka'),
      icon: document.querySelector('header img').naturalWidth,
      first: document.querySelector('.grid .card').id,
      cards: [...document.querySelectorAll('[data-asset]')].map((card) => ({
        id: card.id,
        asset: card.dataset.asset,
        href: card.querySelector('.actions .button').getAttribute('href'),
        label: card.querySelector('.actions .button').textContent.trim(),
        size: card.querySelector('.size').textContent,
      })),
      links: [...document.querySelectorAll('a[href*="releases/latest/download/"]')].map((a) => a.href),
    }));

    if (!state.font) problems.push('the Fredoka font did not load');
    if (!state.icon) problems.push('the icon did not load');
    if (state.first !== 'tv') problems.push(`a Fire TV should see the TV card first, not "${state.first}"`);
    for (const card of state.cards) {
      const released = RELEASE.assets.some((asset) => asset.name === card.asset);
      if (released && (!card.href || !card.size.endsWith('MB'))) {
        problems.push(`${card.id}: ${card.asset} is released, but the card shows "${card.label}" without a size`);
      }
      if (!released && card.href) problems.push(`${card.id}: ${card.asset} is not released, but the card still links to it`);
    }
    for (const link of state.links) {
      if (!ASSETS.some((name) => link.endsWith('/' + name))) problems.push(`unknown download link ${link}`);
    }
    await page.screenshot({ path: path.join(outDir, 'download-page.png'), fullPage: true });
    console.log(JSON.stringify(state, null, 2));
  } finally {
    await browser.close();
  }
  if (problems.length) {
    for (const problem of problems) console.error(`::error::Downloads page: ${problem}`);
    process.exit(1);
  }
  console.log('Downloads page check passed.');
}

main().catch((error) => {
  console.error(`::error::${error.stack || error}`);
  process.exit(1);
});
