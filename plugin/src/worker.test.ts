// The worker on a made-up home folder: what it finds, what goes into the package, and what must not.
import { afterEach, assert, beforeEach, mockHost, mountWorker, test, type TestWorker } from 'orca/testing'
import { execFileSync, spawn } from 'node:child_process'
import fs from 'node:fs'
import http from 'node:http'
import path from 'node:path'
import { addLargeFolder, fakeOrca, MARKS, type Fake } from '../test/fixture.ts'
import type { ExportInput, ExportResult, Jobs, Plan, ScanResult } from './protocol.ts'
import * as main from './worker'

let fake: Fake, worker: TestWorker
const start = async (answer = true): Promise<void> => {
  fake = await fakeOrca(answer)
  worker = await mountWorker(main, { host: mockHost({ capabilities: ['workspace:read'], results: { 'workspace.list': { workspaces: [], truncated: false } } }) })
}
beforeEach(() => start())
afterEach(async () => { await worker.deactivate(); fake.stop() })

async function job<K extends keyof Jobs>(kind: K, input: Jobs[K]['input']): Promise<Jobs[K]['output']> {
  const { id } = await worker.request('job.start', { kind, input })
  for (;;) { const s = await worker.request('job.wait', { id }); if (s.state === 'done') { quiet(s.result); return s.result as Jobs[K]['output'] } if (s.state === 'failed') throw Object.assign(new Error(`${s.code} ${s.detail}`), { code: s.code }) }
}
/** Nothing that the panel gets holds a value, a key or a memory. */
const quiet = (v: unknown): void => { const text = JSON.stringify(v); for (const m of MARKS) assert.ok(!text.includes(m), `${m} reached the panel`) }
const plan = (bots: string[], code: string[] = []): Promise<Plan> => job('plan', { bots, code: code.map((c) => path.join(fake.home, c)), lang: 'en' })
const input = (p: Plan, bots: string[], code: string[], more: Partial<ExportInput> = {}): ExportInput => ({ bots, code: code.map((c) => path.join(fake.home, c)), lang: 'en', name: p.name, description: p.description, needs: p.needs.map((n) => ({ name: n.name, for: n.for })), decisions: Object.fromEntries(p.secrets.map((s) => [s.file, 'drop' as const])), dockerfile: p.dockerfile, init: p.init, start: { command: '' }, ports: [], out: p.out, replace: false, ...more })
function open(r: ExportResult): { dir: string; files: string[]; read: (f: string) => string } {
  if (r.state !== 'saved') throw new Error(JSON.stringify(r))
  const dir = fs.mkdtempSync(path.join(fake.home, 'open-')); execFileSync('tar', ['-xzf', r.path, '-C', dir])
  const files = execFileSync('find', ['.', '!', '-type', 'd'], { cwd: dir, encoding: 'utf8' }).split('\n').filter(Boolean).map((f) => f.slice(2)).sort()
  return { dir, files, read: (f) => fs.readFileSync(path.join(dir, f), 'utf8') }
}
/** The same checks as ./box import, by its own functions. */
function accepted(file: string): void {
  const box = path.resolve(import.meta.dirname, '../../box'); if (!fs.existsSync(box)) { console.log(`not checked with the import: there is no ${box}`); return }      // the plugin alone, without botbox
  const script = `set -euo pipefail; D=$(dirname "$1"); die() { echo "refused: $*"; exit 1; }; eval "$(sed -n '/^unpack() {/,/^}/p; /^faults() {/,/^}/p; /^template() {/p' "$1")"; file=$2 tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; unpack "$2"; e=$(faults); [ -z "$e" ] || die "$e"`
  assert.equal(execFileSync('bash', ['-c', script, '_', box, file], { encoding: 'utf8' }), '')
}
const BOTH = ['fruit', 'stock'], CODE = ['code/shop api', 'code/stock']

