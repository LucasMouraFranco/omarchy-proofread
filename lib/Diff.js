.pragma library

// A character diff between the selected text and the agent's fix, and the
// markup that shows it: removed characters struck through, added ones
// highlighted.

// Past this many edits the diff stops being readable anyway (and Myers gets
// slow), so the whole text is shown as replaced.
var MAX_EDITS = 2000

// Myers' O(ND) diff over characters. Returns [{ type, text }] with type
// "equal", "delete" or "insert", adjacent parts of one type merged.
function diff(a, b) {
  a = String(a)
  b = String(b)
  var prefix = 0
  while (prefix < a.length && prefix < b.length && a[prefix] === b[prefix]) prefix++
  var suffix = 0
  while (suffix < a.length - prefix && suffix < b.length - prefix &&
         a[a.length - 1 - suffix] === b[b.length - 1 - suffix]) suffix++

  var parts = []
  push(parts, "equal", a.slice(0, prefix))
  var middle = myers(a.slice(prefix, a.length - suffix), b.slice(prefix, b.length - suffix))
  for (var i = 0; i < middle.length; i++) push(parts, middle[i].type, middle[i].text)
  push(parts, "equal", a.slice(a.length - suffix))
  return parts
}

function push(parts, type, text) {
  if (!text) return
  var last = parts[parts.length - 1]
  if (last && last.type === type) last.text += text
  else parts.push({ type: type, text: text })
}

function myers(a, b) {
  var n = a.length, m = b.length
  if (n === 0 && m === 0) return []
  if (n === 0) return [{ type: "insert", text: b }]
  if (m === 0) return [{ type: "delete", text: a }]

  var max = Math.min(n + m, MAX_EDITS)
  var offset = max + 1
  var v = new Array(2 * max + 3).fill(0)
  var trace = []
  for (var d = 0; d <= max; d++) {
    trace.push(v.slice())
    for (var k = -d; k <= d; k += 2) {
      var x
      if (k === -d || (k !== d && v[offset + k - 1] < v[offset + k + 1])) x = v[offset + k + 1]
      else x = v[offset + k - 1] + 1
      var y = x - k
      while (x < n && y < m && a[x] === b[y]) { x++; y++ }
      v[offset + k] = x
      if (x >= n && y >= m) return backtrack(trace, offset, a, b)
    }
  }
  return [{ type: "delete", text: a }, { type: "insert", text: b }]
}

function backtrack(trace, offset, a, b) {
  var x = a.length, y = b.length
  var reversed = []
  for (var d = trace.length - 1; d >= 0; d--) {
    var v = trace[d]
    var k = x - y
    var prevK
    if (k === -d || (k !== d && v[offset + k - 1] < v[offset + k + 1])) prevK = k + 1
    else prevK = k - 1
    var prevX = v[offset + prevK]
    var prevY = prevX - prevK
    while (x > prevX && y > prevY) { x--; y--; reversed.push({ type: "equal", text: a[x] }) }
    if (d > 0) {
      if (x === prevX) { y--; reversed.push({ type: "insert", text: b[y] }) }
      else { x--; reversed.push({ type: "delete", text: a[x] }) }
    }
  }
  var parts = []
  for (var i = reversed.length - 1; i >= 0; i--) push(parts, reversed[i].type, reversed[i].text)
  return parts
}

// Rich text for a Text { textFormat: Text.RichText }. Everything from the
// selection and the agent is escaped, so text that looks like markup (an
// <img> tag, say) shows as typed and never loads anything.
function escapeHtml(text) {
  return String(text)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;")
    .replace(/\n/g, "<br>")
}

function toHtml(parts, colors) {
  var html = ""
  for (var i = 0; i < parts.length; i++) {
    var part = parts[i]
    var text = escapeHtml(part.text)
    if (part.type === "delete") {
      html += '<span style="color:' + colors.removed + '; text-decoration: line-through;">' + text + "</span>"
    } else if (part.type === "insert") {
      html += '<span style="color:' + colors.added + '; background-color:' + colors.addedBackground + ';">' + text + "</span>"
    } else {
      html += text
    }
  }
  return '<div style="white-space: pre-wrap;">' + html + "</div>"
}

function changeCount(parts) {
  var count = 0
  for (var i = 0; i < parts.length; i++) {
    // A replacement is one change: a delete followed by an insert.
    if (parts[i].type === "insert" && i > 0 && parts[i - 1].type === "delete") continue
    if (parts[i].type !== "equal") count++
  }
  return count
}
