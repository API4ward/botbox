// The panel: choose bots, choose their code, look at the package, export. All reading and writing is done by the worker.
import { atom, Badge, Button, Callout, Card, Checkbox, Code, Collapsible, EmptyState, env, Field, Heading, Input, List, ListItem, plugin, Progress, RadioGroup, read, Row, Select, Separator, set, Spinner, Stack, Text, Textarea, update, type PanelContext } from 'orca'
import type { BotRow, Candidate, ExportResult, Jobs, JobState, Plan, ScanResult, Step } from './protocol'
import { size, words } from './text'

// What the person chose stays when the panel is closed. What the worker found does not: it is read again.
type Page = 'bots' | 'code' | 'review' | 'done'
const page = atom<Page>('page', 'bots', { persist: 'plugin' })
const chosen = atom<string[]>('chosen', [], { persist: 'plugin' })
const folders = atom<string[]>('folders', [], { persist: 'plugin' })
/** Ticks that differ from what was proposed. */
const ticks = atom<Record<string, boolean>>('ticks', {}, { persist: 'plugin' })

const bots = atom<BotRow[] | null>(null), partial = atom(false)
const found = atom<ScanResult | null>(null), plan = atom<Plan | null>(null), saved = atom<Extract<ExportResult, { state: 'saved' }> | null>(null)
const busy = atom<{ kind: keyof Jobs; at: Step } | null>(null), failure = atom<{ kind: keyof Jobs | 'bots'; code: string; detail: string } | null>(null), exists = atom<string | null>(null)
const folder = atom(''), ports = atom(''), decisions = atom<Record<string, 'keep' | 'drop'>>({})
interface Draft { name: string; description: string; out: string; init: string; dockerfile: string; command: string; folder: string; needs: { name: string; for: string; from: string; default: string; on: boolean }[] }
const draft = atom<Draft | null>(null)

const t = () => words(env.locale), lang = () => /^zh\b/i.test(env.locale) ? 'zh' as const : 'en' as const
const errorOf = (e: unknown): { code: string; detail: string } => ({ code: (e as { code?: string }).code ?? 'failed', detail: (e as Error).message ?? '' })

