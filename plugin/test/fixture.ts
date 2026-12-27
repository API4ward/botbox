// A made-up home folder with bots and code, and a stand-in for the socket of Orca. Nothing here is from a real computer.
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import net from 'node:net'
import os from 'node:os'
import path from 'node:path'

/** Every value that must never reach a package or the panel has one of these in it. */
export const MARKS = ['MEMORYMARK', 'VALUEMARK', 'KEYMARK']
export interface Fake { home: string; stop: () => void }

export function makeHome(home: string): void {
  const put = (file: string, text: string): void => { const f = path.join(home, file); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, text) }
  const git = (dir: string, ...args: string[]): void => { execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@example.com', '-c', 'init.defaultBranch=main', ...args], { cwd: path.join(home, dir), stdio: 'ignore' }) }
  const bot = (folder: string, name: string, agent: string, soul: string, memory: string): void => {
    const b = `.orca/bots/${folder}`
    put(`${b}/SOUL.md`, soul); put(`${b}/bot.json`, JSON.stringify({ id: folder, name, agent })); put(`${b}/AGENTS.md`, `# ${name}\n`); put(`${b}/CLAUDE.md`, '@AGENTS.md\n'); put(`${b}/MEMORY.md`, `# Memory\n${memory}\n`); put(`${b}/memory/journal.md`, 'MEMORYMARK\n'); put(`${b}/webhook-calls/call_1.untrusted.json`, '{"a":"MEMORYMARK"}')
    fs.mkdirSync(path.join(home, b, 'skills'), { recursive: true }); for (const d of ['.agents', '.claude']) { fs.mkdirSync(path.join(home, b, d)); fs.symlinkSync(path.join(home, b, 'skills'), path.join(home, b, d, 'skills')) }
  }
  // Two bots that work together, one with a folder that has a space in its name.
  bot('fruit', '水果店员', 'opencode', `# 水果店员\n\n你管水果店的价格。缺货时去问仓库管理员。\n\n- 代码在 ${home}/code/shop api，运行 \`cd "${home}/code/shop api" && python3 server.py\`。\n- 也可以写 ~/code/shop\\ api/prices.csv。\n- 照 ${home}/.orca/bots/fruit/skills/prices/SKILL.md 做。\n`, `MEMORYMARK the notes are in ${home}/code/notes`)
  put('.orca/bots/fruit/skills/prices/SKILL.md', '---\nname: prices\ndescription: 改价格\n---\n\n运行 `~/code/shop\\ api/set.sh`，旧的记录在 ~/elsewhere/old.txt。\n')
  put('.orca/bots/fruit/.orca/bot-tools.json', JSON.stringify({ servers: [{ name: 'shop', command: `${home}/code/shop api/tool.sh`, args: ['--root', `${home}/code/shop api`], env: { SHOP_PASSWORD: 'VALUEMARK-tool-1' } }, { name: 'maps', url: 'https://maps.example.com/mcp', headers: { Authorization: 'Bearer VALUEMARK-header-2' } }, { name: 'mail', url: 'https://mail.example.com/mcp', credential: 'abcdefgh12' }, { name: 'post', url: 'https://post.example.com/mcp', credential: 'abcdefgh34' }] }))
  put('.orca/bots/fruit/opencode.json', '{\n  // own tools\n  "mcp": { "weather": { "type": "remote", "url": "https://weather.example.com/mcp", "headers": { "X-Api-Key": "VALUEMARK-header-3" } } },\n}\n')
  put('shared-skills/greet/SKILL.md', '---\nname: greet\ndescription: say hello\n---\n'); fs.symlinkSync(path.join(home, 'shared-skills/greet'), path.join(home, '.orca/bots/fruit/skills/greet'))
  bot('stock', '仓库管理员', 'claude', `# 仓库管理员\n\nKeeps the stock. Prices are the work of 水果店员.\n\nThe code is in ~/code/stock.\n`, 'MEMORYMARK')
  bot('poet', 'Poet', 'codex', '# Poet\n\nWrites poems.\n', 'MEMORYMARK')
  bot('old', 'Old one', 'gemini', '# Old one\n\nUses an agent that botbox does not have.\n', 'MEMORYMARK')

  // A folder without git, with a space in its name.
  put('code/shop api/server.py', 'import os\nprint(os.environ["SHOP_PASSWORD"])\n'); put('code/shop api/prices.csv', 'apple,6.5\n'); put('code/shop api/requirements.txt', 'flask==3.1.0\n'); put('code/shop api/.gitignore', '*.log\n'); put('code/shop api/debug.log', 'KEYMARK\n')
  put('code/shop api/tool.sh', '#!/bin/sh\nexit 0\n'); fs.chmodSync(path.join(home, 'code/shop api/tool.sh'), 0o755); put('code/shop api/.env', 'SHOP_PASSWORD=VALUEMARK-env-4\nSHOP_CITY=Shanghai\n'); put('code/shop api/.venv/pyvenv.cfg', 'home = /usr\n'); put('code/shop api/水果 图/苹果.txt', '苹果\n')

  // A git repository with everything that can go wrong.
  put('code/stock/package.json', '{"name":"stock","private":true,"scripts":{"build":"true"}}\n'); put('code/stock/package-lock.json', '{"name":"stock","lockfileVersion":3,"requires":true,"packages":{"":{"name":"stock"}}}\n'); put('code/stock/.gitignore', '.env\nnode_modules/\ndata/\n'); put('code/stock/index.js', 'console.log("stock")\n')
  put('code/stock/.env.example', '# where the stock is kept\nSTOCK_URL=https://example.com\n# key of the supplier\nSUPPLIER_KEY=\n'); put('code/stock/deleted.js', '1\n'); put('code/stock/very/long/'.padEnd(150, 'x') + '/deep.txt', 'deep\n')
  git('code/stock', 'init', '-q'); git('code/stock', 'add', '-A'); git('code/stock', 'commit', '-qm', 'one')
  put('code/stock/.env', 'STOCK_URL=https://stock.example.com\nSUPPLIER_KEY=VALUEMARK-env-5\n'); put('code/stock/index.js', 'console.log("stock, changed")\n'); put('code/stock/new.js', '2\n'); fs.rmSync(path.join(home, 'code/stock/deleted.js'))
  put('code/stock/notes.txt', `one\napi_key = "KEYMARK-9f8e7d6c5b4a"\nsee ${home}/code/stock\n`); put('code/stock/leak.js', 'const k = "VALUEMARK-env-5"\n'); put('code/stock/id_rsa', 'KEYMARK\n'); put('code/stock/dist/app.js', 'built\n'); put('code/stock/node_modules/x/index.js', 'x\n')
  fs.symlinkSync('index.js', path.join(home, 'code/stock/link.js')); fs.symlinkSync('/etc/hosts', path.join(home, 'code/stock/outside')); fs.symlinkSync('nowhere', path.join(home, 'code/stock/broken')); fs.symlinkSync('.env', path.join(home, 'code/stock/to-env'))
  put('code/notes/readme.txt', 'only in memory\n')
}
/** Many files that git ignores: they must cost nothing. */
export function addLargeFolder(home: string, files: number): void {
  const dir = path.join(home, 'code/stock/data'); for (let d = 0; d < files / 500; d++) { fs.mkdirSync(path.join(dir, String(d)), { recursive: true }); for (let i = 0; i < 500; i++) fs.writeFileSync(path.join(dir, String(d), `${i}.txt`), 'x') }
}

