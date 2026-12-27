// Puts the package together: what of the bots and the code goes in, and everything the owner should see before it does.
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { isEnv, isEnvExample, listFolder, Problem, readText, type Item, type Listing } from './files.ts'
import { cleanConfig, cleanTools, Needs, nameOk, readEnv, type Notes } from './needs.ts'
import { botsFolder, dataFolder, folderFor, headersOf, purpose, type Bot, type Known } from './orca.ts'
import { findPaths, forget, inside, projectOf, real, refusal, show, type Places } from './paths.ts'
import type { Candidate, ExportInput, ExportResult, Found, Mentioned, Note, Plan, PlanInput, ScanResult, Step, Where } from './protocol.ts'
import { envExample, recipe, startScript } from './recipe.ts'
import { scan, telling, type Finding } from './secrets.ts'
import { writeBox, type Member } from './tar.ts'

type Tell = (step: Step) => void
const MADE_BY_ORCA = new Set(['memory.md', 'memory', 'bot.json', 'agents.md', 'claude.md', '.agents', '.claude', '.git', 'webhook-calls', 'import', 'avatar.png'])
const AGENTS = ['claude', 'codex', 'opencode'], TEXT_MAX = 2 << 20, SCAN_MAX = 32 << 20

export function places(projects: string[]): Places {
  const home = os.homedir(), known = (dir: string): string[] => [...new Set([dir, real(dir) ?? dir])]
  return { home: real(home) ?? home, never: [...known(botsFolder()), ...known(dataFolder())], projects: projects.flatMap((p) => real(p) ?? []) }
}
const listBot = (bot: Bot, signal?: AbortSignal): Promise<Listing> => listFolder(real(bot.dir) ?? bot.dir, { top: MADE_BY_ORCA, follow: 'skills', signal })
const kindOf = (rel: string): Where => rel === 'SOUL.md' ? 'soul' : rel.startsWith('skills/') ? 'skill' : rel === '.orca/bot-tools.json' ? 'tools' : /\.(json|jsonc|toml|ya?ml)$/.test(rel) ? 'config' : 'file'
function memoryOf(dir: string): string[] {
  const found: string[] = [], go = (rel: string): void => { for (const e of fs.readdirSync(path.join(dir, rel), { withFileTypes: true })) { const at = `${rel}/${e.name}`; if (e.isDirectory()) go(at); else if (e.isFile() && found.length < 1000) found.push(at) } }
  if (fs.existsSync(path.join(dir, 'MEMORY.md'))) found.push('MEMORY.md'); try { go('memory') } catch { /* it has none */ }
  return found
}
function smallText(abs: string): string | null { try { return fs.statSync(abs).size > TEXT_MAX ? null : readText(abs) } catch { return null } }
function mainRepository(dir: string): string {      // of a git worktree, which is often only for one task
  try { const common = execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'], { cwd: dir, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim(); return path.basename(common) === '.git' ? path.dirname(common) : dir } catch { return dir }
}
const escape = (s: string): string => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
/** Does this text speak of the bot? A short or plain name must be marked in some way, or every "ui" would count. */
function speaksOf(text: string, bot: Bot): boolean {
  const name = escape(bot.name), marked = new RegExp(`(?:bot:|--bot |--to |[@"'\`“「『*])["']?${name}(?![\\w-])`, 'i')
  if (marked.test(text) || text.includes(`.orca/bots/${bot.folder}/`)) return true
  return /[^\x00-\x7f]/.test(bot.name) ? bot.name.length >= 2 && text.includes(bot.name) : bot.name.length >= 4 && new RegExp(`(?<![\\w./-])${name}(?![\\w/-])`).test(text)
}

export async function scanCode(known: Known, projects: string[], input: { bots: string[]; folders: string[] }, tell: Tell, signal: AbortSignal): Promise<ScanResult> {
  forget()
  const at = places(projects), chosen = known.bots.filter((b) => input.bots.includes(b.id)), code = new Map<string, Found[]>(), bots: Mentioned[] = [], refused: ScanResult['refused'] = []
  const add = (root: string, found: Found): void => { const all = code.get(root) ?? code.set(root, []).get(root)!; if (!all.some((f) => f.where === found.where && f.bot === found.bot && f.file === found.file)) all.push(found) }
  let n = 0
  for (const bot of chosen) {
    tell({ step: 'look', done: n++, of: chosen.length })
    const dir = real(bot.dir) ?? bot.dir, { items } = await listBot(bot, signal), seen = new Set<string>()
    for (const { rel, where } of [...items.filter((i) => i.link === undefined).map((i) => ({ rel: i.rel, where: kindOf(i.rel) })), ...memoryOf(dir).map((rel) => ({ rel, where: 'memory' as const }))]) {
      const text = smallText(items.find((i) => i.rel === rel)?.abs ?? path.join(dir, rel)); if (text === null) continue
      for (const m of findPaths(text)) { const root = projectOf(m.steps[m.steps.length - 1]!.abs, at); if (root) add(root, where === 'memory' ? { where, bot: bot.name } : { where, bot: bot.name, file: rel }) }
      if (where !== 'memory') for (const other of known.bots) if (!input.bots.includes(other.id) && !seen.has(other.id) && speaksOf(text, other)) { seen.add(other.id); bots.push({ by: bot.name, id: other.id, name: other.name, file: rel }) }
    }
    for (const w of known.work) if (w.botId === bot.id) { const root = projectOf(mainRepository(w.path), at); if (root) add(root, { where: 'orca', bot: bot.name }) }
  }
  for (const folder of input.folders) {
    const typed = folder.trim().replace(/^~(?=$|[\\/])/, os.homedir()), abs = path.isAbsolute(typed) ? real(typed) : null
    const why = !abs ? 'missing' : !fs.statSync(abs).isDirectory() ? 'not-a-folder' : refusal(abs, at)
    if (why) refused.push({ path: folder, why }); else add(abs!, { where: 'you' })
  }
  const result: Candidate[] = []; let done = 0
  for (const [root, found] of code) {
    tell({ step: 'read', done: done++, of: code.size })
    let list: Listing | null = null, problem: string | undefined
    try { list = await listFolder(root, { signal }) } catch (e) { if (signal.aborted) throw e; problem = e instanceof Problem ? e.code : 'unreadable' }
    const sure = found.some((f) => f.where !== 'memory' && f.where !== 'orca')
    result.push({ path: root, show: show(root, at.home), name: path.basename(root), files: list?.items.length ?? 0, bytes: list?.bytes ?? 0, dirty: list?.dirty ?? 0, git: list?.git ?? false, found, pick: sure && !problem && (list?.items.length ?? 0) > 0, ...(problem ? { problem } : {}) })
  }
  return { code: result.sort((a, b) => Number(b.pick) - Number(a.pick) || a.name.localeCompare(b.name)), bots, refused }
}

const folderName = (name: string): string => name.normalize('NFKD').replace(/[^A-Za-z0-9._-]+/g, '-').replace(/^[^A-Za-z0-9]+|[-.]+$/g, '').slice(0, 60)
export const boxName = (name: string): string => { const n = name.normalize('NFKD').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^[^a-z]+|-+$/g, '').slice(0, 31).replace(/-+$/, ''); return n === 'proxy' || n === 'disk' ? `${n}-box` : n }
function free(name: string, used: Set<string>): string { let n = name; for (let i = 2; used.has(n.toLowerCase()); i++) n = `${name}-${i}`; used.add(n.toLowerCase()); return n }

