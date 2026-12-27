// Made-up answers of the worker, for the tests of the panel and for "orca plugin check" and "shot --scenario".
import type { BotRow, ExportResult, JobState, Jobs, Plan, ScanResult } from '../src/protocol'

export const bots: BotRow[] = [
  { id: 'fruit', name: 'Fruit seller', folder: 'fruit', agent: 'opencode', model: 'opencode/claude-haiku-5-5', for: 'Knows the prices of the fruit shop.' },
  { id: 'stock', name: 'Stock keeper', folder: 'stock', agent: 'claude', model: 'claude-sonnet-5-6', for: 'Counts what is in the store room and orders more.' },
  { id: 'poet', name: 'Poet', folder: 'poet', agent: 'codex', model: '', for: '' }
]
export const scan: ScanResult = {
  bots: [], refused: [],
  code: [
    { path: '/h/code/shop api', show: '~/code/shop api', name: 'shop api', files: 12, bytes: 34_000, dirty: 0, git: false, found: [{ where: 'soul', bot: 'Fruit seller', file: 'SOUL.md' }, { where: 'tools', bot: 'Fruit seller', file: '.orca/bot-tools.json' }], pick: true },
    { path: '/h/code/stock', show: '~/code/stock', name: 'stock', files: 48, bytes: 2_100_000, dirty: 3, git: true, found: [{ where: 'soul', bot: 'Stock keeper', file: 'SOUL.md' }], pick: true },
    { path: '/h/code/notes', show: '~/code/notes', name: 'notes', files: 2, bytes: 900, dirty: 0, git: false, found: [{ where: 'memory', bot: 'Fruit seller' }], pick: false }
  ]
}
export const plan: Plan = {
  name: 'shop-api', description: 'Fruit seller, Stock keeper', bytes: 2_140_000, out: '~/Downloads/shop-api.box', init: '#!/bin/bash\nset -euo pipefail\n(cd stock && npm ci --no-fund --no-audit)\n', dockerfile: 'FROM botbox\n',
  bots: [{ folder: 'fruit', name: 'Fruit seller', agent: 'opencode', model: 'claude-haiku-5-5', bytes: 3000, files: ['SOUL.md', 'skills/prices/SKILL.md'], count: 2 }, { folder: 'stock', name: 'Stock keeper', agent: 'claude', model: 'claude-sonnet-5-6', bytes: 1000, files: ['SOUL.md'], count: 1 }],
  code: [{ name: 'shop-api', show: '~/code/shop api', files: 12, bytes: 34_000, dirty: 0, git: false, biggest: [] }, { name: 'stock', show: '~/code/stock', files: 48, bytes: 2_100_000, dirty: 3, git: true, biggest: [] }],
  left: [{ file: 'code/stock/id_rsa', why: 'secret' }, { file: 'code/stock/.env', why: 'env' }, { file: 'bots/fruit/MEMORY.md', why: 'orca' }], leftMore: 0,
  needs: [{ name: 'SHOP_PASSWORD', for: 'for the tool shop of Fruit seller', from: 'bots/fruit/.orca/bot-tools.json' }, { name: 'STOCK_URL', for: 'where the stock is kept', from: 'code/stock/.env.example' }],
  secrets: [{ file: 'code/stock/notes.txt', lines: [2], kinds: ['password'] }], locals: [{ file: 'bots/fruit/SOUL.md', line: 9, text: '~/elsewhere/old.txt' }], localsMore: 0, notes: [{ code: 'renamed', a: 'shop api', b: 'shop-api' }]
}
export const saved: ExportResult = { state: 'saved', path: '/h/Downloads/shop-api.box', show: '~/Downloads/shop-api.box', file: 'shop-api.box', bytes: 610_000, env: true, agents: ['opencode', 'claude'] }

type Answers = { [K in keyof Jobs]?: (input: Jobs[K]['input']) => Jobs[K]['output'] | JobState }
/** A worker that answers at once. */
export function requests(answers: Answers = {}): { 'bots.list': () => { bots: BotRow[]; partial: boolean }; 'job.start': (i: { kind: keyof Jobs; input: unknown }) => { id: number }; 'job.wait': () => JobState } {
  let last: JobState = { state: 'failed', code: 'stopped', detail: '' }, id = 0
  const all: Answers = { scan: () => scan, plan: () => plan, export: () => saved, ...answers }
  return {
    'bots.list': () => ({ bots, partial: false }),
    'job.start': ({ kind, input }) => { const r = (all[kind] as (i: unknown) => object)(input); last = 'state' in r && ['running', 'done', 'failed'].includes((r as JobState).state) ? r as JobState : { state: 'done', result: r }; return { id: ++id } },
    'job.wait': () => last
  }
}