let turn = 0
async function run<K extends keyof Jobs>(kind: K, input: Jobs[K]['input'], then: (result: Jobs[K]['output']) => void): Promise<void> {
  const mine = ++turn; set(failure, null); set(exists, null); set(busy, { kind, at: { step: 'look', done: 0, of: 0 } })
  try {
    const { id } = await plugin.request('job.start', { kind, input })
    for (;;) {
      if (mine !== turn) return
      const state: JobState = await plugin.request('job.wait', { id }); if (mine !== turn) return
      if (state.state === 'running') { set(busy, { kind, at: state.at }); continue }
      set(busy, null); if (state.state === 'done') then(state.result as Jobs[K]['output']); else set(failure, { kind, code: state.code, detail: state.detail }); return
    }
  } catch (e) { if (mine === turn) { set(busy, null); set(failure, { kind, ...errorOf(e) }) } }
}
const look = (): void => { set(found, null); if (read(chosen).length) void run('scan', { bots: read(chosen), folders: read(folders) }, (r) => { set(found, r); if (r.refused.length) update(folders, (all) => all.filter((f) => !r.refused.some((x) => x.path === f))) }); else { turn++; set(busy, null) } }
const ticked = (c: Candidate): boolean => read(ticks)[c.path] ?? c.pick
function check(): void {
  const code = read(found)?.code.filter(ticked).map((c) => c.path) ?? []
  set(plan, null); void run('plan', { bots: read(chosen), code, lang: lang() }, (p) => {
    set(plan, p); update(decisions, (d) => Object.fromEntries(Object.entries(d).filter(([f]) => p.secrets.some((s) => s.file === f))))
    // A second look keeps what was written already.
    update(draft, (d) => d ? { ...d, needs: p.needs.map((n) => d.needs.find((x) => x.name === n.name) ?? { ...n, default: '', on: true }) } : { name: p.name, description: p.description, out: p.out, init: p.init, dockerfile: p.dockerfile, command: '', folder: p.code[0]?.name ?? '', needs: p.needs.map((n) => ({ ...n, default: '', on: true })) })
  })
}
const portList = (): number[] | null => { const all = read(ports).split(/[\s,，、]+/).filter(Boolean).map(Number); return all.every((p) => Number.isInteger(p) && p >= 1024 && p <= 65535) && new Set(all).size === all.length ? all : null }
const nameOk = (name: string): boolean => /^[a-z][a-z0-9-]{0,30}$/.test(name) && name !== 'proxy' && name !== 'disk'
function save(replace: boolean): void {
  const d = read(draft), p = read(plan), list = portList(); if (!d || !p || !list) return
  void run('export', {
    bots: read(chosen), code: read(found)?.code.filter(ticked).map((c) => c.path) ?? [], lang: lang(), name: d.name, description: d.description, out: d.out, init: d.init, dockerfile: d.dockerfile, replace, ports: list, decisions: read(decisions),
    start: { command: d.command, ...(d.folder ? { folder: d.folder } : {}) }, needs: d.needs.filter((n) => n.on).map((n) => ({ name: n.name, for: n.for, ...(n.default ? { default: n.default } : {}) }))
  }, (r) => {
    if (r.state === 'exists') set(exists, r.show)
    else if (r.state === 'undecided') set(plan, { ...p, secrets: [...p.secrets.filter((s) => !r.secrets.some((x) => x.file === s.file)), ...r.secrets] })
    else { set(saved, r); set(page, 'done') }
  })
}
const loadBots = (): void => { set(failure, null); void plugin.request('bots.list').then((r) => {
  set(bots, r.bots); set(partial, r.partial); update(chosen, (all) => all.filter((id) => r.bots.some((b) => b.id === id)))
  if (!read(chosen).length || read(page) === 'done') set(page, 'bots')
  if (read(page) === 'review') void run('scan', { bots: read(chosen), folders: read(folders) }, (s) => { set(found, s); check() }); else look()
}, (e: unknown) => set(failure, { kind: 'bots', ...errorOf(e) })) }
export function setup(ctx: PanelContext): () => void { void ctx; loadBots(); return () => { turn++ } }

function choose(id: string, on: boolean): void { update(chosen, (all) => on ? [...all.filter((x) => x !== id), id] : all.filter((x) => x !== id)); set(draft, null); look() }
function go(to: Page): void { set(page, to); set(failure, null); set(exists, null); if (to === 'review') { set(draft, null); check() } else if (!read(found) && read(busy)?.kind !== 'scan') look() }
function addFolder(): void { const f = read(folder).trim(); if (!f) return; set(folder, ''); update(folders, (all) => [...all.filter((x) => x !== f), f]); look() }

function Failure() {
  const f = read(failure); if (!f) return null
  return <Callout tone="danger" title={t().failed(f.code, f.detail)}>{f.kind === 'export' ? null : <Button size="sm" variant="outline" onPress={() => f.kind === 'bots' ? loadBots() : f.kind === 'scan' ? look() : check()}>{t().retry}</Button>}</Callout>
}
function Busy() {
  const b = read(busy); if (!b) return null
  const label = b.at.step === 'pack' ? t().packing : t().working
  return b.at.step === 'look' || !b.at.of ? <Spinner label={label} /> : <Progress label={label} value={Math.round(100 * b.at.done / b.at.of)} />
}
const Head = ({ n, title, hint }: { n: number; title: string; hint?: string }) => <Stack gap="xs"><Text muted size="xs">{t().step(n)}</Text><Heading level={2}>{title}</Heading>{hint ? <Text muted size="sm">{hint}</Text> : null}</Stack>