interface Gathered { plan: Plan; codeNames: string[]; members: Member[]; findings: Map<string, Finding>; values: string[] }

async function gather(known: Known, projects: string[], input: PlanInput, tell: Tell, signal: AbortSignal): Promise<Gathered> {
  forget()
  const at = places(projects), chosen = known.bots.filter((b) => input.bots.includes(b.id)), zh = input.lang === 'zh', home = os.homedir()
  if (!chosen.length) throw new Problem('no-bots')
  // A folder in another one that goes along is there already.
  const roots = [...new Set(input.code.flatMap((p) => real(p) ?? []))].filter((r, _i, all) => !all.some((o) => o !== r && inside(r, o)))
  for (const r of roots) { const why = refusal(r, at); if (why) throw new Problem(`folder-${why}`, show(r, at.home)) }
  const used = new Set<string>(), code = roots.map((root) => ({ root, name: free(folderName(path.basename(root)) || 'code', used) }))
  const program = free('header-tool', used), helped: string[] = []
  const notes: Note[] = [], needs = new Needs(), left: Plan['left'] = [], members: Member[] = [], texts = new Map<string, string>(), envs: { file: string; abs: string }[] = []
  for (const c of code) if (c.name !== path.basename(c.root)) notes.push({ code: 'renamed', a: path.basename(c.root), b: c.name })

  // --- the bots
  const slugs = chosen.map((b) => folderFor(b.name)), slugOf = (b: Bot): string | null => { const s = folderFor(b.name); return slugs.filter((x) => x === s).length === 1 ? s : null }
  const dirs = chosen.map((b) => ({ bot: b, dir: real(b.dir) ?? b.dir }))
  /** Paths to the packed code and to the packed bots, as they are in the project. */
  const move = (text: string, own: Bot, plain: boolean): string => {
    let out = '', last = 0
    for (const m of findPaths(text)) {
      for (const s of [...m.steps].reverse()) {
        const abs = real(s.abs), c = abs && code.find((x) => x.root === abs), b = abs && dirs.find((x) => x.dir === abs)
        if (!c && !b) continue
        const quoted = /["'=]/.test(text[m.start - 1] ?? '') || text.slice(m.start - 7, m.start) === 'file://', top = plain && !quoted ? '~' : '/home/dev', slug = b ? slugOf(b.bot) : null
        const to = c ? `${top}/project/${c.name}` : slug ? `${top}/.orca/bots/${slug}` : b && b.bot === own ? '.' : null
        if (to === null) continue
        out += text.slice(last, m.start) + to; last = s.end; break
      }
    }
    return out + text.slice(last)
  }
  const plan: Plan = { name: '', description: '', bots: [], code: [], left, leftMore: 0, needs: [], secrets: [], locals: [], localsMore: 0, notes, dockerfile: '', init: '', out: '', bytes: 0 }
  let n = 0; const total = chosen.length + code.length
  for (const { bot, dir } of dirs) {
    tell({ step: 'look', done: n++, of: total })
    const list = await listBot(bot, signal), base = `bots/${bot.folder}`, why = (tool: string): string => zh ? `${bot.name} 的工具 ${tool} 用` : `for the tool ${tool} of ${bot.name}`, said: Notes = { signIn: [], headers: [] }
    left.push(...list.left.map((l) => ({ file: `${base}/${l.rel}`, why: l.why }))); envs.push(...list.env.map((rel) => ({ file: `${base}/${rel}`, abs: path.join(dir, rel) })))
    for (const [file, why] of [['MEMORY.md', 'orca'], ['memory/', 'orca'], ['bot.json', 'orca'], ['AGENTS.md', 'orca'], ['CLAUDE.md', 'orca']] as const) if (fs.existsSync(path.join(dir, file)) && !left.some((l) => l.file === `${base}/${file.replace('/', '')}`)) left.push({ file: `${base}/${file}`, why })
    const files: string[] = []; let bytes = 0
    for (const i of list.items) {
      const name = `${base}/${i.rel}`; let text = i.link === undefined && i.size <= TEXT_MAX ? readText(i.abs) : null
      if (i.rel === 'template.json') continue      // written below
      try {
        if (i.rel === '.orca/bot-tools.json') text = await cleanTools(text ?? '', `/home/dev/project/${program}/header-tool.js`, (tool) => headersOf(bot.id, tool), name, why, needs, said)
        else if (/^(opencode\.jsonc?|\.opencode\/opencode\.jsonc?|\.mcp\.json)$/.test(i.rel)) text = cleanConfig(text ?? '', i.rel !== '.mcp.json', name, why, needs)
      } catch { left.push({ file: name, why: 'unreadable' }); notes.push({ code: 'unparsed', a: name }); continue }
      files.push(i.rel); if (text === null) { members.push(member(name, i)); bytes += i.size; continue }
      text = move(text, bot, /\.(md|mdx|markdown|txt)$/i.test(i.rel)); texts.set(name, text); members.push({ name, data: text, exec: i.exec }); bytes += Buffer.byteLength(text)
    }
    if (said.signIn.length) notes.push({ code: 'sign-in', a: bot.name, b: said.signIn.join(', ') }); if (said.headers.length) { notes.push({ code: 'headers', a: said.headers.join(', '), b: `code/${program}` }); helped.push(bot.id) }
    const agent = AGENTS.includes(bot.agent) ? bot.agent : 'opencode', name = bot.name.slice(0, 60).trim(); if (agent !== bot.agent) notes.push({ code: 'agent', a: bot.name, b: bot.agent }); if (name !== bot.name) notes.push({ code: 'name', a: bot.name, b: name })
    // Without the first part the model is found with OpenCode Zen and with Go.
    const model = agent !== bot.agent ? '' : bot.model.replace(/^opencode(-go)?\//, ''), aim = purpose(texts.get(`${base}/SOUL.md`) ?? '')
    members.push({ name: `${base}/template.json`, data: JSON.stringify({ name, ...(aim && !scan('', aim, []) ? { for: aim } : {}), agent, ...(model ? { model } : {}) }, null, 2) + '\n' })
    plan.bots.push({ folder: bot.folder, name, agent, model, bytes, files: files.slice(0, 200), count: files.length })
  }

  if (helped.length) members.push({ name: `code/${program}/header-tool.js`, data: fs.readFileSync(new URL('../package/header-tool.js', import.meta.url), 'utf8') })

  // --- the code
  const lists: { name: string; files: string[] }[] = []
  for (const c of code) {
    tell({ step: 'look', done: n++, of: total })
    const list = await listFolder(c.root, { signal, except: input.out })
    left.push(...list.left.map((l) => ({ file: `code/${c.name}/${l.rel}`, why: l.why }))); envs.push(...list.env.map((rel) => ({ file: `code/${c.name}/${rel}`, abs: path.join(c.root, rel) })))
    for (const i of list.items) members.push(member(`code/${c.name}/${i.rel}`, i))
    if (!list.items.length) throw new Problem('empty-folder', show(c.root, at.home))
    lists.push({ name: c.name, files: list.items.map((i) => i.rel) })
    plan.code.push({ name: c.name, show: show(c.root, at.home), files: list.items.length, bytes: list.bytes, dirty: list.dirty, git: list.git, biggest: [...list.items].sort((a, b) => b.size - a.size).filter((i) => i.size > 5e6).slice(0, 5).map((i) => ({ rel: i.rel, size: i.size })) })
  }
  for (const e of envs.sort((a, b) => Number(isEnvExample(path.basename(b.file))) - Number(isEnvExample(path.basename(a.file))))) {      // the examples first: they explain
    const text = smallText(e.abs); if (text === null) continue; const real = isEnv(path.basename(e.file))
    for (const v of readEnv(text, !real)) needs.add(v.name, e.file, real ? v.value : '', scan('', v.why, []) ? '' : v.why)
  }
  for (const [name, values] of needs.values) if (values.size > 1) notes.push({ code: 'conflict', a: name })
  for (const name of needs.refused) if (!/^(PATH|HOME|USER|SHELL|LOGNAME)$/.test(name)) notes.push({ code: 'need-name', a: name })

  // --- what must not go unseen
  const values = [...needs.values].flatMap(([name, all]) => [...all].filter((v) => telling(name, v))), findings = new Map<string, Finding>()
  const homes = [...new Set([home, at.home])].map((h) => `${escape(h)}(?![\\w-])`), here = new RegExp([...homes, ...roots.map((r) => escape(r))].join('|'))
  const codeNames = [...code.map((c) => c.name), ...(helped.length ? [program] : [])], fine = [...codeNames.map((f) => `project/${f}`), ...chosen.flatMap((b) => slugOf(b) ?? []).map((s) => `.orca/bots/${s}`)].map(escape).join('|')
  const foreign = new RegExp(`(?<![\\w.~/}-])(?!(?:~|/home/dev|\\$HOME|\\$\\{HOME\\})/(?:${fine || '\\0'})(?![\\w-]))((?:~|\\$HOME|\\$\\{HOME\\})/[\\w.\\u0080-\\uffff-]|/(?:Users|home|Volumes|root)/[\\w.\\u0080-\\uffff-]|/mnt/[a-z]/|[A-Za-z]:\\\\{1,2}[\\w])[^\\s"'\`<>()（）,，;；。]*`, 'g')
  let checked = 0
  for (const m of members) {
    if (++checked % 200 === 0) { tell({ step: 'read', done: checked, of: members.length }); await new Promise((r) => setImmediate(r)); if (signal.aborted) throw new Problem('stopped') }
    if (m.link !== undefined || m.name.endsWith('/template.json') && m.name.startsWith('bots/')) continue
    let text: string | null = texts.get(m.name) ?? null
    if (text === null && m.file) { if (m.file.size > SCAN_MAX) { notes.push({ code: 'unchecked', a: m.name }); continue } text = readText(m.file.abs) }
    if (text === null) continue
    const found = scan(m.name, text, values); if (found) findings.set(m.name, found)
    const bot = texts.has(m.name); if (!bot && !here.test(text)) continue
    text.split('\n').forEach((line, i) => {
      const seen = bot ? [...line.matchAll(foreign)].map((x) => x[0]) : here.test(line) ? [here.exec(line)![0]] : []
      for (const s of new Set(seen)) if (plan.locals.length < 50) plan.locals.push({ file: m.name, line: i + 1, text: s.slice(0, 120) }); else plan.localsMore++
    })
  }
  plan.secrets = [...findings.values()].slice(0, 200).map((f) => ({ ...f, lines: f.lines.slice(0, 20) }))
  plan.needs = [...needs.list.values()].slice(0, 200)
  plan.name = boxName(code[0]?.name ?? '') || boxName(chosen[0]!.name) || 'my-box'
  plan.description = chosen.map((b) => b.name).join(zh ? '、' : ', ')
  Object.assign(plan, recipe(lists, input.lang)); plan.bytes = [...plan.bots, ...plan.code].reduce((sum, x) => sum + x.bytes, 0)
  const downloads = path.join(home, 'Downloads'); plan.out = path.join(show(fs.existsSync(downloads) ? downloads : home, home), `${plan.name}.box`)
  // First what the owner may not expect; what is in .gitignore they know.
  const order = ['secret', 'env', 'unreadable', 'link', 'special', 'orca', 'built', 'ignored', 'chosen']; left.sort((a, b) => order.indexOf(a.why) - order.indexOf(b.why))
  plan.leftMore = Math.max(0, left.length - 300); plan.left = left.slice(0, 300)
  return { plan, codeNames, members, findings, values }
}
const member = (name: string, i: Item): Member => i.link !== undefined ? { name, link: i.link } : { name, exec: i.exec, file: { abs: i.abs, size: i.size } }

export const makePlan = async (known: Known, projects: string[], input: PlanInput, tell: Tell, signal: AbortSignal): Promise<Plan> => (await gather(known, projects, input, tell, signal)).plan

export async function writePackage(known: Known, projects: string[], input: ExportInput, tell: Tell, signal: AbortSignal): Promise<ExportResult> {
  if (boxName(input.name) !== input.name) throw new Problem('bad-name')
  if (input.ports.some((p) => !Number.isInteger(p) || p < 1024 || p > 65535) || new Set(input.ports).size !== input.ports.length) throw new Problem('bad-ports')
  const typed = input.out.trim().replace(/^~(?=$|[\\/])/, os.homedir()); if (!path.isAbsolute(typed)) throw new Problem('bad-out')
  const folder = real(path.dirname(typed)); if (!folder || !fs.statSync(folder).isDirectory()) throw new Problem('no-out-folder', show(path.dirname(typed)))
  let out = path.join(folder, path.basename(typed)); if (!out.endsWith('.box')) out += '.box'
  if (inside(out, botsFolder())) throw new Problem('bad-out')
  const st = fs.statSync(out, { throwIfNoEntry: false }); if (st?.isDirectory()) throw new Problem('bad-out'); if (st && !input.replace) return { state: 'exists', show: show(out) }
  const first = input.dockerfile.split(/\r?\n/).find((l) => !/^\s*(#|$)/.test(l)) ?? '', froms = input.dockerfile.split(/\r?\n/).map((l) => /^FROM\s+(\S+)/.exec(l)?.[1]).filter(Boolean)
  if (!/^FROM botbox(\s|$)/.test(first) || froms[froms.length - 1] !== 'botbox') throw new Problem('bad-dockerfile')

  const { plan, codeNames, members, findings, values } = await gather(known, projects, { ...input, out }, tell, signal), needs = input.needs.filter((n) => nameOk(n.name))
  const box = { format: 1, name: input.name, description: input.description.trim(), bots: plan.bots.map((b) => b.folder), ...(codeNames.length ? { code: codeNames } : {}), ...(input.ports.length ? { ports: input.ports } : {}), ...(needs.length ? { needs: needs.map((n) => ({ name: n.name, ...(n.for.trim() ? { for: n.for.trim() } : {}), ...(n.default ? { default: n.default } : {}) })) } : {}) }
  const own: [string, string][] = [['box.json', JSON.stringify(box, null, 2) + '\n'], ['Dockerfile', input.dockerfile.replace(/\n*$/, '\n')]]
  if (input.init.trim()) own.push(['init.sh', input.init.replace(/\r\n/g, '\n').replace(/\n*$/, '\n')])
  if (input.start.command.trim()) own.push(['start.sh', startScript(input.start.folder, input.start.command, input.lang)])
  if (needs.length) own.push(['env.example.yaml', envExample(needs, input.name, input.lang)])
  for (const [file, text] of own) { const found = scan(file, text, values); if (found) findings.set(file, found) }
  // The files may have changed since the owner looked at them, so nothing goes along that they did not decide about.
  const undecided = [...findings.values()].filter((f) => !input.decisions[f.file]); if (undecided.length) return { state: 'undecided', secrets: undecided.slice(0, 200) }
  const drop = new Set(Object.keys(input.decisions).filter((f) => input.decisions[f] === 'drop' && findings.has(f)))
  if (drop.has('box.json') || drop.has('Dockerfile')) throw new Problem('secret-in-settings')
  const keep = members.filter((m) => !drop.has(m.name)), names = new Set(keep.map((m) => m.name)), folders = new Set([...names].flatMap((x) => x.split('/').slice(0, -1).map((_p, i, all) => all.slice(0, i + 1).join('/'))))
  const all: Member[] = [...own.filter(([f]) => !drop.has(f)).map(([name, data]) => ({ name, data, exec: name.endsWith('.sh') })), ...keep.filter((m) => { if (m.link === undefined) return true; const to = path.posix.join(path.posix.dirname(m.name), m.link); return names.has(to) || folders.has(to) })]
  for (const c of plan.code) if (!all.some((m) => m.name.startsWith(`code/${c.name}/`))) throw new Problem('empty-folder', c.show)
  const bytes = await writeBox(out, all, (done) => { if (done % 50 === 0 || done === all.length) tell({ step: 'pack', done, of: all.length }) }, signal)
  return { state: 'saved', path: out, show: show(out), file: path.basename(out), bytes, env: needs.some((n) => !n.default), agents: [...new Set(plan.bots.map((b) => b.agent))] }
}