export async function fakeOrca(answer = true): Promise<Fake> {
  const home = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'bx-'))), data = path.join(home, '.config/orca'), old = { HOME: process.env.HOME, ORCA_USER_DATA_PATH: process.env.ORCA_USER_DATA_PATH }
  makeHome(home); fs.mkdirSync(data, { recursive: true }); fs.mkdirSync(path.join(home, 'Downloads')); process.env.HOME = home; process.env.ORCA_USER_DATA_PATH = data
  const bots = [['fruit', '水果店员', 'opencode', 'opencode/claude-haiku-5-5'], ['stock', '仓库管理员', 'claude', 'claude-sonnet-5-6'], ['poet', 'Poet', 'codex', ''], ['old', 'Old one', 'gemini', 'gemini-x']].map(([folder, name, agent, model]) => ({ id: folder, name, folder, folderWorkspaceId: `w-${folder}`, agent, ...(model ? { launch: { model } } : {}) }))
  const results: Record<string, unknown> = { 'bots.list': { bots }, 'worktree.ps': { worktrees: [{ worktreeId: 'folder:w-fruit', path: path.join(home, '.orca/bots/fruit'), bot: '水果店员', botHome: true, hostId: 'local' }, { worktreeId: 'r::x', path: path.join(home, 'code/stock'), bot: 'Poet', hostId: 'local' }] } }
  const endpoint = path.join(home, 's'), server = net.createServer((c) => { let text = ''; c.on('error', () => {}); c.on('data', (d) => { text += d; if (!text.includes('\n')) return; const q = JSON.parse(text) as { id: string; method: string; authToken: string; params: { name?: string } }; if (q.method === 'bots.tools.details') results[q.method] = { server: { headers: q.params.name === 'post' ? [{ key: 'Authorization', configured: true }] : [] } }; c.write(JSON.stringify(q.authToken === 'token' && results[q.method] ? { id: q.id, ok: true, result: results[q.method] } : { id: q.id, ok: false, error: { message: 'refused' } }) + '\n') }) })
  if (answer) { await new Promise<void>((r) => server.listen(endpoint, r)); fs.writeFileSync(path.join(data, 'orca-runtime.json'), JSON.stringify({ authToken: 'token', transports: [{ kind: 'unix', endpoint }] })) }
  return { home, stop: () => { server.close(); Object.assign(process.env, old); for (const k of ['HOME', 'ORCA_USER_DATA_PATH'] as const) if (old[k] === undefined) delete process.env[k]; fs.rmSync(home, { recursive: true, force: true }) } }
}
