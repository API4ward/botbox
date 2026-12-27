// An MCP server at an address, as a program: messages from stdin go there with the headers of the command, answers come back on stdout.
// In a header, $NAME is a value of the project. Orca itself cannot keep such a header in a botbox project, which has no keyring.
// node header-tool.js https://example.com/mcp 'Authorization: Bearer $EXAMPLE_TOKEN'
const [url, ...list] = process.argv.slice(2), headers = { accept: 'application/json, text/event-stream', 'content-type': 'application/json' }
const fill = text => text.replace(/\$\{(\w+)(?::-([^}]*))?\}|\{env:(\w+)\}|\$(\w+)/g, (_, a, or, b, c) => process.env[a ?? b ?? c] || or || '')
for (const h of list) headers[h.slice(0, h.indexOf(':')).trim().toLowerCase()] = fill(h.slice(h.indexOf(':') + 1)).trim()

function answer(text) {
  if (!text.trim()) return
  const m = JSON.parse(text); if (m.result?.protocolVersion) headers['mcp-protocol-version'] = m.result.protocolVersion
  process.stdout.write(JSON.stringify(m) + '\n')
}
async function send(line) {
  let id; try {
    const m = JSON.parse(line); if (m.method) id = m.id
    const r = await fetch(url, { method: 'POST', headers, body: line }), session = r.headers.get('mcp-session-id'); if (session) headers['mcp-session-id'] = session
    if (!r.ok) throw new Error(`${r.status} ${(await r.text()).slice(0, 300)}`)
    if (!r.headers.get('content-type')?.includes('text/event-stream')) return answer(await r.text())
    let rest = ''; const decoder = new TextDecoder()
    for await (const part of r.body) {
      const events = (rest + decoder.decode(part, { stream: true })).split(/\r?\n\r?\n/); rest = events.pop()
      for (const e of events) answer(e.split(/\r?\n/).filter(l => l.startsWith('data:')).map(l => l.slice(5).replace(/^ /, '')).join('\n'))
    }
  } catch (e) {
    const message = `${new URL(url).host}: ${e.cause?.code ?? e.message}`; console.error(message)
    if (id !== undefined) process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id, error: { code: -32000, message } }) + '\n')
  }
}
// The first messages go one after another, because the first answer names the session. Later ones do not wait for each other.
let first = Promise.resolve()
require('node:readline').createInterface({ input: process.stdin }).on('line', line => {
  if (!line.trim()) return
  if (/"method"\s*:\s*"(initialize|notifications\/initialized)"/.test(line)) first = first.then(() => send(line)); else first.then(() => send(line))
})
