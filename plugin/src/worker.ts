// The plugin's own worker. It reads the bots and the code, and writes the package. It sends nothing anywhere.
import type { OrcaWorkerApi } from 'orca/worker'
import fs from 'node:fs'
import path from 'node:path'
import { Problem } from './files.ts'
import { known, purpose } from './orca.ts'
import { makePlan, scanCode, writePackage } from './plan.ts'
import type { Jobs, JobState, Step } from './protocol.ts'

interface Job { id: number; state: JobState; stop: AbortController; changed: () => void; next: Promise<void> }

export default function activate(orca: OrcaWorkerApi): void {
  let job: Job | null = null, count = 0
  const log = (message: string): void => orca.log(message)
  /** The folders of the projects in Orca on this computer. */
  const projects = async (): Promise<string[]> => {
    const all = await orca.host.call('workspace.list').then((r) => r.workspaces, (e: Error) => { log(`workspace.list: ${e.message}`); return [] })
    return all.filter((w) => (w.hostId ?? 'local') === 'local').map((w) => w.path)
  }

  orca.panels.handle('bots.list', async () => {
    const { bots, partial } = await known(log)
    return { partial, bots: bots.map((b) => { let soul = ''; try { soul = fs.readFileSync(path.join(b.dir, 'SOUL.md'), 'utf8') } catch { /* it has none */ } return { id: b.id, name: b.name, folder: b.folder, agent: b.agent, model: b.model, for: purpose(soul) } }) }
  })

  orca.panels.handle('job.start', ({ kind, input }) => {
    job?.stop.abort()
    const stop = new AbortController(), mine: Job = { id: ++count, state: { state: 'running', at: { step: 'look', done: 0, of: 0 } }, stop, changed: () => {}, next: Promise.resolve() }
    const set = (state: JobState): void => { mine.state = state; const wake = mine.changed; mine.next = new Promise((r) => { mine.changed = r }); wake() }
    mine.next = new Promise((r) => { mine.changed = r }); job = mine
    const tell = (at: Step): void => set({ state: 'running', at })
    const work = async (): Promise<unknown> => {
      const [bots, folders] = await Promise.all([known(log), projects()])
      if (kind === 'scan') return scanCode(bots, folders, input as Jobs['scan']['input'], tell, stop.signal)
      if (kind === 'plan') return makePlan(bots, folders, input as Jobs['plan']['input'], tell, stop.signal)
      return writePackage(bots, folders, input as Jobs['export']['input'], tell, stop.signal)
    }
    work().then((result) => set({ state: 'done', result }), (e: Error & { code?: string }) => {
      if (!(e instanceof Problem)) log(`${kind}: ${e.stack ?? e.message}`)
      set({ state: 'failed', code: e instanceof Problem ? e.code : e.code ?? 'failed', detail: e instanceof Problem ? e.detail : e.message })
    })
    return { id: mine.id }
  })

  orca.panels.handle('job.wait', async ({ id }): Promise<JobState> => {
    if (!job || job.id !== id) return { state: 'failed', code: 'stopped', detail: '' }
    const mine = job
    if (mine.state.state === 'running') await Promise.race([mine.next, new Promise((r) => setTimeout(r, 1000))])
    return mine.state
  })
}
