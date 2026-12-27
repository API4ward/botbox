// Finds text that looks like a key or a password. Nothing here ever returns what it found, only the line.
export type Kind = 'key' | 'private-key' | 'password' | 'login-in-address' | 'env-value'
export interface Finding { file: string; lines: number[]; kinds: Kind[] }

const KEYS = new RegExp([
  'sk-(?:ant-|proj-|svcacct-|or-)?[A-Za-z0-9_-]{16,}', '[sr]k_(?:live|test)_[A-Za-z0-9]{16,}', 'gh[pousr]_[A-Za-z0-9]{20,}', 'github_pat_[A-Za-z0-9_]{20,}', 'glpat-[A-Za-z0-9_-]{16,}', 'xox[abeoprs]-[A-Za-z0-9-]{10,}', 'xapp-[A-Za-z0-9-]{10,}',
  '(?:AKIA|ASIA)[0-9A-Z]{16}', 'AIza[0-9A-Za-z_-]{30,}', 'ya29\\.[0-9A-Za-z_-]{20,}', 'npm_[A-Za-z0-9]{30,}', 'hf_[A-Za-z0-9]{25,}', 'SG\\.[A-Za-z0-9_-]{16,}\\.[A-Za-z0-9_-]{16,}', 'dop_v1_[a-f0-9]{40,}', 'LTAI[A-Za-z0-9]{12,}',
  '\\d{8,10}:AA[A-Za-z0-9_-]{30,}', 'eyJ[A-Za-z0-9_-]{10,}\\.eyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}', 'tskey-[a-z]+-[A-Za-z0-9-]{16,}', 'AGE-SECRET-KEY-[A-Z0-9]{20,}', 'https://hooks\\.slack\\.com/services/[A-Za-z0-9/]{20,}', 'https://(?:open\\.feishu|open\\.larksuite)\\.(?:cn|com)/open-apis/bot/v2/hook/[a-f0-9-]{20,}'
].map((p) => `(?<![A-Za-z0-9])(?:${p})`).join('|'))
const PRIVATE = /-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY/
const LOGIN = /\b[a-z][a-z0-9+.-]*:\/\/[^\s/:@"'`<>${}]*:([^\s/@"'`<>${}]{3,})@/i
const IN_ADDRESS = /[?&](?:key|api_?key|token|access_token|secret|sig|password)=([^&\s"'`<>${}]{8,})/i
const NAMED = /(?:pass(?:word|wd|phrase)?|pwd|secret|token|api[-_ ]?key|access[-_ ]?key|private[-_ ]?key|auth[-_ ]?key|credentials?|authorization)["'`*]*\s*(?:=>|:=|[:=]|\bis\b)\s*(?:(?:bearer|basic)\s+)?(["'`]?)([^\s"'`,;]{6,})\1/gi
const NAMED_ZH = /(?:密码|口令|密钥|令牌|秘钥)\s*(?:[:：=]|是|为)\s*["'`“]?([\x21-\x7e]{6,})/g
const PLACEHOLDER = /^(?:x{3,}|\*{3,}|\.{3,}|-+|<.*|\[.*|\$.*|%.*|\{.*|your[-_ ].*|my[-_ ].*|change[-_]?me.*|example.*|placeholder.*|dummy.*|test|todo.*|none|null|undefined|true|false|string|str|optional.*|required.*|process\.env.*|os\.(?:environ|getenv).*|import\.meta.*|env\..*|config\..*|self\..*|this\..*|settings\..*|args\..*|options\..*)$/i

const letters = (v: string): boolean => /[A-Za-z]/.test(v) && /\d/.test(v)
/** A value after "password =": not a placeholder and not code, such as a variable or a call. */
const valueLike = (v: string, quoted: boolean): boolean => !PLACEHOLDER.test(v) && !/[()[\]{}<>]/.test(v) && (letters(v) || /[!@#%^&*+~]/.test(v) || (quoted && v.length >= 12 && !/^[a-z]+(?:[-_. /][a-z]+)*$/i.test(v)))

function kindOf(line: string): Kind | null {
  if (PRIVATE.test(line)) return 'private-key'
  if (KEYS.test(line)) return 'key'
  const login = LOGIN.exec(line) ?? IN_ADDRESS.exec(line); if (login && !PLACEHOLDER.test(login[1]!) && !/^(?:pass(?:word)?|pwd|secret|token|key)$/i.test(login[1]!)) return 'login-in-address'
  if (!/[:=：是为]|\bis\b/.test(line)) return null
  for (const m of line.matchAll(NAMED)) if (valueLike(m[2]!, m[1] !== '')) return 'password'
  for (const m of line.matchAll(NAMED_ZH)) if (valueLike(m[1]!, false) || !/^[a-z]+$/i.test(m[1]!)) if (!PLACEHOLDER.test(m[1]!)) return 'password'
  return null
}

/** Is this a value worth looking for in other files? "production" or a port number would be found everywhere. */
export function telling(name: string, value: string): boolean {
  if (PLACEHOLDER.test(value) || /^https?:\/\/(?:localhost|127\.0\.0\.1)[^@]*$/.test(value)) return false
  return value.length >= 6 && (/pass|pwd|secret|token|key|credential|auth|dsn/i.test(name) || (value.length >= 16 && letters(value) && !/[\s/]/.test(value)))
}

export function scan(file: string, text: string, known: Iterable<string>): Finding | null {
  const lines: number[] = [], kinds = new Set<Kind>(), values = [...known].filter((v) => text.includes(v))
  let n = 0
  for (const line of text.split('\n')) {
    n++
    const kind = values.some((v) => line.includes(v)) ? 'env-value' : kindOf(line.length > 20000 ? line.slice(0, 20000) : line)
    if (kind) { kinds.add(kind); lines.push(n) }
  }
  return lines.length ? { file, lines, kinds: [...kinds] } : null
}
