// Lists what of a folder goes into the package, and what stays here and why.
import { execFile } from 'node:child_process'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { inside, real } from './paths.ts'

export interface Item { /** Path in the folder, with "/". */ rel: string; abs: string; size: number; exec: boolean; /** Of a link: where it leads, relative. */ link?: string }
export type Why = 'secret' | 'env' | 'built' | 'ignored' | 'orca' | 'link' | 'special' | 'unreadable' | 'chosen'
export interface Left { rel: string; why: Why }
export interface Listing { items: Item[]; left: Left[]; /** Files with names of settings: .env and its examples. */ env: string[]; git: boolean; dirty: number; bytes: number }

export class Problem extends Error { constructor(readonly code: string, readonly detail = '') { super(detail || code) } }
export const MAX_FILES = 100_000

const git = (cwd: string, args: string[], signal?: AbortSignal): Promise<string | null> => new Promise((resolve) => {
  // core.fsmonitor could start a program; without optional locks git changes nothing in the repository.
  execFile('git', ['--no-optional-locks', '-c', 'core.fsmonitor=false', '-c', 'core.quotePath=false', ...args], { cwd, maxBuffer: 1 << 29, signal }, (error, out) => resolve(error ? null : out))
})

const NEVER = new Set(['.git', '.hg', '.svn', 'node_modules', '.venv', '__pycache__', '.pytest_cache', '.mypy_cache', '.ruff_cache', '.tox', '.nox', '.gradle', '.turbo', '.parcel-cache', '.next', '.nuxt', '.svelte-kit', '.terraform', '.ipynb_checkpoints', '.idea', '.DS_Store', 'Thumbs.db', 'desktop.ini'])
/** Results of a build, unless git keeps them. */
const BUILT = new Set(['dist', 'build', 'out', 'target', 'coverage', 'venv', 'env'])
const BUILT_BY: Record<string, string[]> = { target: ['Cargo.toml', 'pom.xml'], venv: ['venv/pyvenv.cfg'], env: ['env/pyvenv.cfg'] }
const BUILDS = ['package.json', 'pyproject.toml', 'setup.py', 'build.gradle', 'CMakeLists.txt', 'Makefile', 'go.mod']
const COMPILED = /\.(pyc|pyo|class|o|obj|tsbuildinfo)$/i

const EXAMPLE = /\.(example|sample|template|dist|defaults?)$/i
export const isEnv = (name: string): boolean => /^\.env(rc)?$|^\.env\.|\.env$/i.test(name) && !EXAMPLE.test(name)
export const isEnvExample = (name: string): boolean => (/^\.?env\./i.test(name) || /\.env\./i.test(name)) && EXAMPLE.test(name)
/** Files that hold a key or a login, by their name. */
export function isSecret(rel: string): boolean {
  const parts = rel.toLowerCase().split('/'), name = parts[parts.length - 1]!
  if (parts.some((p) => ['.ssh', '.aws', '.gnupg', '.azure', '.gcloud', '.kube', '.docker'].includes(p))) return true
  if (/\.(pem|key|p12|pfx|p8|jks|keystore|kdbx|ovpn|ppk|asc|gpg|mobileprovision)$/.test(name)) return true
  if (/^(id_(rsa|dsa|ecdsa|ed25519)|\.netrc|_netrc|\.pypirc|\.git-credentials|\.htpasswd|\.pgpass|\.my\.cnf|kubeconfig|\.dev\.vars|\.vault-token|oauth_token|\.boto)$/.test(name)) return true
  return /^(.*[-_.])?(credentials?|service[-_]?account[-\w]*|client[-_]secrets?[-\w.]*|secrets?|auth|tokens?|cookies?|session)\.(json|ya?ml|toml|txt|ini|db|sqlite)$/.test(name) || name === 'credentials'
}

interface Options { /** Names that are left out at the top of the folder. */ top?: Set<string>; /** Links that lead out are copied if they are below this. */ follow?: string; signal?: AbortSignal; except?: string }

