// Run against the same release directory that Pages will receive.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const { chromium } = require('playwright-core');

const directory = path.resolve(__dirname, '../build/web');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm',
  '.png': 'image/png', '.ttf': 'font/ttf' };

// Serve under the project prefix so root-relative links fail during testing.
const server = http.createServer((request, response) => {
  const match = /^\/Jar-Garden\/([\w.-]*)$/.exec(request.url.split('?')[0]);
  const file = match && path.join(directory, match[1] || 'index.html');
  if (!file || !fs.statSync(file, { throwIfNoEntry: false })?.isFile()) {
    response.writeHead(404).end();
    return;
  }
  response.setHeader('Content-Type', types[path.extname(file)] || 'application/octet-stream');
  fs.createReadStream(file).pipe(response);
});

// Observe the real Godot save without adding test hooks to the game.
async function savedWater(minimum) {
  if (!(await indexedDB.databases()).some(db => db.name === '/userfs')) return false;
  const read = request => new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  const db = await read(indexedDB.open('/userfs'));
  try {
    const store = db.transaction('FILE_DATA').objectStore('FILE_DATA');
    const file = await read(store.get('/userfs/godot/app_userdata/Jar Garden/jar_garden_save.json'));
    if (!file) return false;
    const save = JSON.parse(new TextDecoder().decode(file.contents));
    return save.plants.length >= 5 && save.water_level >= minimum;
  } finally {
    db.close();
  }
}

async function check(browser, mobile) {
  const viewport = mobile ? { width: 390, height: 844 } : { width: 1280, height: 800 };
  const context = await browser.newContext({
    viewport, isMobile: mobile, hasTouch: mobile, deviceScaleFactor: mobile ? 2 : 1,
    locale: mobile ? 'zh-CN' : 'en-US',
  });
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', msg => {
    if (msg.type() === 'error' || /^(SCRIPT |SHADER )?ERROR:/.test(msg.text())) errors.push(msg.text());
  });
  page.on('response', response => {
    if (response.status() >= 400) errors.push(response.status() + ' ' + response.url());
  });
  try {
    await page.goto('http://127.0.0.1:' + server.address().port + '/Jar-Garden/');
    const canvas = page.locator('canvas');
    for (const minimum of [0.2, 0.5]) {
      await page.locator('#loading').waitFor({ state: 'hidden' });
      await page.waitForFunction(savedWater, 0, { polling: 250 });
      const box = await canvas.boundingBox();
      assert(box && box.height >= viewport.height * 0.9 && box.height > box.width, 'Expected a full-height portrait game');
      assert(box.x >= 0 && box.y >= 0 && box.x + box.width <= viewport.width + 1 &&
        box.y + box.height <= viewport.height + 1, 'The jar must fit on screen');
      const water = { position: { x: box.width * 0.16, y: box.height * 0.95 } };
      if (mobile) await canvas.tap(water);
      else await canvas.click(water);
      // Two pours separated by a reload prove that the previous save was loaded.
      await page.waitForFunction(savedWater, minimum, { polling: 250 });
      if (minimum === 0.2) await page.reload();
    }
    assert.deepEqual(errors, []);
    console.log('PASS: ' + (mobile ? 'mobile touch' : 'desktop mouse') + ' and save/reload');
  } finally {
    if (errors.length) console.error(errors);
    await context.close();
  }
}

async function run() {
  const browser = await chromium.launch({ channel: 'chrome', args: ['--enable-unsafe-swiftshader'] });
  try {
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    await check(browser, false);
    await check(browser, true);
  } finally {
    server.close();
    await browser.close();
  }
}

run().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
