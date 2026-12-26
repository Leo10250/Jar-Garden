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
async function savedGarden() {
  if (!(await indexedDB.databases()).some(db => db.name === '/userfs')) return false;
  const read = request => new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  const db = await read(indexedDB.open('/userfs'));
  try {
    const store = db.transaction('FILE_DATA').objectStore('FILE_DATA');
    const file = await read(store.get('/userfs/godot/app_userdata/Jar Garden/jar_garden_save.json'));
    return file && JSON.parse(new TextDecoder().decode(file.contents));
  } finally {
    db.close();
  }
}

// The IndexedDB predicate is asynchronous. Await the result of every read
// before deciding whether it is safe to reload the page.
async function waitForSave(page, pours, returned = false) {
  const deadline = Date.now() + 30000;
  const expected = pours * 0.32;
  let save;
  do {
    save = await page.evaluate(savedGarden);
    // Allow evaporation, but catch duplicate taps as well as missing pours.
    if (save && save.water_level >= expected - 0.02 && (!returned || save.plants.length > 5)) {
      assert(save.water_level <= expected + 0.001, 'Too much water after ' + pours + ' pours');
      assert.equal(save.plants.length, returned ? 6 : 5);
      if (returned) {
        assert(save.discovered_variant_ids.includes('leaf_cap'));
        assert(save.second_arrival_pending && save.dew_available);
        assert.equal(save.coins, 32);
      }
      return;
    }
    await new Promise(resolve => setTimeout(resolve, 200));
  } while (Date.now() < deadline);
  assert.fail(`Missing save after ${pours} pours (returned=${returned}, water=${save?.water_level})`);
}

async function checkBook(page, mobile) {
  const book = page.locator('#book');
  const notes = page.locator('#notes');
  const toggle = page.locator('#book-toggle');
  if (mobile) {
    assert(!await toggle.isVisible() && !await notes.isVisible() && !await book.isVisible());
    assert.equal(await book.locator('.stamp').count(), 0, 'No extra illustration loads on narrow screens');
    return;
  }
  await notes.waitFor({ state: 'visible' });
  await book.waitFor({ state: 'visible' });
  const jar = await page.locator('canvas').boundingBox();
  const left = await notes.boundingBox();
  const right = await book.boundingBox();
  assert(left.x >= 0 && left.x + left.width < jar.x && jar.x + jar.width < right.x &&
    right.x + right.width <= page.viewportSize().width, 'Notes fit beside the portrait game');
  assert.equal(await book.locator('.stamp').count(), 10);
  assert.equal(await book.locator('.stamp.unknown').count(), 9);
  assert.match(await notes.locator('#arrival').innerText(), /first visitor/i);
  await page.waitForFunction(() => [...document.querySelectorAll('#book img')].every(img => img.naturalWidth > 0));
  await toggle.click();
  assert(!await notes.isVisible() && !await book.isVisible(), 'Hide both pages together');
  await toggle.click();
  assert(await notes.isVisible() && await book.isVisible());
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
    for (const pours of [1, 2]) {
      await page.locator('#loading').waitFor({ state: 'hidden' });
      await waitForSave(page, pours - 1);
      const box = await canvas.boundingBox();
      assert(box && box.height >= viewport.height * 0.9 && box.height > box.width, 'Expected a full-height portrait game');
      assert(box.x >= 0 && box.y >= 0 && box.x + box.width <= viewport.width + 1 &&
        box.y + box.height <= viewport.height + 1, 'The jar must fit on screen');
      if (pours === 1) await checkBook(page, mobile);
      const water = { position: { x: box.width * 0.16, y: box.height * 0.95 } };
      if (mobile) await canvas.tap(water);
      else await canvas.click(water);
      // Two pours separated by a reload prove that the previous save was loaded.
      await waitForSave(page, pours);
      if (pours === 1) await page.reload();
    }
    // Advance only the isolated page clock. Godot must catch up the real
    // browser save and publish the same discovery to the desktop book.
    await page.clock.setFixedTime(new Date(Date.now() + 75000));
    await page.reload();
    await page.locator('#loading').waitFor({ state: 'hidden' });
    await waitForSave(page, 2, true);
    if (!mobile) {
      await page.locator('#book').waitFor({ state: 'visible' });
      assert.equal(await page.locator('.stamp.unknown').count(), 8);
      assert.equal(await page.locator('#recent div').first().innerText(), 'Leaf-Cap');
    }
    assert.deepEqual(errors, []);
    console.log('PASS: ' + (mobile ? 'mobile touch' : 'desktop mouse') + ', save/reload and first discovery');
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