function Bots() {
  const w = t(), all = read(bots), picked = read(chosen), extra = read(found)?.bots ?? []
  if (!all) return read(failure) ? <Failure /> : <Spinner label={w.loading} />
  if (!all.length) return <EmptyState icon="bot" title={w.noBots} description={w.noBotsHint} />
  return <Stack gap="md">
    <Head n={1} title={w.bots} hint={w.botsHint} />
    {read(partial) ? <Callout tone="warning" title={w.partial} /> : null}
    <Stack gap="sm">{all.map((b) => <Checkbox key={b.id} label={b.name} description={b.for || b.agent} checked={picked.includes(b.id)} onChange={(on) => choose(b.id, on)} />)}</Stack>
    {extra.map((m) => <Callout key={`${m.by}-${m.id}`} tone="neutral" icon="link" title={w.mentions(m.by, m.name, m.file)}><Button size="sm" variant="outline" onPress={() => choose(m.id, true)}>{w.add(m.name)}</Button></Callout>)}
    <Failure />
    <Row justify="end"><Button disabled={!picked.length} onPress={() => go('code')}>{w.next}</Button></Row>
  </Stack>
}

function describe(c: Candidate): string {
  const w = t(), from = c.found.slice(0, 3).map(w.found).concat(c.found.length > 3 ? [w.more(c.found.length - 3)] : []).join(w.comma)
  const facts = c.problem ? w.failed(c.problem, c.show) : [`${w.files(c.files)}${w.comma}${size(c.bytes)}`, ...(c.dirty ? [w.dirty(c.dirty)] : [])].join(' · ')
  return [c.show, facts, w.foundIn(from), ...(c.found.every((f) => f.where === 'memory') ? [w.memoryOnly] : [])].join('\n')
}
function CodePage() {
  const w = t(), f = read(found), refused = f?.refused[0]
  return <Stack gap="md">
    <Head n={2} title={w.code} hint={w.codeHint} />
    <Busy />
    {f && !f.code.length ? <Text muted>{w.noCode}</Text> : null}
    {f?.code.map((c) => <Stack key={c.path} gap="none">
      <Checkbox label={c.name} checked={ticked(c) && !c.problem && c.files > 0} disabled={!!c.problem || !c.files} onChange={(on) => { update(ticks, (all) => ({ ...all, [c.path]: on })); set(draft, null) }} />
      {describe(c).split('\n').map((line, i) => <Text key={String(i)} size="xs" muted>{line}</Text>)}
    </Stack>)}
    <Failure />
    <Field label={w.addFolder} error={refused ? w.refused[refused.why] : undefined}>
      <Row gap="xs"><Input label={w.addFolder} labelHidden placeholder={w.addFolderPlace} value={read(folder)} onChange={(v) => set(folder, v)} onSubmit={addFolder} /><Button variant="outline" onPress={addFolder} disabled={!read(folder).trim()}>{w.addButton}</Button></Row>
    </Field>
    <Row justify="between"><Button variant="ghost" onPress={() => go('bots')}>{w.back}</Button><Button disabled={!f} onPress={() => go('review')}>{w.next}</Button></Row>
  </Stack>
}

