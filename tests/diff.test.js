// node --test tests/
const test = require("node:test")
const assert = require("node:assert")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

// A QML JavaScript library; minus its pragma it is plain script.
const source = fs.readFileSync(path.join(__dirname, "../lib/Diff.js"), "utf8")
const D = vm.createContext({})
vm.runInContext(source.replace(/^\.pragma library$/m, ""), D)

const plain = (v) => JSON.parse(JSON.stringify(v))

// Rebuild both sides from the parts: whatever the diff says must add up.
function sides(parts) {
  let before = "", after = ""
  for (const p of parts) {
    if (p.type !== "insert") before += p.text
    if (p.type !== "delete") after += p.text
  }
  return [before, after]
}

test("marks only the characters that changed", () => {
  assert.deepStrictEqual(plain(D.diff("she dont like it", "she doesn't like it.")), [
    { type: "equal", text: "she do" },
    { type: "insert", text: "es" },
    { type: "equal", text: "n" },
    { type: "insert", text: "'" },
    { type: "equal", text: "t like it" },
    { type: "insert", text: "." },
  ])
})

test("identical text is one unchanged part", () => {
  assert.deepStrictEqual(plain(D.diff("all good", "all good")), [{ type: "equal", text: "all good" }])
  assert.strictEqual(D.changeCount(D.diff("all good", "all good")), 0)
})

test("both sides always rebuild exactly", () => {
  const cases = [
    ["heelo my friedn", "Hello, my friend!"],
    ["nao sei", "não sei."],
    ["", "new text"],
    ["old text", ""],
    ["line one\nline two", "Line one.\nLine two."],
    ["😀 emoji ok", "😀 Emoji OK."],
  ]
  for (const [a, b] of cases) assert.deepStrictEqual(sides(D.diff(a, b)), [a, b])
})

test("a huge rewrite falls back to replacing everything", () => {
  const a = "a".repeat(3000)
  const b = "b".repeat(3000)
  const parts = D.diff(a, b)
  assert.deepStrictEqual(sides(parts), [a, b])
  assert.deepStrictEqual(plain(parts.map((p) => p.type)), ["delete", "insert"])
})

test("a replacement counts as one change", () => {
  assert.strictEqual(D.changeCount(D.diff("he go home", "he goes home")), 1)
  assert.strictEqual(D.changeCount(D.diff("cat", "dog")), 1)
})

test("text that looks like markup is shown, never interpreted", () => {
  const html = D.toHtml(D.diff('<img src="https://example.invalid/x">', '<img src="https://example.invalid/y">'),
    { removed: "red", added: "green", addedBackground: "#0f02" })
  assert.ok(!html.includes("<img"), html)
  assert.ok(html.includes("&lt;img src=&quot;https://example.invalid/"), html)
})

test("line breaks survive as <br>", () => {
  assert.strictEqual(D.escapeHtml("a\nb & c"), "a<br>b &amp; c")
})
