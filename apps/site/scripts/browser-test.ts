// Browser smoke test of the Mission Control docs site. `moonx scripts/site.mbtx test` serves the
// built `_site/` with `scripts/serve-site.mbtx --no-watch --port 4174`, gives the origin in
// SITE_ORIGIN and the base path of the tree in SITE_BASE, and runs this file with the pinned Node.
import { existsSync, readFileSync } from 'node:fs';
import { chromium, type Page } from 'playwright';

const origin = process.env.SITE_ORIGIN ?? 'http://127.0.0.1:4174';
const base = process.env.SITE_BASE ?? '/mission-control/';
const site = `${origin}${base}`;
const overview = `${site}docs/design/overview/`;
const failures: string[] = [];
const check = (ok: boolean, message: string) => {
  if (!ok) failures.push(message);
};

// The server compiles its script before it listens, so wait for the first answer.
async function waitForSite(timeoutMs: number) {
  const end = Date.now() + timeoutMs;
  while (Date.now() < end) {
    try {
      if ((await fetch(site)).ok) return;
    } catch {
      // Not listening yet.
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  throw new Error(`${site} did not answer in ${timeoutMs} ms`);
}

async function searchFor(page: Page, query: string) {
  await page.fill('#search-input', query);
  await page.waitForSelector('#site-search .search-results:not([hidden]) li', { timeout: 5000 });
}

const pathAndHash = (url: string | URL) => {
  const u = new URL(url);
  return u.pathname + u.hash;
};

// Git can write CR LF in a checkout on Windows.
const readText = (path: string) => readFileSync(path, 'utf8').replaceAll('\r\n', '\n');

// The stages of the built-in product lifecycle in order, with each gate between its two stages.
function lifecycleSteps() {
  const source = readText('pkgs/knowledge/workflows/builtin.mbt');
  const start = source.indexOf('#|workflow: product-lifecycle-v1\n');
  const text = source.slice(start, source.indexOf('\n\n', start)).replace(/^ *#\|/gm, '');
  const part = (key: string) => text.split(new RegExp(`^${key}:\n`, 'm'))[1]?.split(/^\S/m)[0] ?? '';
  const stages = [...part('stages').matchAll(/^  - id: (\S+)\n    label: (.+)$/gm)];
  const gates = [...part('transitions').matchAll(/^  - \{ from: (\S+), to: \S+, gate: (\S+) \}$/gm)];
  // These patterns know one form of YAML. An entry in a different form must not disappear.
  check(stages.length > 0 && stages.length === (part('stages').match(/^  - /gm) ?? []).length, 'the test reads each stage');
  check(gates.length === (part('transitions').match(/\bgate:/g) ?? []).length, 'the test reads each gate');
  return stages.flatMap(([, id, label]) => [
    label,
    ...gates.filter(([, from]) => from === id).map(([, , gate]) => `${gate[0].toUpperCase()}${gate.slice(1)} gate`),
  ]);
}

await waitForSite(180_000);
// The commands in the installation section of the landing page.
const installation = 'mise use -g github:moonrockz/mission-control\nmission-control web .';

const browser = await chromium.launch();
const errors: string[] = [];
try {
  const page = await browser.newPage();
  page.on('pageerror', (e) => errors.push(`${page.url()}: ${e.message}`));

  await page.goto(site);
  check((await page.title()) === 'Mission Control', 'the landing page title is "Mission Control"');
  const { packages, site_url: publicRoot } = JSON.parse(readText('site/site.json')) as {
    packages: string[];
    site_url: string;
  };
  const manifest = await page.request.get(site + 'versions.json');
  const versions = manifest.ok() ? await manifest.json() : null;
  if (process.env.SITE_ASSEMBLED === 'true') check(!!versions, 'the assembled site has versions.json');
  const assets = base + (versions?.latest ? 'homepage/' : 'assets/');
  if (versions?.latest) {
    const canonical = await page.locator('link[rel="canonical"]').evaluateAll((links) =>
      links.map((link) => link.getAttribute('href')),
    );
    check(canonical.length === 1 && canonical[0] === publicRoot, 'only the public root is canonical');
    check((await page.locator('.version-banner').innerText()).trim() === '', 'the homepage has no version warning');
    const selected = page.getByRole('combobox', { name: 'Docs version' });
    check((await selected.inputValue()) === 'latest', 'the root uses stable documentation');
    const choices = [['next', 'next/'], ['latest', 'latest/'], [versions.latest, `v/${versions.latest}/`]];
    for (const [choice, path] of choices) {
      await selected.selectOption(choice);
      await page.waitForURL(site + path);
      check((await selected.inputValue()) === choice, 'the version selector opens ' + path);
    }
    await page.goto(site);
    for (const route of ['docs/', 'api/']) {
      check((await page.locator(`.site-links a[href="${base}${route}"]`).count()) === 1, 'stable header link to ' + route);
    }
    const stableIndex = await page.request.get(site + 'latest/search-index.json');
    const rootIndex = await page.request.get(site + 'search-index.json');
    check(stableIndex.ok() && (await rootIndex.body()).equals(await stableIndex.body()), 'root search uses the release index');
  }

  // Landing and branding belong to Mission Control, including the API-index adapter.
  check((await page.locator('h1').count()) === 1, 'the landing page has one main heading');
  check(
    (await page.locator('#landing-title').innerText()).startsWith('Follow one idea'),
    'the landing headline is present',
  );
  check(
    (await page.locator('.mc-install pre code').innerText()) === installation,
    'installation shows the mise command and opens the app',
  );
  const brand = page.locator('.site-header .brand');
  check((await brand.innerText()).trim() === 'Mission Control', 'the brand has one accessible project title');
  check((await brand.locator('img').getAttribute('alt')) === '', 'the adjacent header icon is decorative');
  for (const selector of ['.brand img', '.mc-art img']) {
    await page.locator(selector).evaluate((img: HTMLImageElement) => img.decode());
    const src = await page.locator(selector).getAttribute('src');
    check(src?.startsWith(assets) === true, selector + ' uses the active assets');
  }
  const favicon = await page.locator('link[rel="icon"]').getAttribute('href');
  check(favicon === assets + 'brand/favicon.ico', 'the favicon follows the active tree');
  check((await page.locator('link[rel="stylesheet"]').last().getAttribute('href')) === assets + 'landing.css',
    'the homepage loads its own stylesheet');
  check(await page.evaluate(async () => (await document.fonts.load('800 32px Gabarito')).length > 0),
    'the landing font loads');
  check((await page.request.get(origin + favicon)).ok(), 'the favicon is served');
  const published = await (await page.request.get(site)).text();
  check(!published.includes('mission-control-route://'), 'no compatibility marker reaches published HTML');
  check((await page.request.get(site + 'docs/assets/brand/')).status() === 404, 'brand notes are not documentation pages');

  const apiAction = page.locator('.mc-home').getByRole('link', { name: 'API reference', exact: true });
  check((await apiAction.getAttribute('href')) === base + 'api/', 'the API action points to the generated index');
  await apiAction.click();
  check(new URL(page.url()).pathname === base + 'api/', 'the landing API action navigates');

  // The landing page keeps the way to each part, and each link of the site stays in its version.
  await page.goto(site);
  const landingLinks = await page
    .locator('.mc-home a')
    .evaluateAll((links) => links.map((link) => link.getAttribute('href')!));
  const previews = await page.locator('.mc-preview a').evaluateAll((links) =>
    links.map((link) => ({ href: link.getAttribute('href'), label: link.parentElement!.innerText })),
  );
  if (versions?.latest) {
    const review = 'docs/guides/review-documents/';
    const released = readText('_site/latest/' + review + 'index.html').includes('id="delivery-checks"');
    const section = released ? '#delivery-checks' : '#decision-and-dry-in-review';
    const deliver = page.locator('.mc-step').filter({ has: page.getByText('Deliver', { exact: true }) });
    check((await deliver.locator(`.mc-more[href="${base}${review}${section}"]`).count()) === 1,
      'Deliver links to the release guide section');
    const preview = publicRoot + 'next/' + review + '#delivery-checks';
    check((await deliver.locator(`.mc-preview a[href="${preview}"]`).count()) === (released ? 0 : 1),
      'Deliver links to the unreleased Delivery checks screen only while the release uses the old name');
    for (const [name, guide] of [['home', 'home/'], ['review', 'review-documents/']]) {
      const changed = ['light', 'dark', 'phone-light', 'phone-dark'].some((variant) => {
        const path = `assets/front-page/${name}-${variant}.webp`;
        const released = '_site/latest/' + path;
        return !existsSync(released) || !readFileSync(released).equals(readFileSync('_site/next/' + path));
      });
      check(previews.some((p) => p.href === publicRoot + 'next/docs/guides/' + guide) === changed,
        name + ' picture has a preview guide only when it differs from the release');
    }
  }
  for (const route of [
    'docs/',
    'api/',
    ...packages.map((name) => `docs/packages/${name}/`),
    ...['getting-started', 'web-ui', 'desktop', 'project-commands', 'validate-knowledge', 'okf-and-openspec'].map(
      (name) => `docs/guides/${name}/`,
    ),
  ]) {
    check(landingLinks.includes(base + route), 'landing links to ' + route);
  }
  for (const href of new Set(landingLinks)) {
    if (href.startsWith('https://github.com/moonrockz/mission-control/')) continue;
    if (href.startsWith('#')) {
      check((await page.locator(href).count()) === 1, 'landing anchor resolves: ' + href);
      continue;
    }
    const preview = previews.find((item) => item.href === href);
    if (preview) {
      check(versions?.latest && preview.label.includes('Unreleased preview') &&
        href.startsWith(publicRoot + 'next/docs/guides/'), 'preview links to a development guide: ' + href);
    } else {
      check(href.startsWith(base) && !href.startsWith(base + 'next/'), 'landing link stays in the active tree: ' + href);
    }
    // Resolve public preview URLs against this build before it goes live.
    const reply = await page.request.get(origin + pathAndHash(new URL(href, site)));
    check(reply.ok(), 'landing link resolves: ' + href);
    const anchor = href.split('#')[1];
    if (anchor) check((await reply.text()).includes(`id="${anchor}"`), 'landing link has its section: ' + href);
  }

  // Each step of the story has a guide of this version, or the mark of a planned step.
  const steps = await page.locator('.mc-step').evaluateAll((all) =>
    all.map((step) => ({
      name: step.querySelector('.mc-step-name')!.firstChild!.textContent!.trim(),
      guides: [...step.querySelectorAll('.mc-more')].map((link) => link.getAttribute('href')!),
      marked: step.querySelector('.mc-soon')?.textContent === 'Not released yet',
      awaited: step.querySelector('.mc-soon')?.getAttribute('data-guide') ?? '',
      titled: step.querySelector('.mc-seen h4')?.textContent === 'What is checked here',
      checks: [...step.querySelectorAll('.mc-checks li')].map((item) => item.textContent!),
      noGate: /\bno gate\b/.test(step.querySelector('.mc-seen')?.textContent ?? ''),
    })),
  );
  const lifecycle = lifecycleSteps();
  check(
    JSON.stringify(steps.map((step) => step.name)) === JSON.stringify(lifecycle),
    `the story has the steps ${lifecycle.join(', ')}, not ${steps.map((step) => step.name).join(', ')}`,
  );
  const isReleased = (route: string) => {
    let text: string;
    try {
      text = readText(route.slice(base.length).split('#')[0].replace(/\/$/, '.md'));
    } catch {
      return false;
    }
    const frontMatter = text.match(/^---\n([^]*?)\n---\n/)?.[1];
    check(frontMatter !== undefined, `the guide ${route} has front matter`);
    return !/^status:\s*proposed\s*$/m.test(frontMatter ?? '');
  };
  for (const { name, guides, marked, awaited, titled, checks, noGate } of steps) {
    check(titled && checks.length > 0 !== noGate, `the step ${name} says what is checked, or that it has no gate`);
    check(marked !== guides.length > 0, `the step ${name} has a link to a guide or the mark, and not both`);
    for (const guide of guides) check(isReleased(guide), `the guide of the step ${name} is there and not proposed`);
    if (marked) {
      check(awaited.startsWith('/docs/'), `the mark of the step ${name} names the guide that it waits for`);
      check(!isReleased(base + awaited.slice(1)), `the step ${name} has a mark, but its guide is there`);
    }
  }
  const refined = steps.find((step) => step.name === 'Refine')?.checks.join(' ') ?? '';
  for (const word of ['requirement', 'score', 'plan']) check(refined.includes(word), 'Refine checks: ' + word);

  // The landing and docs use the shared Smithy palettes, including readable text and controls.
  // The colors of a theme come from the stored choice, or from the system when nothing is stored.
  const palettes = {
    light: ['#f9fafb', '#ffffff', '#111827', '#4f46e5'],
    dark: ['#0f1014', '#17181f', '#e5e7eb', '#a5b4fc'],
  };
  for (const [shown, stored, system] of [
    ['light', 'light', 'dark'],
    ['dark', 'dark', 'light'],
    ['light', null, 'light'],
    ['dark', null, 'dark'],
  ] as const) {
    const palette = palettes[shown];
    const theme = `${shown} (${stored ? 'stored' : 'system'})`;
    await page.emulateMedia({ colorScheme: system });
    await page.evaluate((t) => (t ? localStorage.setItem('site-theme', t) : localStorage.removeItem('site-theme')), stored);
    for (const route of ['', 'docs/design/overview/']) {
      await page.goto(site + route);
      const tokens = await page.evaluate(() =>
        ['--page-bg', '--surface', '--page-fg', '--accent'].map((name) =>
          getComputedStyle(document.documentElement).getPropertyValue(name).trim().toLowerCase(),
        ),
      );
      check(JSON.stringify(tokens) === JSON.stringify(palette), theme + ' palette applies to ' + route);
      const contrasts = await page.evaluate(
        (selectors) => {
          const rgba = (color: string) => color.match(/[\d.]+/g)!.map(Number);
          const luminance = (color: string) => {
            const linear = rgba(color)
              .slice(0, 3)
              .map((value) => {
                value /= 255;
                return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
              });
            return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722;
          };
          const contrast = (a: string, b: string) => {
            const x = luminance(a),
              y = luminance(b);
            return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
          };
          const background = (element: Element): string => {
            const color = getComputedStyle(element).backgroundColor;
            const values = rgba(color);
            if (values.length === 3 || values[3] === 1) return color;
            return element.parentElement ? background(element.parentElement) : 'rgb(255,255,255)';
          };
          const opacity = (element: Element | null): number =>
            element ? Number(getComputedStyle(element).opacity) * opacity(element.parentElement) : 1;
          return selectors.flatMap((selector) =>
            [...document.querySelectorAll(selector)].map((element) => ({
              selector,
              text: contrast(getComputedStyle(element).color, background(element)),
              clear:
                (element as HTMLElement).checkVisibility({ opacityProperty: true, visibilityProperty: true }) &&
                opacity(element) === 1,
              words: element.textContent!.trim().slice(0, 30),
            })),
          );
        },
        route === ''
          ? [
              '.mc-home :is(h1, h2, h3, h4, p, li, dt, dd, a, span, strong, code)',
            ]
          : ['.brand', '.docs-article p', '.docs-sidebar a'],
      );
      for (const sample of contrasts) {
        check(
          sample.text >= 4.5,
          theme + ' text contrast of "' + sample.words + '": ' + sample.text.toFixed(2),
        );
        if (route === '') check(sample.clear, theme + ' text is not transparent: ' + sample.words);
      }
      if (route === '') {
        // The browser does not load the hidden picture of the other theme, so only the visible one decodes.
        const shots = page.locator('.mc-shot img:visible');
        const pictures: string[] = [];
        for (const shot of await shots.all()) {
          await shot.scrollIntoViewIfNeeded();
          await shot.evaluate((img: HTMLImageElement) => img.decode());
          pictures.push((await shot.getAttribute('src'))!);
        }
        check(
          JSON.stringify(pictures) ===
            JSON.stringify(['home', 'review'].map((name) => `${assets}front-page/${name}-${shown}.webp`)),
          theme + ' shows its own pictures of the app: ' + pictures.join(', '),
        );
        await page.getByRole('link', { name: 'Read the docs', exact: true }).focus();
        await page.keyboard.press('Shift+Tab');
        await page.keyboard.press('Tab');
        const focus = await page.locator(':focus-visible').evaluate((element) => {
          const style = getComputedStyle(element);
          const rgb = (color: string) => color.match(/[\d.]+/g)!.slice(0, 3).map(Number);
          const lum = (color: string) => {
            const values = rgb(color).map((v) => {
              v /= 255;
              return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
            });
            return values[0] * 0.2126 + values[1] * 0.7152 + values[2] * 0.0722;
          };
          const a = lum(style.outlineColor),
            b = lum(getComputedStyle(document.body).backgroundColor);
          return {
            width: parseFloat(style.outlineWidth),
            style: style.outlineStyle,
            contrast: (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05),
          };
        });
        check(
          focus.width >= 2 && focus.style !== 'none' && focus.contrast >= 3,
          theme + ' keyboard focus is visible',
        );
      }
    }
  }
  await page.emulateMedia({ colorScheme: null });
  await page.goto(site);

  // Search: Enter and a click open the first result, and a query without a match says so.
  await searchFor(page, 'layer');
  const first = await page.locator('.search-results li a').first().getAttribute('href');
  check(first !== null && first.startsWith(base), `the first result for "layer" is below ${base}: ${first}`);
  await page.press('#search-input', 'Enter');
  await page.waitForURL((url) => pathAndHash(url) === first, { timeout: 5000 }).catch(() => {});
  check(pathAndHash(page.url()) === first, `Enter opens the first result ${first}, not ${page.url()}`);
  await page.goto(site);
  await searchFor(page, 'layer');
  await page.locator('.search-results li a').first().click();
  await page.waitForURL((url) => pathAndHash(url) === first, { timeout: 5000 }).catch(() => {});
  check(pathAndHash(page.url()) === first, `a click opens the first result ${first}, not ${page.url()}`);
  await page.goto(site);
  await searchFor(page, 'zzzqqq');
  check((await page.textContent('.search-empty')) === 'No results', 'a query without a match shows "No results"');

  // Theme: the control cycles system, light, dark, and a stored choice paints from the start.
  const toggle = page.locator('.theme-toggle');
  const themes: string[][] = [];
  for (const theme of ['system', 'light', 'dark']) {
    await page
      .waitForSelector(`.theme-toggle[aria-label="Theme: ${theme}"]`, { timeout: 2000 })
      .catch(() => {});
    themes.push([
      (await toggle.getAttribute('aria-label')) ?? '',
      await page.evaluate(() => document.documentElement.dataset.theme ?? 'system'),
    ]);
    await toggle.click();
  }
  check(
    JSON.stringify(themes) ===
      JSON.stringify([
        ['Theme: system', 'system'],
        ['Theme: light', 'light'],
        ['Theme: dark', 'dark'],
      ]),
    `the theme control cycles system, light, dark: ${JSON.stringify(themes)}`,
  );
  await page.evaluate(() => localStorage.setItem('site-theme', 'dark'));
  await page.goto(`${site}docs/`, { waitUntil: 'commit' });
  await page.waitForSelector('link[rel="stylesheet"]', { state: 'attached' });
  check(
    (await page.evaluate(() => document.documentElement.dataset.theme)) === 'dark',
    'a stored dark theme is set before the stylesheet loads',
  );
  await page.evaluate(() => localStorage.removeItem('site-theme'));

  // The Architecture overview: a Mermaid SVG diagram and a layer stack.
  await page.goto(overview);
  check((await page.locator('figure.diagram svg').count()) > 0, 'the Architecture overview has a diagram as an SVG');
  check((await page.locator('figure.layer-stack').count()) > 0, 'the Architecture overview has a layer stack');

  // The feed.
  const feed = await page.request.get(`${site}articles/atom.xml`);
  check(feed.ok(), 'the Atom feed is served');
  const parsed = await page.evaluate(
    (xml) => !new DOMParser().parseFromString(xml, 'application/xml').querySelector('parsererror'),
    await feed.text(),
  );
  check(parsed, 'the Atom feed parses as XML');

  // No horizontal scroll on a phone.
  const phone = await browser.newPage({ viewport: { width: 390, height: 844 } });
  phone.on('pageerror', (e) => errors.push(`${phone.url()}: ${e.message}`));
  for (const path of ['', 'docs/design/overview/']) {
    await phone.goto(`${site}${path}`);
    check(
      await phone.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
      `${base}${path} has no horizontal scroll at 390 px`,
    );
    if (path !== '') continue;
    const order = await phone.locator('.mc-step').evaluateAll((all) =>
      all.map(
        (step) =>
          step.querySelector('.mc-record')!.getBoundingClientRect().top >=
          step.querySelector('.mc-say')!.getBoundingClientRect().bottom,
      ),
    );
    check(order.length > 0 && order.every(Boolean), 'at 390 px the record of each step is below its text');
    for (const colorScheme of ['dark', 'light'] as const) {
      await phone.emulateMedia({ colorScheme });
      for (const name of ['home', 'review']) {
        const closeUp = phone.locator(`.mc-shot img[src*="/${name}-"]:visible`);
        await closeUp.scrollIntoViewIfNeeded();
        await closeUp.evaluate((img: HTMLImageElement) => img.decode());
        check(
          (await closeUp.evaluate((img: HTMLImageElement) => img.currentSrc)) ===
            `${origin}${assets}front-page/${name}-phone-${colorScheme}.webp`,
          `at 390 px the picture ${name} shows its ${colorScheme} close-up`,
        );
      }
    }
    // Include the first width where the record sits beside the story.
    for (const width of [320, 390, 641, 1024]) {
      await phone.setViewportSize({ width, height: 844 });
      const wide = await phone.evaluate(() => {
        document.documentElement.style.fontSize = '200%';
        return document.documentElement.scrollWidth - innerWidth;
      });
      check(wide <= 0, `with text of 200% the landing page has no horizontal scroll at ${width} px, not ${wide} px more`);
      if (width === 320) {
        // Exercise long words in the checklists even with a narrow system font.
        const spacing = await phone.addStyleTag({ content: '.mc-checks { letter-spacing: 0.12em; }' });
        const fits = await phone.locator('.mc-checks').evaluateAll((lists) =>
          lists.every((list) => list.scrollWidth <= list.clientWidth),
        );
        check(fits, 'at 320 px with 200% text and increased letter spacing, each checklist fits its column');
        await spacing.evaluate((style) => style.remove());
      }
    }
    await phone.setViewportSize({ width: 390, height: 844 });
  }
  await phone.close();

  // The keyboard reaches each link of the landing page in reading order, with a visible outline.
  await page.goto(site);
  const expected = await page.locator('.mc-home a').evaluateAll((links) => links.map((link) => link.textContent!.trim()));
  await page.evaluate(() => {
    const start = document.querySelector('main')!;
    start.tabIndex = -1;
    start.focus();
  });
  const visited: string[] = [];
  for (let i = 0; i < expected.length; i++) {
    await page.keyboard.press('Tab');
    const at = await page.evaluate(() => {
      const element = document.activeElement!;
      const style = getComputedStyle(element);
      return {
        name: element.textContent!.trim(),
        outlined: style.outlineStyle !== 'none' && parseFloat(style.outlineWidth) >= 2,
      };
    });
    visited.push(at.name);
    check(at.outlined, 'the keyboard focus is visible on ' + at.name);
  }
  check(JSON.stringify(visited) === JSON.stringify(expected), 'the Tab key visits the links in order: ' + visited.join(', '));

  // With reduced motion nothing on the landing page runs an animation or a transition.
  const still = await browser.newPage({ reducedMotion: 'reduce' });
  await still.goto(site);
  check(
    await still.evaluate(async () => {
      for (let y = 0; y < document.body.scrollHeight; y += innerHeight) {
        scrollTo(0, y);
        await new Promise((resolve) => requestAnimationFrame(resolve));
        if (document.getAnimations().length > 0) return false;
      }
      return true;
    }),
    'the landing page has no animation with reduced motion',
  );
  await still.close();

  // The copy button of a code block.
  const copyContext = await browser.newContext({ permissions: ['clipboard-read', 'clipboard-write'] });
  const copyPage = await copyContext.newPage();
  copyPage.on('pageerror', (e) => errors.push(`${copyPage.url()}: ${e.message}`));
  await copyPage.goto(`${site}docs/guides/getting-started/`);
  const block = copyPage.locator('.prose .code-block').first();
  const copy = block.locator('.copy-button');
  check((await copy.count()) === 1, 'a code block of the Getting started guide has one copy button');
  if ((await copy.count()) === 1) {
    check((await copy.getAttribute('data-tooltip')) === 'Copy', 'the copy button tooltip says "Copy"');
    const code = (await block.locator('code').innerText()).replace(/\n$/, '');
    await copy.click();
    await copyPage.waitForSelector('.copy-button[data-tooltip="Copied"]', { timeout: 2000 }).catch(() => {});
    check((await copy.getAttribute('data-tooltip')) === 'Copied', 'the tooltip says "Copied" after a click');
    // The clipboard of Windows ends each line with CR LF.
    const copied = (await copyPage.evaluate(() => navigator.clipboard.readText())).replaceAll('\r\n', '\n');
    check(copied === code, 'the copy button puts the text of the code block on the clipboard');
  }
  await copyContext.close();

  // Without JavaScript the landing and docs pages keep their content, sidebar and plain links.
  const plain = await browser.newContext({ javaScriptEnabled: false });
  const plainPage = await plain.newPage();
  await plainPage.goto(site);
  check((await plainPage.locator('#landing-title').count()) === 1, 'without JavaScript the landing content shows');
  check((await plainPage.locator('.mc-art img').count()) === 1, 'without JavaScript the mascot shows');
  const textOf = (from: Page) =>
    from
      .locator('.mc-home :is(h1, h2, h3, h4, p, li, dt, dd, a, pre)')
      .evaluateAll((all) => all.filter((e) => e.checkVisibility({ visibilityProperty: true })).map((e) => e.textContent));
  await page.goto(site);
  const withScript = await textOf(page);
  check(
    withScript.length > 0 && JSON.stringify(await textOf(plainPage)) === JSON.stringify(withScript),
    'without JavaScript the landing page shows the same text',
  );
  check((await plainPage.locator('.mc-shot img:visible').count()) === 2, 'without JavaScript the pictures show');
  check(
    (await plainPage.locator('.mc-install pre code').innerText()) === installation,
    'without JavaScript installation text shows',
  );
  await plainPage.locator('.mc-home').getByRole('link', { name: 'API reference', exact: true }).click();
  check(new URL(plainPage.url()).pathname === base + 'api/', 'without JavaScript the API action navigates');
  await plainPage.goto(overview);
  check((await plainPage.locator('.docs-sidebar a').count()) > 0, 'without JavaScript the sidebar has links');
  check((await plainPage.locator('.docs-article h1').count()) === 1, 'without JavaScript the content shows');
  await plainPage.locator('.site-links a', { hasText: 'Articles' }).click();
  check(new URL(plainPage.url()).pathname === `${base}articles/`, 'without JavaScript a main link navigates');
  await plainPage.locator('.site-links a', { hasText: 'Releases' }).click();
  check(new URL(plainPage.url()).pathname === base + 'releases/', 'Articles links to Releases without JavaScript');
  check(await plainPage.locator('.release-source').isVisible(), 'GitHub fallback works without JavaScript');
  await plain.close();

  // Keep CI independent of GitHub availability and of the current release numbers.
  const catalog = await browser.newPage();
  catalog.on('pageerror', (e) => errors.push(e.message));
  const api = 'https://api.github.com/repos/moonrockz/mission-control/releases';
  const fixture = (tag_name: string, body = '') => ({
    tag_name, body, published_at: '2026-01-02T00:00:00Z', assets: [{ name: 'file.zip' }],
  });
  const failure = '<!-- fast-track-status: {"format":1,"channel":"insiders","number":"7","status":"failed","failed_checks":["macOS"]} -->';
  await catalog.route(api + '?*', route => {
    const first = new URL(route.request().url()).searchParams.get('page') === '1';
    return route.fulfill({
      headers: first ? { Link: '<' + api + '?page=2>; rel="next"', 'Access-Control-Expose-Headers': 'Link' } : {},
      json: first ? [
        fixture('v1.2.0'), fixture('insiders-7', failure), fixture('insiders'), fixture('tools-v2.0.0'),
        { ...fixture('v1.3.0'), draft: true }, { ...fixture('v1.4.0'), prerelease: true },
      ] : [fixture('insiders-6'), fixture('v1.1.0'), fixture('v1.0.0'), fixture('v0.9.0'),
        { ...fixture('v1.2.1'), published_at: '2026-01-03T00:00:00Z' }, fixture('v1.2.0')],
    });
  });
  await catalog.goto(site);
  await catalog.locator('.site-links a', { hasText: 'Releases' }).click();
  const history = catalog.locator('.release-history');
  const filter = (name: string) => history.getByRole('button', { name, exact: true });
  await history.waitFor();
  check(await catalog.title() === 'Releases · Mission Control', 'Releases has a distinct title');
  check(await catalog.locator('.site-links [aria-current=page]').innerText() === 'Releases', 'Releases marked current');
  const summaryTags = (channel: string) => catalog.locator('#' + channel + ' .release-latest strong').allTextContents();
  check((await summaryTags('stable')).join() === 'v1.2.1,v1.2.0', 'only the two newest distinct releases across pages');
  check((await summaryTags('insiders')).join() === 'insiders-7,insiders-6', 'both Insiders builds appear in order');
  check(await history.locator('strong').first().innerText() === 'v1.2.1', 'timeline sorts by publication date');
  check(await history.locator('li').count() === 7, 'only distinct product builds from both pages appear');
  check((await catalog.locator('#insiders').innerText()).includes('Checks failed'), 'report failed checks');
  check((await catalog.locator('#dev').innerText()).includes('No releases yet'), 'empty channel');
  await history.locator('summary').click();
  check(await history.getByText('v0.9.0', { exact: true }).isVisible(), 'older release expands');
  await filter('Insiders').click();
  check(await filter('Insiders').getAttribute('aria-pressed') === 'true', 'active channel is announced');
  check((await history.locator('strong').allTextContents()).join() === 'insiders-7,insiders-6', 'only Insiders appear');
  check((await history.innerText()).includes('Check status unavailable'), 'legacy status stays unknown');
  check((await summaryTags('stable')).join() === 'v1.2.1,v1.2.0', 'filtering preserves both channel releases');
  await filter('Dev').click();
  check((await history.innerText()).includes('No releases yet'), 'empty channel filter');
  await filter('Stable').click();
  check(await history.locator('li').count() === 5, 'Stable shows all five versions');
  await catalog.setViewportSize({ width: 360, height: 780 });
  await filter('All').press('Enter');
  check(await history.locator('li').count() === 7, 'keyboard restores the complete history');
  check(await catalog.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'releases fit a phone');
  await catalog.route(api + '?*', route => route.fulfill({ json: [fixture('dev-1')] }));
  await catalog.reload();
  await history.waitFor();
  check((await summaryTags('dev')).join() === 'dev-1', 'a single release appears once without a placeholder');
  check((await summaryTags('stable')).length === 0, 'no releases from another channel fill a gap');
  await catalog.route(api + '?*', route => route.fulfill({ status: 403 }));
  await catalog.reload();
  await catalog.getByText('Could not load releases.', { exact: false }).waitFor();
  check(await catalog.locator('.release-source').isVisible(), 'GitHub fallback remains after a failed request');
  check(await history.isHidden(), 'unavailable data hides timeline controls');
  await catalog.close();

  // One API page: the item anchor, a source link, and a search that opens an API item.
  const apiPage = `${site}api/moonrockz/ears/`;
  await page.goto(apiPage);
  check((await page.locator('[id="LexiconError"]').count()) === 1, 'the ears API page has the #LexiconError anchor');
  check(
    (await page.locator('.api-source a[href^="https://github.com/moonrockz/mission-control/blob/"]').count()) > 0,
    'the ears API page has a source link on GitHub',
  );
  await page.goto(site);
  await searchFor(page, 'LexiconError');
  await page.press('#search-input', 'Enter');
  const apiItem = `${base}api/moonrockz/ears/#LexiconError`;
  await page.waitForURL((url) => pathAndHash(url) === apiItem, { timeout: 5000 }).catch(() => {});
  check(pathAndHash(page.url()) === apiItem, `a search for "LexiconError" opens ${apiItem}, not ${page.url()}`);

  const apiPhone = await browser.newPage({ viewport: { width: 390, height: 844 } });
  apiPhone.on('pageerror', (e) => errors.push(`${apiPhone.url()}: ${e.message}`));
  await apiPhone.goto(apiPage);
  check(
    await apiPhone.evaluate(() => document.documentElement.scrollWidth <= innerWidth),
    `${base}api/moonrockz/ears/ has no horizontal scroll at 390 px`,
  );
  await apiPhone.close();

  check(errors.length === 0, `no page errors: ${errors.join('; ')}`);
} finally {
  await browser.close();
}

if (failures.length) {
  for (const f of failures) console.error(`FAIL: ${f}`);
  process.exit(1);
}
console.log('site browser smoke test passed');