export async function listFolder(root: string, options: Options = {}): Promise<Listing> {
  const { signal } = options, left: Left[] = [], env: string[] = [], names: string[] = [], tracked = new Set<string>()
  const isGit = fs.existsSync(path.join(root, '.git')) && await git(root, ['rev-parse', '--git-dir'], signal) !== null
  let dirty = 0
  const cut = (out: string | null): string[] => (out ?? '').split('\0').filter(Boolean)
  const mustList = (out: string | null): string[] => { if (out === null) throw new Problem('git-failed', root); return cut(out) }
  if (isGit) {
    for (const f of mustList(await git(root, ['ls-files', '-z', '--cached'], signal))) { tracked.add(f); names.push(f) }
    names.push(...mustList(await git(root, ['ls-files', '-z', '--others', '--exclude-standard'], signal)))
    dirty = cut(await git(root, ['status', '--porcelain', '-z', '--untracked-files=all', '--no-renames'], signal)).length
    for (const f of cut(await git(root, ['ls-files', '-z', '--others', '--ignored', '--exclude-standard', '--directory'], signal))) {
      if (!f.endsWith('/') && isEnv(path.posix.basename(f))) env.push(f)
      left.push({ rel: f, why: whyIgnored(f) })
    }
  } else {
    // An empty repository somewhere else, so that git applies .gitignore here too, and nothing is written into the folder.
    const empty = fs.mkdtempSync(path.join(os.tmpdir(), 'botbox-export-'))
    try {
      const made = await git(empty, ['init', '-q', '--bare', '.'], signal), base = ['--git-dir', empty, '--work-tree', root]
      const skip = ['node_modules', '.venv', '__pycache__'].flatMap((n) => ['--exclude', n])
      const out = made === null ? null : await git(root, [...base, 'ls-files', '-z', '--others', '--exclude-standard', ...skip], signal)
      if (out === null) { if (signal?.aborted) throw new Problem('stopped'); walk(root, '', names) } else names.push(...cut(out))
      if (out !== null) for (const f of cut(await git(root, [...base, 'ls-files', '-z', '--others', '--ignored', '--exclude-standard', ...skip, '--directory'], signal))) {
        if (!f.endsWith('/') && isEnv(path.posix.basename(f))) env.push(f)
        left.push({ rel: f, why: whyIgnored(f) })
      }
    } finally { fs.rmSync(empty, { recursive: true, force: true }) }
  }

  const items = new Map<string, Item>(), links: { rel: string; abs: string }[] = [], leftDirs = new Set<string>(), builds = new Map<string, boolean>()
  const leave = (rel: string, why: Why): void => { if (!leftDirs.has(rel)) { leftDirs.add(rel); left.push({ rel, why }) } }
  let seen = 0
  for (const rel of new Set(names)) {
    if (++seen % 2000 === 0) { await new Promise((r) => setImmediate(r)); if (signal?.aborted) throw new Problem('stopped') }
    if (seen > MAX_FILES) throw new Problem('too-many-files', root)
    const parts = rel.replace(/\/$/, '').split('/'), name = parts[parts.length - 1]!
    if (options.top?.has(parts[0]!.toLowerCase())) { leave(parts[0]!, 'orca'); continue }
    if (options.top && parts[0] === '.orca' && rel !== '.orca/bot-tools.json') { leave(rel, 'orca'); continue }
    const never = parts.findIndex((p) => NEVER.has(p) || p.startsWith('._'))
    if (never >= 0) { if (!/^(\.git|\.DS_Store|\._)/.test(parts[never]!)) leave(parts.slice(0, never + 1).join('/'), 'built'); continue }
    if (!tracked.has(rel)) {
      const built = parts.findIndex((p, i) => i < parts.length - 1 && BUILT.has(p) && isBuilt(root, parts.slice(0, i), p, builds))
      if (built >= 0) { leave(parts.slice(0, built + 1).join('/'), 'built'); continue }
    }
    if (COMPILED.test(name)) { leave(rel, 'built'); continue }
    if (isEnv(name)) { env.push(rel); leave(rel, 'env'); continue }
    if (isEnvExample(name)) env.push(rel)
    if (isSecret(rel)) { leave(rel, 'secret'); continue }
    const abs = path.join(root, rel)
    if (abs === options.except) continue
    let st: fs.Stats; try { st = fs.lstatSync(abs) } catch { continue }      // deleted, but not committed
    if (st.isSymbolicLink()) links.push({ rel, abs })
    else if (st.isDirectory()) {      // a submodule, or a repository in this one
      if (!fs.existsSync(path.join(abs, '.git'))) continue
      const sub = await listFolder(abs, { signal, except: options.except }), at = rel.replace(/\/$/, '')
      for (const i of sub.items) items.set(`${at}/${i.rel}`, { ...i, rel: `${at}/${i.rel}` })
      left.push(...sub.left.map((l) => ({ ...l, rel: `${at}/${l.rel}` }))); env.push(...sub.env.map((e) => `${at}/${e}`)); dirty += sub.dirty
    } else if (!st.isFile()) leave(rel, 'special')
    else {
      try { fs.accessSync(abs, fs.constants.R_OK) } catch { leave(rel, 'unreadable'); continue }
      items.set(rel, { rel, abs, size: st.size, exec: (st.mode & 0o111) !== 0 })
    }
  }

  // A link may stay if what it leads to is in the package too: the import refuses the others.
  const base = real(root)!, dirs = new Set<string>()
  for (const rel of items.keys()) for (let d = path.posix.dirname(rel); d !== '.' && !dirs.has(d); d = path.posix.dirname(d)) dirs.add(d)
  for (const { rel, abs } of links) {
    const to = real(abs)
    const target = to && inside(to, base) ? path.relative(base, to).split(path.sep).join('/') : null
    if (target && (items.has(target) || dirs.has(target))) { items.set(rel, { rel, abs, size: 0, exec: false, link: path.posix.relative(path.posix.dirname(rel), target) }); continue }
    if (to && target === null && options.follow && rel.startsWith(options.follow + '/')) {      // a skill that is kept somewhere else
      if (fs.statSync(to).isDirectory()) {
        const sub = await listFolder(to, { signal })
        for (const i of sub.items) items.set(`${rel}/${i.rel}`, { ...i, rel: `${rel}/${i.rel}` })
        left.push(...sub.left.map((l) => ({ ...l, rel: `${rel}/${l.rel}` }))); env.push(...sub.env.map((e) => `${rel}/${e}`)); continue
      }
      if (!isEnv(path.basename(to)) && !isSecret(to)) { const st = fs.statSync(to); items.set(rel, { rel, abs: to, size: st.size, exec: (st.mode & 0o111) !== 0 }); continue }
    }
    leave(rel, 'link')
  }
  const all = [...items.values()].sort((a, b) => a.rel < b.rel ? -1 : 1)
  return { items: all, left, env: [...new Set(env)], git: isGit, dirty, bytes: all.reduce((sum, i) => sum + i.size, 0) }
}
function whyIgnored(rel: string): Why {
  const parts = rel.replace(/\/$/, '').split('/'), name = parts[parts.length - 1]!
  return isEnv(name) ? 'env' : isSecret(rel) ? 'secret' : parts.some((p) => NEVER.has(p) || BUILT.has(p)) || COMPILED.test(name) ? 'built' : 'ignored'
}
function isBuilt(root: string, parent: string[], name: string, known: Map<string, boolean>): boolean {
  const key = [...parent, name].join('/'); let is = known.get(key)
  if (is === undefined) known.set(key, is = (BUILT_BY[name] ?? BUILDS).some((f) => fs.existsSync(path.join(root, ...parent, f))))
  return is
}
/** Without git: everything but what never goes along. */
function walk(root: string, rel: string, names: string[]): void {
  let list: fs.Dirent[]; try { list = fs.readdirSync(path.join(root, rel), { withFileTypes: true }) } catch { return }
  for (const e of list) {
    const at = rel ? `${rel}/${e.name}` : e.name
    if (NEVER.has(e.name)) continue
    if (e.isDirectory()) walk(root, at, names); else names.push(at)
    if (names.length > MAX_FILES) throw new Problem('too-many-files', root)
  }
}

/** The text of a file, or null if it is not text. */
export function readText(abs: string): string | null {
  const bytes = fs.readFileSync(abs)
  if (bytes.subarray(0, 8000).includes(0)) return null
  try { return new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(bytes) } catch { return null }
}
