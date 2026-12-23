import {chromium} from 'playwright-core';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';

const server = createServer(async (req,res) => {
  try {
    const file = req.url === '/' ? '/index.html' : req.url;
    assert.match(file,/^\/[a-zA-Z0-9_.-]+\.\w+$/);
    const bytes = await readFile('dist'+file);
    const mime = {html:'text/html',js:'text/javascript',mjs:'text/javascript',css:'text/css',wasm:'application/wasm',svg:'image/svg+xml',png:'image/png'};
    res.setHeader('Content-Type',mime[file.split('.').pop()] || 'application/octet-stream');
    res.end(bytes);
  } catch { res.writeHead(404).end(); }
});
await new Promise(resolve => server.listen(0,'127.0.0.1',resolve));
let browser;
try {
  browser = await chromium.launch({executablePath:process.env.CHROMIUM || '/usr/bin/chromium',
    chromiumSandbox:true,args:['--no-first-run','--disable-background-networking']});
  const url = 'http://127.0.0.1:'+server.address().port;
  const mobile = await browser.newPage({
    viewport:{width:390,height:665},isMobile:true,hasTouch:true,reducedMotion:'reduce',
  });
  mobile.setDefaultTimeout(5000);
  await mobile.emulateMedia({colorScheme:'dark'});
  await mobile.goto(url);
  await mobile.waitForSelector('html[data-theme=dark]');
  await mobile.locator('#theme').tap();
  await mobile.waitForSelector('html[data-theme=light]');
  await mobile.reload();
  assert.equal(await mobile.locator('html').getAttribute('data-theme'),'light');
  await mobile.locator('#auto').tap();
  await mobile.waitForSelector('html[data-theme=dark]');
  await mobile.evaluate(() => window.scrollTo(0,0));
  const menu = mobile.locator('#menu'), nav = mobile.locator('#nav');
  const links = nav.locator('a');
  async function checkMenu(open) {
    assert.equal(await menu.getAttribute('aria-expanded'),String(open));
    assert.equal(await nav.isVisible(),open);
  }
  for (const width of [390,320,430,800]) {
    await mobile.setViewportSize({width,height:665});
    assert(await mobile.evaluate(() => document.documentElement.scrollWidth <= innerWidth), "page overflow at "+width);
    await checkMenu(false);
    await menu.tap();
    await checkMenu(true);
    if (process.env.SCREENSHOTS && width === 390) {
      await mobile.screenshot({path:process.env.SCREENSHOTS+'/menu.png'});
    }
    const panel = await nav.boundingBox();
    const items = await links.evaluateAll(nodes => nodes.map(a => a.getBoundingClientRect().toJSON()));
    assert.equal(items.length,5);
    let bottom = panel.y;
    for (const item of items) {
      assert(item.top >= bottom && item.bottom <= panel.y + panel.height,
        `Menu at ${width}px has height ${panel.height}px and a link ending ${item.bottom-panel.y}px below its top`);
      assert(item.height >= 44,`Tap target at ${width}px is only ${item.height}px tall`);
      bottom = item.bottom;
    }
    await menu.tap();
    await checkMenu(false);
  }
  await mobile.setViewportSize({width:390,height:665});
  for (const link of await links.all()) {
    await menu.tap();
    const target = await link.getAttribute('href');
    await link.tap();
    await checkMenu(false);
    assert.equal(new URL(mobile.url()).hash,target);
    await mobile.locator(target).waitFor({state:'visible'});
  }
  await menu.tap();
  await mobile.touchscreen.tap(200,425);
  await checkMenu(false);
  await menu.tap();
  await links.first().focus();
  await mobile.keyboard.press('ArrowDown');
  assert(await links.nth(1).evaluate(a => a === document.activeElement));
  await mobile.keyboard.press('Escape');
  await checkMenu(false);
  assert(await menu.evaluate(button => button === document.activeElement));
  await mobile.setViewportSize({width:667,height:265});
  await menu.tap();
  assert(await nav.evaluate(el => el.scrollHeight > el.clientHeight && el.getBoundingClientRect().bottom <= innerHeight));
  await links.last().tap();
  await checkMenu(false);
  await menu.tap();
  await mobile.setViewportSize({width:900,height:400});
  await menu.waitFor({state:'hidden'});
  assert(await nav.isVisible());
  await mobile.setViewportSize({width:390,height:665});
  await mobile.waitForSelector('#menu[aria-expanded="false"]');
  await checkMenu(false);
  await mobile.close();
  const page = await browser.newPage({viewport:{width:1440,height:960}});
  page.setDefaultTimeout(8000);
  page.on('pageerror',e => console.error(e.message));
  page.on('console',msg => { if (msg.type()==='error') console.error(msg.text().slice(0,200)); });
  const click = name => page.getByRole('button',{name,exact:true}).click();
  const ready = async () => {
    await page.waitForFunction(() => /成功|失败/.test(document.querySelector('#status').textContent),null,{timeout:32000});
    assert.equal(await page.isVisible('#error') ? await page.textContent('#error') : '','');
  };
  await page.emulateMedia({colorScheme:'light',reducedMotion:'reduce'});
  await page.goto(url);
  await ready();
  const capture = name => process.env.SCREENSHOTS && page.screenshot({path:process.env.SCREENSHOTS+'/'+name+'.png'});
  await capture('home');
  const routes = page.locator('nav.du-navigation .du-destination');
  assert.equal(await routes.count(),5);
  assert.equal(await routes.first().getAttribute('aria-current'),'location');
  await routes.first().focus();
  await page.keyboard.press('End');
  assert(await routes.last().evaluate(a => a === document.activeElement));
  await page.keyboard.press('Home');
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('Enter');
  await page.waitForURL('**/#playground');
  await page.waitForSelector('nav a[aria-current=location][href="#playground"]');
  await page.goBack();
  await page.waitForSelector('nav a[aria-current=location][href="#home"]');
  const theme = () => page.locator('html').getAttribute('data-theme');
  assert.equal(await theme(),'light');
  await page.emulateMedia({colorScheme:'dark'});
  await page.waitForSelector('html[data-theme=dark]');
  await page.evaluate(() => new Promise((resolve,reject) => {
    const img = new Image();
    img.onload = resolve;
    img.onerror = reject;
    img.src = 'night.png';
  }));
  await capture('night');
  await click('切换到浅色');
  assert.equal(await theme(),'light');
  await page.reload();
  await ready();
  assert.equal(await theme(),'light');
  await page.locator('#playground').evaluate(el => el.scrollIntoView({behavior:'instant'}));
  await capture('playground');
  await click('Zoom in');
  assert.equal(await page.textContent('[aria-label="Reset zoom"]'),'1.5×');
  const points = () => page.locator('#demo polygon').first().getAttribute('points');
  const before = await points();
  await click('切换到深色');
  await page.locator('#playground').evaluate(el => el.scrollIntoView({behavior:'instant'}));
  await capture('night-editor');
  assert.equal(await points(),before);
  assert.equal(await page.textContent('[aria-label="Reset zoom"]'),'1.5×');
  await page.locator('#demo .du-graphic>svg').scrollIntoViewIfNeeded();
  const box = await page.locator('#demo .du-graphic>svg').boundingBox();
  await page.mouse.move(box.x+box.width/2,box.y+100);
  await page.mouse.down();
  await page.mouse.move(box.x+box.width/3,box.y+100,{steps:8});
  await page.mouse.up();
  assert.notEqual(await points(),before);
  await page.mouse.move(box.x+box.width*0.52,box.y+80);
  assert(await page.locator('#demo .du-chart-tip').isVisible());
  await click('Reset zoom');
  for (const sample of ['堆叠柱图','自定义图层','阅读进度']) {
    await click(sample);
    await ready();
  }
  const saved = page.getByRole('switch',{name:'收藏'});
  assert.equal(await saved.getAttribute('data-appearance'),'plain');
  assert.equal(await page.getByRole('radio',{name:'未读',exact:true}).getAttribute('data-appearance'),'outlined');
  assert.equal(await page.getByRole('button',{name:'再读 10 页'}).getAttribute('data-appearance'),'filled');
  await saved.click();
  await page.waitForSelector('#demo [role=switch][aria-checked=true]');
  await page.getByRole('radio',{name:'在读',exact:true}).click();
  await page.waitForSelector('#demo [role=progressbar][aria-valuenow="50"]');
  await click('再读 10 页');
  await page.waitForSelector('#demo [role=progressbar][aria-valuenow="60"]');
  assert.equal(await saved.getAttribute('aria-checked'),'true');
  await capture('controls');
  await page.getByRole('radio',{name:'已读',exact:true}).click();
  await page.getByRole('button',{name:'已读完'}).waitFor();
  assert(await page.getByRole('button',{name:'已读完'}).isDisabled());
  await page.setViewportSize({width:320,height:710});
  assert(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth));
  assert(await page.locator('#output').evaluate(el => el.scrollWidth <= el.clientWidth));
  await page.setViewportSize({width:1440,height:960});
  await click('计数器');
  await ready();
  await click('加一');
  await page.locator('#demo').getByText('1',{exact:true}).waitFor();
  await page.fill('#source',(await page.inputValue('#source')).replace('加一','增量'));
  await click('切换到浅色');
  await click('趋势图');
  await ready();
  await click('计数器');
  await ready();
  assert((await page.inputValue('#source')).includes('增量'));
  await click('运行');
  await ready();
  await click('增量');
  await page.locator('#demo').getByText('1',{exact:true}).waitFor();
  await page.fill('#source','bad syntax');
  await click('运行');
  await page.waitForSelector('#error',{timeout:32000});
  assert.match(await page.textContent('#error'),/main.mbt/);
  await click('恢复示例');
  await ready();
  await page.locator('#gallery button').last().click();
  await ready();
  await page.locator('#demo').getByText('峰值',{exact:true}).waitFor();
  const band = page.locator('#demo polygon').first();
  assert(await band.getAttribute('clip-path'));
  for (let step = 0; step < 4; step++) await click('Zoom in');
  assert(await band.isVisible());
  await click('Reset zoom');
  await click('展开预览');
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('.expanded').count(),0);
  await click('趋势图');
  await ready();
  await click('响应式布局');
  await ready();
  const card = page.locator('#demo [data-du-node=row]');
  await page.waitForSelector('#demo .du-vertical');
  await click('登船');
  await page.locator('#demo').getByText('到访 1 次').waitFor();
  const checkArt = file => page.waitForFunction(path => {
    const img = document.querySelector('#demo img');
    return img.complete && img.naturalWidth && img.currentSrc.endsWith('/'+path);
  },file);
  await checkArt('day.png');
  await click('切换到深色');
  await checkArt('night.png');
  await click('切换到浅色');
  await checkArt('day.png');
  await capture('flow');
  await click('展开预览');
  await page.waitForSelector('#demo [data-du-node=row]:not(.du-vertical)');
  assert.equal(await card.evaluate(el => getComputedStyle(el).flexDirection),'row');
  await click('登船');
  await page.locator('#demo').getByText('到访 2 次').waitFor();
  await page.keyboard.press('Escape');
  await page.fill('#source',(await page.inputValue('#source')).replace('登船','出发'));
  await click('运行');
  await ready();
  await click('出发');
  await page.locator('#demo').getByText('到访 1 次').waitFor();
  await page.locator('#features').evaluate(el => el.scrollIntoView({behavior:'instant'}));
  await capture('features');
  await page.setViewportSize({width:390,height:844});
  await page.waitForSelector('#features .du-vertical');
  await capture('features-mobile');
  await page.evaluate(() => window.scrollTo({top:0,behavior:'instant'}));
  await capture('mobile');
  await click('切换到深色');
  await capture('mobile-night');
  assert(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth));
  await page.setViewportSize({width:1440,height:960});
  await page.locator('#examples').evaluate(el => el.scrollIntoView({behavior:'instant'}));
  const tops = await page.locator('#gallery > section').evaluateAll(nodes => nodes.map(n => n.getBoundingClientRect().top));
  assert.equal(tops.length,3);
  assert.equal(new Set(tops).size,1);
  await capture('gallery');
  await page.evaluate(() => window.scrollTo(0,document.body.scrollHeight));
  await capture('examples');
  console.log('Theme, drafts, examples, navigation, zoom, pan, events, compiler and mobile layout passed');
} finally {
  await browser?.close();
  server.close();
}
