// Asks Orca on this computer for its bots. The plugin API has no call for them, so this uses the socket that the orca command uses.
import fs from 'node:fs'
import net from 'node:net'
import os from 'node:os'
import path from 'node:path'

export interface Bot { id: string; name: string; folder: string; dir: string; agent: string; model: string }
export interface Known { bots: Bot[]; /** Workspaces that Orca lists under a bot. */ work: { botId: string; path: string }[]; /** Orca did not answer, so the models are missing. */ partial: boolean }

export function dataFolder(): string {
  if (process.env.ORCA_USER_DATA_PATH) return process.env.ORCA_USER_DATA_PATH
  const home = os.homedir()
  return process.platform === 'darwin' ? path.join(home, 'Library', 'Application Support', 'orca') : process.platform === 'win32' ? path.join(process.env.APPDATA ?? home, 'orca') : path.join(process.env.XDG_CONFIG_HOME ?? path.join(home, '.config'), 'orca')
}
export const botsFolder = (): string => path.join(os.homedir(), '.orca', 'bots')

function call(method: string, params: object = {}): Promise<unknown> {
  return new Promise((resolve, reject) => {
    const { transports, authToken } = JSON.parse(fs.readFileSync(path.join(dataFolder(), 'orca-runtime.json'), 'utf8')) as { transports: { kind: string; endpoint: string }[]; authToken: string }
    const to = transports.find((t) => t.kind === 'unix' || t.kind === 'named-pipe'); if (!to) throw new Error('no socket')
    const chunks: Buffer[] = [], socket = net.connect(to.endpoint, () => socket.write(JSON.stringify({ id: 'botbox', authToken, method, params }) + '\n'))
    socket.setTimeout(10_000, () => socket.destroy(new Error('no answer'))); socket.on('error', reject); socket.on('close', () => reject(new Error('closed')))
    socket.on('data', (part: Buffer) => {
      chunks.push(part); if (!part.includes(10)) return
      for (const line of Buffer.concat(chunks).toString('utf8').split('\n').slice(0, -1)) {
        let r: { id?: string; ok?: boolean; result?: unknown; error?: { message?: string } }; try { r = JSON.parse(line) } catch { continue }
        if (r.id === 'botbox') { if (r.ok) resolve(r.result); else reject(new Error(r.error?.message ?? method)); socket.destroy() }
      }
    })
  })
}

/** The names of the headers that Orca keeps for a tool of a bot. It never tells the values. */
export const headersOf = (botId: string, name: string): Promise<string[]> => call('bots.tools.details', { botId, name }).then((r) => ((r as { server?: { headers?: { key: string }[] } }).server?.headers ?? []).map((h) => h.key), () => [])

const text = (v: unknown): string => typeof v === 'string' ? v : ''
interface RawBot { id?: string; name?: string; folder?: string; folderWorkspaceId?: string; agent?: string; launch?: { model?: string } }
interface RawWork { worktreeId?: string; path?: string; bot?: string; botHome?: boolean; hostId?: string }

export async function known(log: (message: string) => void): Promise<Known> {
  const root = botsFolder()
  try {
    const bots = ((await call('bots.list')) as { bots: RawBot[] }).bots
    const work = await call('worktree.ps').then((r) => (r as { worktrees: RawWork[] }).worktrees, (e: Error) => { log(`worktree.ps: ${e.message}`); return [] as RawWork[] })
    const here = bots.flatMap((b): Bot[] => {
      if (!b.id || !b.name || !b.folder) return []
      const home = work.find((w) => w.botHome && w.worktreeId === `folder:${b.folderWorkspaceId}`)?.path
      return [{ id: b.id, name: b.name, folder: b.folder, dir: home ?? path.join(root, b.folder), agent: text(b.agent), model: text(b.launch?.model) }]
    }).filter((b) => fs.existsSync(b.dir))
    return { bots: here, partial: false, work: work.flatMap((w) => { const b = !w.botHome && w.bot && w.path && (w.hostId ?? 'local') === 'local' ? here.find((x) => x.name === w.bot) : undefined; return b ? [{ botId: b.id, path: w.path! }] : [] }) }
  } catch (e) {
    log(`bots.list: ${(e as Error).message}; reading bot.json instead`)
    let names: string[] = []; try { names = fs.readdirSync(root) } catch { /* there are no bots */ }
    const bots = names.sort().flatMap((folder): Bot[] => {
      try { const b = JSON.parse(fs.readFileSync(path.join(root, folder, 'bot.json'), 'utf8')) as RawBot; return b.name ? [{ id: b.id ?? folder, name: b.name, folder, dir: path.join(root, folder), agent: text(b.agent), model: '' }] : [] } catch { return [] }
    })
    return { bots, work: [], partial: true }
  }
}
/** The folder that Orca makes for a bot with this name; "bot" for one without Latin letters. */
export function folderFor(name: string): string {
  const slug = name.normalize('NFKD').toLowerCase().replace(/(\p{M}+)|[^a-z0-9]+/gu, (_all, marks: string | undefined) => marks ? '' : '-').replace(/^-+|-+$/g, '').slice(0, 40).replace(/-+$/, '')
  return !slug ? 'bot' : /^(con|prn|aux|nul|com\d|lpt\d)$/.test(slug) ? `${slug}-bot` : slug
}
/** What a bot is for: the first paragraph of its SOUL.md, as Orca shows it. */
export function purpose(soul: string): string {
  const first = soul.replace(/\r\n/g, '\n').trim().split(/\n\s*\n/).map((p) => p.replace(/\s*\n\s*/g, ' ').trim()).find((p) => p && !p.startsWith('#'))
  return !first || /^Describe .+ here: what it is for, how it talks, and what it must never do\.$/.test(first) ? '' : first.length > 160 ? first.slice(0, 159).trimEnd() + '…' : first
}