test('lists the bots with what Orca knows about them', async () => {
  const { bots, partial } = await worker.request('bots.list'); quiet(bots)
  assert.equal(partial, false); assert.deepEqual(bots.map((b) => b.name), ['水果店员', '仓库管理员', 'Poet', 'Old one'])
  assert.deepEqual(bots[0], { id: 'fruit', name: '水果店员', folder: 'fruit', agent: 'opencode', model: 'opencode/claude-haiku-5-5', for: '你管水果店的价格。缺货时去问仓库管理员。' })
  assert.deepEqual(worker.refusals, [])
})
test('without an answer from Orca, bot.json has the names', async () => {
  await worker.deactivate(); fake.stop(); await start(false)
  const { bots, partial } = await worker.request('bots.list'); assert.equal(partial, true); assert.equal(bots.length, 4)
})
test('finds the code, says where from, and which bot is missing', async () => {
  const r: ScanResult = await job('scan', { bots: ['fruit'], folders: [] })
  assert.deepEqual(r.bots.map((b) => [b.by, b.name, b.file]), [['水果店员', '仓库管理员', 'SOUL.md']])
  assert.deepEqual(r.code.map((c) => [c.show, c.pick]), [['~/code/shop api', true], ['~/code/notes', false]])
  assert.deepEqual(r.code[0]!.found.map((f) => f.file).sort(), ['.orca/bot-tools.json', 'SOUL.md', 'skills/prices/SKILL.md']); assert.deepEqual(r.code[1]!.found, [{ where: 'memory', bot: '水果店员' }])
  const both = await job('scan', { bots: BOTH, folders: [] }); assert.deepEqual(both.bots, []); assert.ok(both.code.find((c) => c.name === 'stock')!.dirty >= 3)
  assert.deepEqual((await job('scan', { bots: ['old'], folders: [] })).code, [])
  const poet = (await job('scan', { bots: ['poet'], folders: [] })).code; assert.deepEqual(poet.map((c) => [c.name, c.pick, c.found[0]!.where]), [['stock', false, 'orca']])
})
test('folders added by hand: only those that can be one project', async () => {
  const r = await job('scan', { bots: ['poet'], folders: ['~/code/notes', '~', '/', '/usr/lib', '~/nope', '~/code/shop api/server.py', '~/.orca/bots/fruit', '~/.config', '~/Downloads', 'code'] })
  assert.ok(r.code.some((c) => c.show === '~/code/notes' && c.pick && c.found[0]!.where === 'you'))
  assert.deepEqual(r.refused.map((x) => x.why), ['too-broad', 'too-broad', 'system', 'missing', 'not-a-folder', 'orca', 'orca', 'too-broad', 'missing'])
})
const HEADER_TOOL = '/home/dev/project/header-tool/header-tool.js'
test('shows everything before the export', async () => {
  const p = await plan(BOTH, CODE)
  assert.equal(p.name, 'shop-api'); assert.deepEqual(p.code.map((c) => c.name), ['shop-api', 'stock']); assert.deepEqual(p.bots.map((b) => [b.name, b.agent, b.model]), [['水果店员', 'opencode', 'claude-haiku-5-5'], ['仓库管理员', 'claude', 'claude-sonnet-5-6']])
  const left = Object.fromEntries(p.left.map((l) => [l.file, l.why]))
  assert.equal(left['bots/fruit/MEMORY.md'], 'orca'); assert.equal(left['code/stock/id_rsa'], 'secret'); assert.equal(left['code/stock/.env'], 'env'); assert.equal(left['code/stock/outside'], 'link'); assert.equal(left['code/stock/broken'], 'link'); assert.equal(left['code/stock/to-env'], 'link'); assert.equal(left['code/stock/dist'], 'built'); assert.equal(left['code/shop-api/debug.log'], 'ignored')
  assert.deepEqual(p.secrets.map((s) => [s.file, s.lines]), [['code/stock/leak.js', [1]], ['code/stock/notes.txt', [2]]])
  assert.deepEqual(Object.fromEntries(p.needs.map((n) => [n.name, n.for])), { STOCK_URL: 'where the stock is kept', SUPPLIER_KEY: 'key of the supplier', SHOP_PASSWORD: 'for the tool shop of 水果店员', SHOP_CITY: '', MAPS_TOKEN: 'for the tool maps of 水果店员', POST_AUTHORIZATION: 'for the tool post of 水果店员, Authorization: …', WEATHER_X_API_KEY: 'for the tool weather of 水果店员' })
  assert.deepEqual(p.locals.map((l) => [l.file, l.line, l.text]), [['bots/fruit/skills/prices/SKILL.md', 6, '~/elsewhere/old.txt'], ['code/stock/notes.txt', 3, fake.home]])
  assert.ok(p.notes.some((n) => n.code === 'sign-in' && n.b === 'mail')); assert.ok(p.notes.some((n) => n.code === 'headers' && n.a === 'maps, post' && n.b === 'code/header-tool')); assert.ok(p.notes.some((n) => n.code === 'conflict' && n.a === 'SHOP_PASSWORD'))
  assert.ok(p.init.includes("(cd shop-api && python3 -m venv --clear .venv") && p.init.includes('(cd stock && npm ci'))
})
test('exports a package that ./box import accepts, without memory, values and paths of this computer', async () => {
  const p = await plan(BOTH, CODE), r = await job('export', input(p, BOTH, CODE, { ports: [8900], start: { folder: 'shop-api', command: 'python3 server.py' } })), b = open(r)
  accepted((r as { path: string }).path)
  const all = b.files.filter((f) => !fs.lstatSync(path.join(b.dir, f)).isSymbolicLink()).map((f) => f + '\n' + b.read(f)).join('\n'); for (const m of [...MARKS, fake.home]) assert.ok(!all.includes(m), m)
  assert.ok(!b.files.some((f) => /MEMORY|memory|bot\.json|AGENTS|CLAUDE|\.agents|\.claude|webhook|node_modules|\.venv|\.git\/|(^|\/)\.env$|dist|deleted/.test(f)), b.files.join('\n'))
  for (const f of ['bots/fruit/skills/greet/SKILL.md', 'code/shop-api/水果 图/苹果.txt', 'code/stock/new.js', 'code/stock/link.js', 'code/stock/.env.example', 'code/header-tool/header-tool.js', 'start.sh', 'init.sh', 'env.example.yaml']) assert.ok(b.files.includes(f), f)
  assert.ok(b.files.some((f) => f.endsWith('x/deep.txt') && f.length > 150)); assert.equal(fs.readlinkSync(path.join(b.dir, 'code/stock/link.js')), 'index.js'); assert.ok(b.read('code/stock/index.js').includes('changed')); assert.ok(fs.statSync(path.join(b.dir, 'code/shop-api/tool.sh')).mode & 0o100)
  const soul = b.read('bots/fruit/SOUL.md'); assert.ok(soul.includes('代码在 ~/project/shop-api，运行 `cd "/home/dev/project/shop-api" && python3')); assert.ok(soul.includes('~/project/shop-api/prices.csv')); assert.ok(b.read('bots/stock/SOUL.md').includes('~/project/stock.'))
  assert.deepEqual(JSON.parse(b.read('bots/fruit/.orca/bot-tools.json')), { servers: [{ name: 'shop', command: '/home/dev/project/shop-api/tool.sh', args: ['--root', '/home/dev/project/shop-api'] }, { name: 'maps', command: 'node', args: [HEADER_TOOL, 'https://maps.example.com/mcp', 'Authorization: Bearer $MAPS_TOKEN'] }, { name: 'mail', url: 'https://mail.example.com/mcp' }, { name: 'post', command: 'node', args: [HEADER_TOOL, 'https://post.example.com/mcp', 'Authorization: $POST_AUTHORIZATION'] }] })
  assert.equal(JSON.parse(b.read('bots/fruit/opencode.json')).mcp.weather.headers['X-Api-Key'], '{env:WEATHER_X_API_KEY}')
  assert.deepEqual(JSON.parse(b.read('bots/stock/template.json')), { name: '仓库管理员', for: 'Keeps the stock. Prices are the work of 水果店员.', agent: 'claude', model: 'claude-sonnet-5-6' })
  const box = JSON.parse(b.read('box.json')); assert.deepEqual([box.format, box.bots, box.code, box.ports], [1, BOTH, ['shop-api', 'stock', 'header-tool'], [8900]]); assert.ok(b.read('Dockerfile').startsWith('FROM botbox\n')); assert.ok(b.read('start.sh').endsWith('cd shop-api\nexec python3 server.py\n'))
})
test('a file with a possible secret needs a decision, also one that came later', async () => {
  const p = await plan(BOTH, CODE), r = await job('export', input(p, BOTH, CODE, { decisions: {} })); assert.equal(r.state, 'undecided')
  fs.writeFileSync(path.join(fake.home, 'code/stock/late.txt'), 'password: "KEYMARK-1a2b3c"\n')
  const late = await job('export', input(p, BOTH, CODE)); assert.deepEqual(late.state === 'undecided' && late.secrets.map((s) => s.file), ['code/stock/late.txt'])
  const kept = open(await job('export', input(p, BOTH, CODE, { decisions: { 'code/stock/leak.js': 'keep', 'code/stock/notes.txt': 'drop', 'code/stock/late.txt': 'drop' } }))); assert.ok(kept.files.includes('code/stock/leak.js') && !kept.files.includes('code/stock/notes.txt'))
})
test('a bot without code, and an agent that botbox does not have', async () => {
  const p = await plan(['poet', 'old']); assert.deepEqual(p.notes.map((n) => [n.code, n.a, n.b]), [['agent', 'Old one', 'gemini']]); assert.equal(p.init, ''); assert.equal(p.name, 'poet')
  const r = await job('export', input(p, ['poet', 'old'], [])), b = open(r); accepted((r as { path: string }).path)
  assert.deepEqual(b.files, ['Dockerfile', 'bots/old/SOUL.md', 'bots/old/template.json', 'bots/poet/SOUL.md', 'bots/poet/template.json', 'box.json'])
  assert.deepEqual(await job('export', input(p, ['poet', 'old'], [])), { state: 'exists', show: '~/Downloads/poet.box' }); assert.equal((await job('export', input(p, ['poet', 'old'], [], { replace: true }))).state, 'saved')
  assert.deepEqual(fs.readdirSync(path.join(fake.home, 'Downloads')), ['poet.box'])
})
test('refuses settings that the import would refuse', async () => {
  const p = await plan(['poet']), fails = async (more: Partial<ExportInput>, code: string): Promise<void> => { await assert.rejects(job('export', input(p, ['poet'], [], more)), (e) => (e as { code?: string }).code === code) }
  await fails({ name: 'Shop' }, 'bad-name'); await fails({ name: 'proxy' }, 'bad-name'); await fails({ ports: [80] }, 'bad-ports'); await fails({ dockerfile: 'FROM ubuntu\n' }, 'bad-dockerfile'); await fails({ out: 'x.box' }, 'bad-out'); await fails({ out: '~/nope/x.box' }, 'no-out-folder')
})
test('a folder with very many ignored files is quick', async () => {
  addLargeFolder(fake.home, 20000); const from = Date.now(), p = await plan(['stock'], ['code/stock']); assert.ok(p.code[0]!.files < 20); assert.ok(Date.now() - from < 5000, `${Date.now() - from} ms`)
  assert.equal(p.left.filter((l) => l.file.includes('/data')).length, 1)
})

