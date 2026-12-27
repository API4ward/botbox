import { afterEach, assert, mockHost, mount, test, type TestPanel } from 'orca/testing'
import { plan, requests, saved, scan } from '../test/sample.ts'
import * as module from './panel'
import type { ExportInput } from './protocol'

let panel: TestPanel | undefined
afterEach(async () => { if (panel) { assert.deepEqual([panel.errors, panel.warnings, panel.refusals], [[], [], []]); await panel.unmount(); panel = undefined } })
const show = async (answers: Parameters<typeof requests>[0] = {}, locale = 'en', persisted: Record<string, unknown> = {}): Promise<TestPanel> => panel = await mount(module, { host: mockHost({ capabilities: ['workspace:read'], requests: requests(answers) }), locale, persisted: { plugin: persisted } })

test('from the bots to the package', async () => {
  let sent: ExportInput | undefined
  const p = await show({ export: (i) => { sent = i; return saved } })
  await p.toggle({ label: 'Fruit seller' }); await p.toggle({ label: 'Stock keeper' }); await p.press({ text: 'Next' })
  assert.equal(p.valueOf({ label: 'shop api' }), true); assert.equal(p.valueOf({ label: 'notes' }), false); await p.press({ text: 'Next' })
  // Nothing goes out before the person decided about the possible secret.
  assert.ok(p.find({ text: 'Decide about 1 file above first.' })); await p.press({ text: 'Export' }).catch(() => {}); assert.equal(sent, undefined)
  await p.select({ label: 'code/stock/notes.txt', type: 'RadioGroup' }, 'drop'); await p.toggle({ type: 'Collapsible', text: /How it runs/ }).catch(() => {})
  await p.press({ text: 'Export' })
  assert.deepEqual([sent!.bots, sent!.code, sent!.decisions, sent!.replace, sent!.out], [['fruit', 'stock'], ['/h/code/shop api', '/h/code/stock'], { 'code/stock/notes.txt': 'drop' }, false, '~/Downloads/shop-api.box'])
  assert.deepEqual(sent!.needs.map((n) => n.name), ['SHOP_PASSWORD', 'STOCK_URL'])
  assert.ok(p.find({ text: './box import shop-api.box --env env.yaml' })); assert.ok(p.find({ text: /Scheduled tasks are not in the package/ }))
})
test('offers a bot that a chosen one mentions', async () => {
  const p = await show({ scan: (i) => ({ ...scan, bots: i.bots.length === 1 ? [{ by: 'Fruit seller', id: 'stock', name: 'Stock keeper', file: 'SOUL.md' }] : [] }) })
  await p.toggle({ label: 'Fruit seller' }); await p.press({ text: 'Add Stock keeper' }); assert.equal(p.valueOf({ label: 'Stock keeper' }), true); assert.equal(p.find({ text: 'Add Stock keeper' }), null)
})
test('a folder that cannot be used is refused with the reason', async () => {
  const p = await show({ scan: (i) => ({ ...scan, refused: i.folders.map((path) => ({ path, why: 'too-broad' as const })) }) }, 'en', { page: 'code', chosen: ['fruit'] })
  await p.type({ label: 'Add a folder', type: 'Input' }, '~', { submit: true }); assert.ok(p.find({ text: /too large a part/ }) ?? JSON.stringify(p.tree()).includes('too large a part'))
})
test('a file that is there already is replaced only when asked', async () => {
  const p = await show({ plan: () => ({ ...plan, secrets: [] }), export: (i) => i.replace ? saved : { state: 'exists', show: '~/Downloads/shop-api.box' } }, 'en', { page: 'review', chosen: ['fruit'] })
  await p.press({ text: 'Export' }); await p.press({ text: 'Replace it' }); assert.ok(p.find({ text: 'Exported' }) ?? JSON.stringify(p.tree()).includes('Exported'))
})
test('speaks Chinese in a Chinese Orca, and says what went wrong', async () => {
  const p = await show({ plan: () => ({ state: 'failed', code: 'git-failed', detail: '~/code/stock' }) }, 'zh-CN', { page: 'review', chosen: ['fruit'] })
  const all = JSON.stringify(p.tree()); assert.ok(all.includes('检查并导出') && all.includes('git 读不了 ~/code/stock')); assert.ok(p.find({ text: '重试' }))
})
