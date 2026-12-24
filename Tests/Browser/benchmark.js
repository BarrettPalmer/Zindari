// Measures the Rows applications in installed Chrome. Prints medians as a Markdown table.
import { chromium } from "@playwright/test";
import { serve } from "./server.js";

const LOADS = 7;
const UPDATES = 25;
const median = (values) => values.toSorted((a, b) => a - b)[Math.floor(values.length / 2)];

// Runs in the page. Times the synchronous handler, then style and layout, for repeated clicks.
const measureClicks = ([label, repetitions]) => {
  const button = [...document.querySelectorAll("button")].find((item) => item.textContent === label);
  const mutationsBefore = globalThis.zindari.stats.mutations;
  const handler = [];
  const withLayout = [];
  for (let index = 0; index < repetitions; index += 1) {
    const begin = performance.now();
    button.click();
    handler.push(performance.now() - begin);
    document.body.getBoundingClientRect();
    withLayout.push(performance.now() - begin);
  }
  return { handler, withLayout, mutations: (globalThis.zindari.stats.mutations - mutationsBefore) / repetitions };
};

async function measure(browser, rows, variant) {
  const mounts = [];
  const results = { "Update one": [], "Update all": [] };
  for (let load = 0; load < LOADS; load += 1) {
    const page = await browser.newPage();
    await page.goto(`http://127.0.0.1:4174/Benchmarks/Rows/dist/Rows${rows}-${variant}/index.html`);
    await page.waitForFunction(() => globalThis.zindari);
    mounts.push(await page.evaluate(() => globalThis.zindari.mountMilliseconds));
    for (const label of Object.keys(results)) {
      results[label].push(await page.evaluate(measureClicks, [label, UPDATES]));
    }
    await page.close();
  }
  const line = (name, handler, layout, mutations) =>
    console.log(`| ${rows} | ${variant} | ${name} | ${handler.toFixed(2)} | ${layout} | ${mutations} |`);
  line("Mount", median(mounts), "–", "–");
  for (const [label, samples] of Object.entries(results)) {
    const layout = median(samples.flatMap((sample) => sample.withLayout)).toFixed(2);
    line(label, median(samples.flatMap((sample) => sample.handler)), layout, samples[0].mutations);
  }
}

const server = await serve(4174);
const browser = await chromium.launch({ channel: "chrome" });
console.log(`Chrome ${browser.version()}, ${LOADS} loads, ${UPDATES} updates per load, medians in ms\n`);
console.log("| Rows | SDK | Operation | Handler | Handler + layout | DOM mutations |\n|--:|---|---|--:|--:|--:|");
for (const rows of [1000, 10000]) {
  for (const variant of ["embedded", "full"]) await measure(browser, rows, variant);
}
await browser.close();
server.close();