test('the program that adds headers: plain and streamed answers, the session, values and errors', async () => {
  const seen: string[] = [], server = http.createServer((q, r) => { let text = ''; q.on('data', (d) => { text += d }); q.on('end', () => {
    const m = JSON.parse(text) as { id?: number; method: string }; seen.push([m.method, q.headers.authorization, q.headers['x-key'], q.headers['mcp-session-id'] ?? '-', q.headers['mcp-protocol-version'] ?? '-'].join(' '))
    if (m.id === undefined) { r.writeHead(202); r.end(); return } if (m.method === 'no') { r.writeHead(401); r.end('no'); return }
    if (m.method === 'initialize') { r.writeHead(200, { 'content-type': 'application/json', 'mcp-session-id': 's1' }); r.end(JSON.stringify({ jsonrpc: '2.0', id: m.id, result: { protocolVersion: '2025-06-18' } }, null, 1)); return }
    r.writeHead(200, { 'content-type': 'text/event-stream' }); r.write(': hello\n\nevent: message\ndata: {"jsonrpc":"2.0","method":"notifications/progress"}\n\ndata: {"jsonrpc":"2.0",'); setTimeout(() => r.end(`"id":${m.id},"result":{"t":"苹果"}}\n\n`), 50)
  }) })
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r)); const { port } = server.address() as { port: number }
  const p = spawn('node', [new URL('../package/header-tool.js', import.meta.url).pathname, `http://127.0.0.1:${port}/mcp`, 'Authorization: Bearer $A_TOKEN', 'X-Key: ${A_KEY:-other}'], { env: { ...process.env, A_TOKEN: 'one:two' }, stdio: ['pipe', 'pipe', 'ignore'] }); let out = ''; p.stdout.on('data', (d: Buffer) => { out += d })
  p.stdin.end([{ id: 1, method: 'initialize' }, { method: 'notifications/initialized' }, { id: 2, method: 'tools/list' }, { id: 3, method: 'no' }].map((m) => JSON.stringify({ jsonrpc: '2.0', ...m }) + '\n').join('')); await new Promise((r) => p.on('close', r)); server.close()
  assert.deepEqual(seen.slice(0, 2), ['initialize Bearer one:two other - -', 'notifications/initialized Bearer one:two other s1 2025-06-18']); assert.equal(seen.length, 4)
  const answers = out.trim().split('\n').map((l) => JSON.parse(l) as { id?: number; result?: { t?: string }; error?: { message: string } }); assert.equal(answers.length, 4)
  assert.equal(answers.find((a) => a.id === 2)?.result?.t, '苹果'); assert.match(answers.find((a) => a.id === 3)!.error!.message, /401 no/)
})
