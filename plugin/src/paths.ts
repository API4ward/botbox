// Finds paths of this computer in text, and the project folder that a path belongs to.
// A path in text has no clear end ("/a/My Shop is ..."), so the folders on disk decide it: each part must be an entry that exists.
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'

/** What a mention passes through: after `end` characters of the text it is at the folder or file `abs`. */
export interface Step { end: number; abs: string }
export interface Mention { start: number; end: number; steps: Step[] }

const entries = new Map<string, string[]>()
/** Forgets what the folders held; call it before each new scan. */
export function forget(): void { entries.clear() }
function list(dir: string): string[] {
  let names = entries.get(dir)
  if (!names) {
    try { names = fs.readdirSync(dir).sort((a, b) => b.length - a.length) } catch { names = [] }
    entries.set(dir, names)
  }
  return names
}

export const show = (abs: string, home = os.homedir()): string => abs === home ? '~' : abs.startsWith(home + path.sep) ? '~' + abs.slice(home.length) : abs
export function real(p: string): string | null { try { return fs.realpathSync(p) } catch { return null } }
export const inside = (p: string, dir: string): boolean => p === dir || p.startsWith(dir.endsWith(path.sep) ? dir : dir + path.sep)

// As text may write a name: as it is, for a shell, or in an address.
const forms = (name: string): string[] => {
  const all = [name]
  if (/[^\w.\-\u0080-\uffff]/.test(name)) all.push(name.replace(/[^\w.\-\u0080-\uffff]/g, '\\$&'))
  const address = encodeURI(name); if (address !== name) all.push(address)
  return all
}
const over = (text: string, at: number): boolean => at >= text.length || !/[\w-]/.test(text[at]!) && !(text[at] === '.' && /\w/.test(text[at + 1] ?? ''))
const START = process.platform === 'win32' ? /~[\\/]|\$HOME\/|\$\{HOME\}\/|[A-Za-z]:[\\/]/g : /~\/|\$HOME\/|\$\{HOME\}\/|\//g

export function findPaths(text: string, home = os.homedir()): Mention[] {
  const found: Mention[] = []
  START.lastIndex = 0
  for (let m = START.exec(text); m; m = START.exec(text)) {
    const start = m.index, before = text[start - 1] ?? ''
    if (/[\w.~/\\}-]/.test(before) && text.slice(Math.max(0, start - 7), start) !== 'file://') continue
    const atHome = m[0][0] === '~' || m[0][0] === '$'
    let at = START.lastIndex, abs = atHome ? home : path.parse(path.resolve(m[0])).root
    const steps: Step[] = atHome ? [{ end: at - 1, abs }] : []
    for (;;) {
      let next = 0, name = ''
      for (const entry of list(abs)) {
        for (const form of forms(entry)) if (form.length > next && text.startsWith(form, at) && (/[\\/]/.test(text[at + form.length] ?? '') || over(text, at + form.length))) { next = form.length; name = entry }
        if (next) break
      }
      if (!next) break
      abs = path.join(abs, name); at += next; steps.push({ end: at, abs })
      if (!/[\\/]/.test(text[at] ?? '')) break
      at++
    }
    if (!steps.length) continue
    const end = steps[steps.length - 1]!.end
    found.push({ start, end, steps })
    START.lastIndex = Math.max(end, START.lastIndex)
  }
  return found
}

const SYSTEM = ['/bin', '/boot', '/dev', '/etc', '/lib', '/lib32', '/lib64', '/proc', '/run', '/sbin', '/snap', '/sys', '/usr', '/Applications', '/Library', '/System', '/cores', '/private/etc', '/nix', '/opt/homebrew', '/home/linuxbrew', 'C:\\Windows', 'C:\\Program Files', 'C:\\Program Files (x86)', 'C:\\ProgramData']
/** Here only a git repository counts as a project. */
const SHARED = ['/opt', '/var', '/srv', '/tmp', '/private/var', '/private/tmp', os.tmpdir(), real(os.tmpdir()) ?? '/tmp']
const BROAD = ['Desktop', 'Documents', 'Downloads', 'Library', 'Movies', 'Music', 'Pictures', 'Public', 'Videos', 'Templates', '桌面', '文档', '下载', '图片', '音乐', '视频']
const MARKERS = ['package.json', 'pyproject.toml', 'requirements.txt', 'setup.py', 'Cargo.toml', 'go.mod', 'Gemfile', 'composer.json', 'pom.xml', 'build.gradle', 'Makefile', 'docker-compose.yml', 'compose.yaml', 'deno.json']

export interface Places { home: string; /** Folders that are never code: where Orca keeps its bots and its own data. */ never: string[]; /** Projects that Orca knows. */ projects: string[] }
export type Refusal = 'missing' | 'not-a-folder' | 'system' | 'too-broad' | 'orca'

/** Why this folder cannot be packed as code, or null. `abs` is a real path. */
export function refusal(abs: string, places: Places): Refusal | null {
  if (places.never.some((dir) => inside(abs, dir) || inside(dir, abs))) return inside(places.home, abs) ? 'too-broad' : 'orca'
  if (inside(places.home, abs) || abs === path.parse(abs).root) return 'too-broad'
  if (SYSTEM.some((dir) => inside(abs, dir))) return 'system'
  if (SHARED.includes(abs) || path.dirname(abs) === path.parse(abs).root || path.dirname(abs) === '/Volumes' || /^\/mnt\/[a-z]$/.test(abs)) return 'too-broad'
  if (inside(abs, places.home)) {
    const top = path.relative(places.home, abs).split(path.sep)
    if (top[0]!.startsWith('.') || top[0] === 'Library' || top[0] === 'AppData') return 'system'
    if (top.length === 1 && BROAD.includes(top[0]!)) return 'too-broad'
  }
  return null
}
const has = (dir: string, name: string): boolean => fs.existsSync(path.join(dir, name))

/** The git repository or project folder that a path belongs to, or null if that would be too much or not the owner's. */
export function projectOf(abs: string, places: Places): string | null {
  const at = real(abs); if (!at) return null
  let dir = at; try { if (!fs.statSync(at).isDirectory()) dir = path.dirname(at) } catch { return null }
  const up: string[] = []
  for (let d = dir; !inside(places.home, d) && d !== path.dirname(d); d = path.dirname(d)) up.push(d)
  const ok = (d: string | undefined): string | null => d !== undefined && !refusal(d, places) ? d : null
  const git = ok(up.find((d) => has(d, '.git'))); if (git) return git
  const known = ok(up.find((d) => places.projects.includes(d))); if (known) return known
  const marked = ok(up.find((d) => MARKERS.some((name) => has(d, name)))); if (marked) return marked
  if (SHARED.some((s) => path.dirname(dir) === s) && dir !== at) return null
  return ok(dir)
}
