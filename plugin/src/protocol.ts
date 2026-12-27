// What the panel asks the worker. Paths and file names go to the panel, contents and values never do.
import type { Refusal } from './paths.ts'
import type { Why } from './files.ts'
import type { Finding } from './secrets.ts'
import type { Lang } from './recipe.ts'

export interface BotRow { id: string; name: string; folder: string; agent: string; model: string; for: string }
export type Where = 'soul' | 'skill' | 'tools' | 'config' | 'file' | 'memory' | 'orca' | 'you'
export interface Found { where: Where; bot?: string; file?: string }
export interface Candidate { path: string; show: string; name: string; files: number; bytes: number; dirty: number; git: boolean; found: Found[]; pick: boolean; problem?: string }
export interface Mentioned { by: string; id: string; name: string; file: string }
export interface ScanResult { code: Candidate[]; bots: Mentioned[]; refused: { path: string; why: Refusal }[] }

export interface PlanInput { bots: string[]; code: string[]; lang: Lang; out?: string }
export interface PlanBot { folder: string; name: string; agent: string; model: string; bytes: number; files: string[]; count: number }
export interface PlanCode { name: string; show: string; files: number; bytes: number; dirty: number; git: boolean; biggest: { rel: string; size: number }[] }
export interface PlanNeed { name: string; for: string; from: string }
export type NoteCode = 'agent' | 'name' | 'sign-in' | 'headers' | 'conflict' | 'need-name' | 'unparsed' | 'unchecked' | 'renamed'
export interface Note { code: NoteCode; a: string; b?: string }
export interface Plan {
  name: string; description: string; bots: PlanBot[]; code: PlanCode[]
  left: { file: string; why: Why }[]; leftMore: number
  needs: PlanNeed[]; secrets: Finding[]; locals: { file: string; line: number; text: string }[]; localsMore: number
  notes: Note[]; dockerfile: string; init: string; out: string; bytes: number
}
export interface ExportInput extends PlanInput {
  name: string; description: string; needs: { name: string; for: string; default?: string }[]; decisions: Record<string, 'keep' | 'drop'>
  dockerfile: string; init: string; start: { folder?: string; command: string }; ports: number[]; out: string; replace: boolean
}
export type ExportResult = { state: 'saved'; path: string; show: string; file: string; bytes: number; env: boolean; agents: string[] } | { state: 'exists'; show: string } | { state: 'undecided'; secrets: Finding[] }

export interface Jobs { scan: { input: { bots: string[]; folders: string[] }; output: ScanResult }; plan: { input: PlanInput; output: Plan }; export: { input: ExportInput; output: ExportResult } }
export type Step = { step: 'look' | 'read' | 'pack'; done: number; of: number }
export type JobState = { state: 'running'; at: Step } | { state: 'done'; result: unknown } | { state: 'failed'; code: string; detail: string }

declare module 'orca' {
  interface PluginRequests {
    'bots.list': { output: { bots: BotRow[]; partial: boolean } }
    /** Long work goes on between requests: start it, then wait for it again and again. A new job stops the one before. */
    'job.start': { input: { kind: keyof Jobs; input: unknown }; output: { id: number } }
    'job.wait': { input: { id: number }; output: JobState }
  }
}
