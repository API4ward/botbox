// The values that the package needs, taken from .env files and from the settings of tools: their names, never what they hold.
export interface Need { name: string; for: string; default?: string }
/** What gather() learns on the way: the values stay in the worker, to look for them in the other files. */
export class Needs {
  readonly list = new Map<string, Need & { from: string }>()
  readonly values = new Map<string, Set<string>>()
  readonly refused = new Set<string>()
  add(name: string, from: string, value = '', why = ''): void {
    if (!nameOk(name)) { this.refused.add(name); return }
    const old = this.list.get(name)
    if (!old) this.list.set(name, { name, for: why, from }); else if (!old.for) old.for = why
    if (value) (this.values.get(name) ?? this.values.set(name, new Set()).get(name)!).add(value)
  }
}
/** The same rule as env.jq of botbox. */
export const nameOk = (name: string): boolean => /^[A-Za-z][A-Za-z0-9_]*$/.test(name) && !/^(PATH|HOME|USER|LOGNAME|SHELL|LOGINS|ORCA_.*)$/.test(name)

/** Lines "NAME=value" of a .env file. The comment above a line explains it, but only in an example: elsewhere it can hold anything. */
export function readEnv(text: string, example: boolean): { name: string; value: string; why: string }[] {
  const found: { name: string; value: string; why: string }[] = []; let above: string[] = []
  for (const line of text.replace(/^\ufeff/, '').split(/\r?\n/)) {
    const m = /^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/.exec(line)
    if (m) {
      const quoted = /^(["'])(.*?)\1/.exec(m[2]!), value = quoted ? quoted[2]! : m[2]!.replace(/\s+#.*$/, '').trim()
      found.push({ name: m[1]!, value, why: example ? above.join(' ').slice(0, 200) : '' }); above = []
    } else if (/^\s*#/.test(line) && !/^\s*#\s*[A-Za-z_]\w*\s*=/.test(line)) { const words = line.replace(/^\s*#+\s*/, '').trim(); if (words && !/^[-=#*\s]+$/.test(words)) above.push(words) } else above = []
  }
  return found
}

const REFERENCE = /\$\{([A-Za-z_]\w*)(?::-[^}]*)?\}|\{env:([A-Za-z_]\w*)\}/g
const upper = (s: string): string => s.replace(/([a-z])([A-Z])/g, '$1_$2').replace(/[^A-Za-z0-9]+/g, '_').replace(/^[^A-Za-z]+|_+$/g, '').toUpperCase()
type Json = null | boolean | number | string | Json[] | { [key: string]: Json }
type Obj = { [key: string]: Json }
const isObj = (v: Json | undefined): v is Obj => typeof v === 'object' && v !== null && !Array.isArray(v)
export interface Notes { signIn: string[]; headers: string[] }
/** The names of the headers that Orca keeps for a tool, or none. */
export type HeadersOf = (tool: string) => Promise<string[]>

/** One value: what it refers to is a need; anything else becomes a need, and `write` says how this file refers to one. */
function take(needs: Needs, value: string, name: string, from: string, why: string, write: (name: string) => string): string {
  const refs = [...value.matchAll(REFERENCE)].map((m) => m[1] ?? m[2]!)
  if (refs.length) { for (const r of refs) needs.add(r, from, '', why); return value }
  const scheme = /^(Bearer|Basic|Token)\s+(.+)$/i.exec(value)
  needs.add(name, from, scheme ? scheme[2]! : value, why); return (scheme ? scheme[1] + ' ' : '') + write(name)
}
const headerName = (tool: string, header: string): string => `${upper(tool) || 'TOOL'}_${/^authorization$/i.test(header) ? 'TOKEN' : upper(header)}`

/** .orca/bot-tools.json. A tool that is a program gets the values of the project from its environment, so its env goes away.
 *  With headers in this file no chat of the bot starts in a project: Orca wants to lock them with a keyring. So `program`, package/header-tool.js, adds them. */
export async function cleanTools(text: string, program: string, headersOf: HeadersOf, from: string, why: (tool: string) => string, needs: Needs, notes: Notes): Promise<string> {
  const all = JSON.parse(text) as Json; if (!isObj(all)) throw new Error('not an object')
  for (const s of Array.isArray(all.servers) ? all.servers : []) if (isObj(s)) {
    const tool = String(s.name ?? '')
    if (isObj(s.env)) { for (const [k, v] of Object.entries(s.env)) needs.add(k, from, String(v), why(tool)); delete s.env }
    if (typeof s.url !== 'string') continue
    const headers = Object.entries(isObj(s.headers) ? s.headers : {}).map(([k, v]) => `${k}: ${take(needs, String(v), headerName(tool, k), from, why(tool), (n) => '$' + n)}`)
    // Orca keeps headers and sign-ins somewhere else, and tells only the names of the headers.
    if (s.credential !== undefined) for (const k of await headersOf(tool)) { const n = `${upper(tool) || 'TOOL'}_${upper(k)}`; needs.add(n, from, '', `${why(tool)}, ${k}: …`); headers.push(`${k}: $${n}`) }
    if (headers.length) { Object.assign(s, { command: 'node', args: [program, s.url, ...headers] }); delete s.url; notes.headers.push(tool) } else if (s.credential !== undefined) notes.signIn.push(tool)
    delete s.headers; delete s.credential
  }
  return JSON.stringify(all, null, 2) + '\n'
}

/** opencode.json and .mcp.json: settings of programs, which have their own way to refer to a value. */
export function cleanConfig(text: string, opencode: boolean, from: string, why: (tool: string) => string, needs: Needs): string {
  let all: Json; try { all = JSON.parse(text) as Json } catch { all = JSON.parse(plainJson(text)) as Json }
  const write = (n: string): string => opencode ? `{env:${n}}` : `\${${n}}`
  const go = (node: Json, name: string): void => {
    if (Array.isArray(node)) { for (const v of node) go(v, name); return }
    if (!isObj(node)) return
    for (const [k, v] of Object.entries(node)) {
      if (/^(env|environment|headers)$/.test(k) && isObj(v)) {
        for (const [n, value] of Object.entries(v)) if (typeof value === 'string') v[n] = take(needs, value, k === 'headers' ? headerName(name, n) : nameOk(n) ? n : `${upper(name)}_${upper(n)}`, from, why(name), write)
      } else if (typeof v === 'string' && v && /(api[-_]?key|token|secret|password)$/i.test(k)) node[k] = take(needs, v, `${upper(name) || 'OPENCODE'}_${upper(k)}`, from, why(name), write)
      else go(v, k === 'options' || k === 'oauth' ? name : k)
    }
  }
  go(all, ''); return JSON.stringify(all, null, 2) + '\n'
}
/** JSON without comments and without commas before a closing bracket. */
export const plainJson = (text: string): string => text.replace(/^\ufeff/, '').replace(/("(?:[^"\\]|\\.)*")|\/\/[^\n]*|\/\*[\s\S]*?\*\//g, (_, s: string | undefined) => s ?? '').replace(/("(?:[^"\\]|\\.)*")|,(?=\s*[}\]])/g, (_, s: string | undefined) => s ?? '')
