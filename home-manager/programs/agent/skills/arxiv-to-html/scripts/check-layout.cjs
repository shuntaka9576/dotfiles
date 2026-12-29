const { createRequire } = require("node:module")
const { resolve } = require("node:path")
const { pathToFileURL } = require("node:url")
const fromCwd = createRequire(resolve("package.json"))
let pw
try {
  pw = fromCwd("playwright")
} catch {
  pw = fromCwd("playwright-core")
}

async function check(file) {
  if (!file) throw new Error("検査するローカルHTMLのパスを指定してください")
  const browser = await pw.chromium.launch({ channel: process.env.BROWSER_CHANNEL || undefined })
  try {
    const page = await browser.newPage()
    await page.route(/^https?:/, (r) => r.abort())
    await page.goto(pathToFileURL(resolve(file)).href)
    for (const width of [375, 1200]) {
      await page.setViewportSize({ width, height: 840 })
      const result = await page.evaluate(async () => {
        await document.fonts.ready
        const warnings = []
        for (const im of document.images) {
          im.loading = "eager"
          try {
            await im.decode()
          } catch {
            warnings.push(["画像を読み込めない", im.getAttribute("src")?.slice(0, 100)])
          }
        }
        if (document.documentElement.scrollWidth > innerWidth + 1)
          warnings.push(["ページ幅を超過", document.documentElement.scrollWidth])
        for (const x of document.querySelectorAll("sup,sub")) {
          if (!x.checkVisibility() || x.closest("math") || x.querySelector("math")) continue
          const label = x.innerText.trim()
          if (
            /\b(?:the|which|every|because|requires|where|and|while|this|those|then)\b/i.test(
              label,
            ) &&
            /[a-z]{2,}\s+[a-z]{2,}/i.test(label)
          ) {
            warnings.push(["添字に本文が混在", label.slice(0, 65)])
          }
        }
        for (const note of document.querySelectorAll(".ltx_note")) {
          const labels = [...note.querySelectorAll(".ltx_note_mark,.ltx_tag_note")].filter(
            (e) => e.checkVisibility() && e.textContent.trim(),
          )
          if (labels.length > 1 && labels[0].textContent.trim() === labels[1].textContent.trim())
            warnings.push(["脚注番号の重複", labels[0].textContent.trim()])
        }
        for (const a of document.querySelectorAll(
          'sup a[href^="#"],a[role="doc-noteref"][href^="#"]',
        )) {
          if (a.hash && !document.getElementById(decodeURIComponent(a.hash.slice(1))))
            warnings.push(["脚注の参照先がない", a.hash])
        }
        for (const d of document.querySelectorAll("details:has(.ltx_listingline)")) d.open = true
        const lines = [...document.querySelectorAll(".ltx_listingline")].filter(
          (e) => e.checkVisibility() && e.getClientRects().length,
        )
        for (const line of lines) {
          const num = line.querySelector(".ltx_tag_listingline")
          const math = line.querySelector("math")
          const label = line.id || line.innerText.trim().slice(0, 35)
          const height = parseFloat(getComputedStyle(line).lineHeight) || 22
          if (num?.getClientRects().length && math?.getClientRects().length) {
            const nr = num.getBoundingClientRect(),
              mr = math.getBoundingClientRect()
            if (nr.bottom + height * 0.75 < mr.top) warnings.push(["行番号と式の位置", label])
          }
          if (
            line.offsetHeight > height * 3.5 &&
            line.innerText.trim().length < 80 &&
            /\n\s*\n/.test(line.innerText)
          )
            warnings.push(["行間を要確認", label])
        }
        return { images: document.images.length, visibleLines: lines.length, warnings }
      })
      console.log(JSON.stringify({ width, ...result }))
      if (result.warnings.length) process.exitCode = 1
    }
  } finally {
    await browser.close()
  }
}
check(process.argv[2]).catch((err) => {
  console.error(err.message)
  process.exitCode = 2
})