function Secrets({ p }: { p: Plan }) {
  const w = t(), d = read(decisions); if (!p.secrets.length) return null
  return <Callout tone="warning" title={w.secrets}><Stack gap="sm">
    <Text size="sm">{w.secretsHint}</Text>
    {p.secrets.map((s) => <Stack key={s.file} gap="xs">
      <Text size="sm" weight="medium">{s.file}</Text><Text size="xs" muted>{`${w.line(s.lines)} · ${s.kinds.map((k) => w.kinds[k]).join(w.and)}`}</Text>
      <RadioGroup label={s.file} labelHidden orientation="horizontal" value={d[s.file] ?? ''} options={[{ value: 'drop', label: w.drop }, { value: 'keep', label: w.keep }]} onChange={(v) => update(decisions, (all) => ({ ...all, [s.file]: v as 'keep' | 'drop' }))} />
    </Stack>)}
    <Row gap="xs" wrap>{p.secrets.length > 1 ? <Button size="sm" variant="outline" onPress={() => set(decisions, Object.fromEntries(p.secrets.map((s) => [s.file, 'drop' as const])))}>{w.dropAll}</Button> : null}<Button size="sm" variant="outline" icon="refresh" onPress={check}>{w.again}</Button></Row>
  </Stack></Callout>
}
const Contents = ({ p }: { p: Plan }) => {
  const w = t()
  return <Card title={w.contents} description={w.total(size(p.bytes))}><Stack gap="xs">
    {p.bots.map((b) => <Collapsible key={b.folder} title={b.name} description={`${w.model(b.agent, b.model)} · ${w.files(b.count)}`}><Stack gap="none">{b.files.map((f) => <Text key={f} size="xs" muted>{f}</Text>)}{b.count > b.files.length ? <Text size="xs" muted>{w.more(b.count - b.files.length)}</Text> : null}</Stack></Collapsible>)}
    {p.code.map((c) => <Collapsible key={c.name} title={c.name} description={`${w.files(c.files)}${w.comma}${size(c.bytes)}${c.dirty ? ` · ${w.dirty(c.dirty)}` : ''}`}><Stack gap="none">
      <Text size="xs" muted>{c.show}</Text><Text size="xs" muted>{w.folderIn(c.name)}</Text>{c.git ? null : <Text size="xs" muted>{w.noGit}</Text>}
      {c.biggest.length ? <Text size="xs" weight="medium">{w.biggest}</Text> : null}{c.biggest.map((f) => <Text key={f.rel} size="xs" muted>{`${f.rel}${w.comma}${size(f.size)}`}</Text>)}
    </Stack></Collapsible>)}
    <Collapsible title={w.left} description={w.leftCount(p.left.length + p.leftMore)}><Stack gap="none"><Text size="xs">{w.leftHint}</Text>{p.left.slice(0, 100).map((l) => <Text key={l.file} size="xs" muted>{`${l.file}: ${w.why[l.why]}`}</Text>)}{p.left.length + p.leftMore > 100 ? <Text size="xs" muted>{w.more(p.left.length + p.leftMore - 100)}</Text> : null}</Stack></Collapsible>
  </Stack></Card>
}
const edit = (change: Partial<Draft>): void => update(draft, (d) => d && { ...d, ...change })
function NeedsList({ d }: { d: Draft }) {
  const w = t(); if (!d.needs.length) return null
  const change = (name: string, c: Partial<Draft['needs'][number]>): void => edit({ needs: d.needs.map((n) => n.name === name ? { ...n, ...c } : n) })
  return <Card title={w.needs} description={w.needsHint}><Stack gap="xs">{d.needs.map((n) => <Collapsible key={n.name} title={n.name} description={n.on ? n.for || w.needFrom(n.from) : w.needOff}><Stack gap="sm">
    <Text size="xs" muted>{w.needFrom(n.from)}</Text>
    <Checkbox label={w.needOn} checked={n.on} onChange={(on) => change(n.name, { on })} />
    {n.on ? <Input label={w.needFor} value={n.for} onChange={(v) => change(n.name, { for: v })} /> : null}{n.on ? <Input label={w.needDefault} value={n.default} onChange={(v) => change(n.name, { default: v })} /> : null}
  </Stack></Collapsible>)}</Stack></Card>
}
function Review() {
  const w = t(), p = read(plan), d = read(draft), b = read(busy)
  if (!p || !d) return <Stack gap="md"><Head n={3} title={w.review} /><Busy /><Failure /><Row><Button variant="ghost" onPress={() => go('code')}>{w.back}</Button></Row></Stack>
  const open = p.secrets.filter((s) => !read(decisions)[s.file]).length, badPorts = !portList(), badName = !nameOk(d.name), exporting = b?.kind === 'export', there = read(exists)
  const locals = p.locals.filter((l) => read(decisions)[l.file] !== 'drop')
  return <Stack gap="md">
    <Head n={3} title={w.review} />
    <Secrets p={p} />
    {p.notes.length ? <Callout tone="neutral" icon="info" title={w.notesTitle}><Stack gap="xs">{p.notes.map((n, i) => <Text key={String(i)} size="sm">{w.notes[n.code](n.a, n.b)}</Text>)}</Stack></Callout> : null}
    <Contents p={p} />
    {locals.length ? <Card title={w.locals} description={w.localsHint}><Stack gap="none">{locals.map((l, i) => <Text key={String(i)} size="xs" muted>{`${l.file}:${l.line}  ${l.text}`}</Text>)}{p.localsMore ? <Text size="xs" muted>{w.more(p.localsMore)}</Text> : null}</Stack></Card> : null}
    <Field label={w.name} error={badName ? w.badName : undefined}><Input label={w.name} labelHidden value={d.name} invalid={badName} onChange={(v) => edit({ name: v, ...(d.out.endsWith(`/${d.name}.box`) ? { out: d.out.slice(0, -d.name.length - 4) + v + '.box' } : {}) })} /></Field>
    <Input label={w.about} value={d.description} onChange={(v) => edit({ description: v })} />
    <NeedsList d={d} />
    <Collapsible title={w.run} description={w.runHint}><Stack gap="md">
      <Field label={w.start} description={w.startHint}><Input label={w.start} labelHidden placeholder={w.startPlace} value={d.command} onChange={(v) => edit({ command: v })} /></Field>
      {p.code.length > 1 ? <Select label={w.startIn} value={d.folder} options={p.code.map((c) => ({ value: c.name, label: c.name }))} onChange={(v) => edit({ folder: v })} /> : null}
      <Field label={w.ports} description={w.portsHint} error={badPorts ? w.badPorts : undefined}><Input label={w.ports} labelHidden placeholder={w.portsPlace} value={read(ports)} invalid={badPorts} onChange={(v) => set(ports, v)} /></Field>
      <Field label={w.init} description={w.initHint}><Textarea label={w.init} labelHidden rows={6} value={d.init} onChange={(v) => edit({ init: v })} /></Field>
      <Field label={w.docker} description={w.dockerHint}><Textarea label={w.docker} labelHidden rows={4} value={d.dockerfile} onChange={(v) => edit({ dockerfile: v })} /></Field>
    </Stack></Collapsible>
    <Input label={w.out} value={d.out} onChange={(v) => { edit({ out: v }); set(exists, null) }} />
    {there ? <Callout tone="warning" title={w.exists(there)}><Button size="sm" variant="outline" onPress={() => save(true)}>{w.replace}</Button></Callout> : null}
    <Failure />
    {exporting ? <Busy /> : null}
    {open ? <Text size="sm" tone="warning">{w.undecided(open)}</Text> : null}
    <Row justify="between"><Button variant="ghost" onPress={() => go('code')}>{w.back}</Button><Button icon="package" disabled={!!open || badPorts || badName || !!b || !d.out.trim()} onPress={() => save(false)}>{w.export}</Button></Row>
  </Stack>
}
function Done() {
  const w = t(), s = read(saved); if (!s) return null
  return <Stack gap="md">
    <Callout tone="success" title={w.done}>{`${s.file}${w.comma}${size(s.bytes)}`}</Callout>
    <Stack gap="xs"><Text weight="medium">{w.saved}</Text><Code block>{s.show}</Code></Stack>
    <Stack gap="xs"><Text weight="medium">{w.command}</Text><Code block>{`./box import ${s.file}${s.env ? ' --env env.yaml' : ''}`}</Code>{s.env ? <Text size="sm" muted>{w.envHint}</Text> : null}<Text size="sm" muted>{w.logins(s.agents.join(w.and))}</Text></Stack>
    <Separator />
    <Text size="sm" muted>{w.schedules}</Text><Text size="sm" muted>{w.trust}</Text>
    <Row><Button variant="outline" onPress={() => { set(chosen, []); set(folders, []); set(ticks, {}); set(draft, null); set(ports, ''); set(decisions, {}); set(found, null); go('bots') }}>{w.another}</Button></Row>
  </Stack>
}
export default function Panel() { const at = read(page); return at === 'bots' ? <Bots /> : at === 'code' ? <CodePage /> : at === 'review' ? <Review /> : <Done /> }
