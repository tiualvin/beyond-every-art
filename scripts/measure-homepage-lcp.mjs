import { setTimeout as wait } from 'node:timers/promises'
import { parseArgs } from 'node:util'

import { chromium } from '@playwright/test'

const usage = `Usage: node scripts/measure-homepage-lcp.mjs [--runs 10] [--executable PATH] URL [URL...]
Pass one production homepage URL per build. Warm each server's content cache
first, or run an independent series with a reset cache for each navigation.
Output is JSON. Each navigation gets a fresh mobile Chromium context.`

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    runs: { type: 'string', default: '10' },
    executable: { type: 'string' },
    help: { type: 'boolean' },
  },
})

if (values.help) {
  console.log(usage)
  process.exit(0)
}

const runs = Number(values.runs)
if (!Number.isSafeInteger(runs) || runs < 1 || positionals.length === 0) {
  throw new Error(usage)
}

const urls = positionals.map((address) => {
  const url = new URL(address)
  if (url.protocol !== 'http:' && url.protocol !== 'https:') {
    throw new Error(`Expected an HTTP(S) homepage URL: ${address}`)
  }
  return url.href
})
if (new Set(urls).size !== urls.length) {
  throw new Error('Pass a distinct URL for each build')
}

const viewports = [
  { width: 390, height: 844 },
  { width: 360, height: 640 },
]
const deviceScaleFactor = 2
const cpuSlowdown = 4
const settleMs = 1_000
const network = {
  offline: false,
  latency: 150,
  downloadThroughput: 200_000,
  uploadThroughput: 93_750,
}

async function measure(browser, url, viewport) {
  const context = await browser.newContext({
    viewport,
    deviceScaleFactor,
    isMobile: true,
    hasTouch: true,
  })

  try {
    const page = await context.newPage()
    const cdp = await context.newCDPSession(page)
    await cdp.send('Network.enable')
    await cdp.send('Network.emulateNetworkConditions', network)
    await cdp.send('Emulation.setCPUThrottlingRate', { rate: cpuSlowdown })

    await page.addInitScript(() => {
      if (
        !PerformanceObserver.supportedEntryTypes.includes(
          'largest-contentful-paint',
        )
      ) {
        return
      }

      let candidate = null
      function record(entries) {
        const entry = entries.at(-1)
        if (!entry) return
        candidate = {
          time: entry.startTime,
          url: entry.url || null,
          tag: entry.element?.localName ?? null,
          className: entry.element?.getAttribute('class') ?? null,
        }
      }

      const observer = new PerformanceObserver((list) =>
        record(list.getEntries()),
      )
      observer.observe({ type: 'largest-contentful-paint', buffered: true })
      window.readHomepageLcp = () => {
        record(observer.takeRecords())
        return candidate
      }
    })

    const response = await page.goto(url, { waitUntil: 'load' })
    if (!response?.ok()) {
      throw new Error(
        `Homepage returned HTTP ${response?.status() ?? 'unknown'}: ${url}`,
      )
    }
    await wait(settleMs)

    return await page.evaluate(() => {
      if (!window.readHomepageLcp) {
        throw new Error(
          'Largest Contentful Paint is unavailable in this Chromium',
        )
      }
      const candidate = window.readHomepageLcp()
      if (!candidate) throw new Error('Chromium reported no LCP candidate')

      const { responseStart } = performance.getEntriesByType('navigation')[0]
      const lcp = candidate.time
      const resource = candidate.url
        ? performance.getEntriesByName(candidate.url, 'resource')[0]
        : null
      // A preload can start before the document's first byte. Attribute only
      // the part of image loading after TTFB to the remaining LCP phases.
      const loadStart = resource
        ? Math.min(lcp, Math.max(responseStart, resource.startTime))
        : responseStart
      const loadEnd = resource
        ? Math.max(loadStart, Math.min(lcp, resource.responseEnd))
        : responseStart
      const attributed = !candidate.url || Boolean(resource)
      const cover = document.querySelector('.cover__art img')
      const fcp = performance.getEntriesByName(
        'first-contentful-paint',
        'paint',
      )[0]
      const milliseconds = (time) => Math.round(time)

      return {
        lcpMs: milliseconds(lcp),
        fcpMs: fcp ? milliseconds(fcp.startTime) : null,
        ttfbMs: milliseconds(responseStart),
        resourceLoadDelayMs: attributed
          ? milliseconds(loadStart - responseStart)
          : null,
        resourceLoadDurationMs: attributed
          ? milliseconds(loadEnd - loadStart)
          : null,
        elementRenderDelayMs: attributed ? milliseconds(lcp - loadEnd) : null,
        resourceStartMs: resource ? milliseconds(resource.startTime) : null,
        resourceResponseEndMs: resource
          ? milliseconds(resource.responseEnd)
          : null,
        resourceInitiator: resource?.initiatorType ?? null,
        resourceTransferBytes: resource?.transferSize ?? null,
        candidate,
        coverCurrentSrc: cover?.currentSrc || null,
      }
    })
  } catch (error) {
    throw new Error(
      `LCP run failed for ${url} at ${viewport.width}×${viewport.height}`,
      {
        cause: error,
      },
    )
  } finally {
    await context.close()
  }
}

function summarize(samples) {
  const lcp = samples
    .map(({ lcpMs }) => lcpMs)
    .sort((left, right) => left - right)
  return {
    medianMs:
      (lcp[Math.floor((lcp.length - 1) / 2)] +
        lcp[Math.floor(lcp.length / 2)]) /
      2,
    p75Ms: lcp[Math.ceil(lcp.length * 0.75) - 1],
  }
}

const browser = await chromium.launch({ executablePath: values.executable })
try {
  const results = []
  for (const viewport of viewports) {
    const byUrl = urls.map((url) => ({ url, viewport, samples: [] }))
    for (let run = 0; run < runs; run++) {
      const order = run % 2 === 0 ? byUrl : byUrl.toReversed()
      for (const result of order) {
        result.samples.push(await measure(browser, result.url, viewport))
      }
    }
    for (const result of byUrl) {
      results.push({ ...result, ...summarize(result.samples) })
    }
  }
  console.log(
    JSON.stringify(
      {
        chromium: browser.version(),
        runs,
        deviceScaleFactor,
        cpuSlowdown,
        settleMs,
        network,
        results,
      },
      null,
      2,
    ),
  )
} finally {
  await browser.close()
}
