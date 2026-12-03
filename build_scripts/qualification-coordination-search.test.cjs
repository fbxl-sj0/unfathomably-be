/*
 * Unfathomably coordination discovery qualification
 * File: qualification-coordination-search.test.cjs
 * Purpose: Exercise the actual workflow locators against a real browser DOM.
 * Responsibilities: distinguish hydrated posts from collapsed metadata and
 * open only the selected native controls through their visible summary.
 * This file does not start application services or publish federation data.
 */

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const { chromium } = require('playwright');

const moduleFixture = { exports: {} };
vm.runInNewContext(fs.readFileSync(path.join(__dirname, 'unfathomably-coordination-workflow-browser.cjs'), 'utf8'), {
  module: moduleFixture,
  exports: moduleFixture.exports,
  require: () => ({}),
  process: { env: {} },
  URL,
  console,
});
const { coordinationSearchResult, openCoordinationDetails } = moduleFixture.exports;

test('coordination discovery uses visible posts and intentional detail disclosure', async (t) => {
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.setContent(`
      <section id="worlds-search">
        <div data-testid="status"><div data-id="wrong"><div role="link">Drill offer</div></div></div>
        <div data-testid="status"><div data-id="correct"><div role="link">Drill offer</div></div></div>
        <details><summary>Catalogue details</summary><article>Drill offer</article></details>
      </section>
      <section id="coordination">
        <details id="other"><summary>Other offer details</summary><article>Other offer</article></details>
        <details id="selected"><summary>Offer and request details</summary><article>Drill offer<button>Save offer</button></article></details>
      </section>`);
    const audit = {
      requireVisibleControl: async (_label, locator) => assert.equal(await locator.isVisible(), true),
    };

    await t.test('selects the visible hydrated post with the exact identity', async () => {
      const result = coordinationSearchResult(page, 'correct', 'Drill offer');
      assert.equal(await result.isVisible(), true);
      assert.equal(await result.locator('[data-id]').getAttribute('data-id'), 'correct');
      assert.equal(await page.locator('#worlds-search article').isVisible(), false);
    });
    await t.test('does not accept another post with the same title', async () => {
      assert.equal(await coordinationSearchResult(page, 'missing', 'Drill offer').count(), 0);
    });
    await t.test('opens only the owning details through its visible summary', async () => {
      const card = page.locator('#selected article');
      await openCoordinationDetails(card, audit);
      assert.equal(await card.getByRole('button', { name: 'Save offer' }).isVisible(), true);
      assert.equal(await page.locator('#other').getAttribute('open'), null);
    });
    await t.test('leaves already-open details open', async () => {
      const card = page.locator('#selected article');
      await openCoordinationDetails(card, audit);
      assert.equal(await card.isVisible(), true);
    });
    await t.test('waits for a result that arrives after the disclosure check starts', async () => {
      const card = page.locator('#delayed article');
      const opening = openCoordinationDetails(card, audit);
      await page.evaluate(() => {
        const details = document.createElement('details');
        details.id = 'delayed';
        details.innerHTML = '<summary>Offer and request details</summary><article>Late offer</article>';
        document.body.append(details);
      });
      await opening;
      assert.equal(await card.isVisible(), true);
    });
    await t.test('accepts an attached fallback article without disclosure controls', async () => {
      await page.evaluate(() => {
        const article = document.createElement('article');
        article.id = 'fallback';
        article.textContent = 'Unhydrated offer';
        document.body.append(article);
      });
      const card = page.locator('#fallback');
      await openCoordinationDetails(card, audit);
      assert.equal(await card.isVisible(), true);
    });
  } finally {
    await browser.close();
  }
});

/* end of qualification-coordination-search.test.cjs */
