// Writes a tar.gz. By itself, because the tar of a system writes the names of the user and the group, and attributes of the Mac.
import fs from 'node:fs'
import { once } from 'node:events'
import { createGzip } from 'node:zlib'
import { Problem } from './files.ts'

export interface Member { /** Path in the package. */ name: string; exec?: boolean; /** What it holds: text, or a file with its size. */ data?: string | Buffer; file?: { abs: string; size: number }; link?: string }

function header(name: string, size: number, mode: number, type: string, link: string, time: number): Buffer {
  const h = Buffer.alloc(512)
  const octal = (value: number, at: number, length: number): void => { h.write(value.toString(8).padStart(length - 1, '0'), at) }
  h.write(name, 0, 100); octal(mode, 100, 8); octal(0, 108, 8); octal(0, 116, 8); octal(size, 124, 12); octal(time, 136, 12)
  h.fill(' ', 148, 156); h.write(type, 156); h.write(link, 157, 100); h.write('ustar\u000000', 257, 'latin1')
  h.write(h.reduce((sum, b) => sum + b, 0).toString(8).padStart(6, '0') + '\0 ', 148, 'latin1')
  return h
}
const pad = (size: number): Buffer => Buffer.alloc((512 - (size % 512)) % 512)
/** Names that are long or not plain ASCII go into a header of their own (pax), which every tar reads. */
function pax(values: Record<string, string>, time: number): Buffer[] {
  let body = ''
  for (const [key, value] of Object.entries(values)) {
    const rest = ` ${key}=${value}\n`, bytes = Buffer.byteLength(rest)
    let length = bytes + String(bytes).length; if (String(length).length !== String(bytes).length) length = bytes + String(length).length
    body += length + rest
  }
  const data = Buffer.from(body); return [header('pax', data.length, 0o644, 'x', '', time), data, pad(data.length)]
}

export async function writeBox(out: string, members: Member[], step: (done: number) => void, signal?: AbortSignal): Promise<number> {
  const time = Math.floor(Date.now() / 1000), part = `${out}.${process.pid}-${time}.part`
  const file = fs.createWriteStream(part, { flags: 'wx', mode: 0o644 }), gzip = createGzip({ level: 6 })
  let failed: Error | null = null; const fail = (e: Error): void => { failed ??= e }
  file.on('error', (e) => { fail(e); gzip.destroy() }); gzip.on('error', fail); gzip.pipe(file)
  const put = async (bytes: Buffer): Promise<void> => {
    if (failed) throw failed; if (signal?.aborted) throw new Problem('stopped')
    if (bytes.length && !gzip.write(bytes)) await Promise.race([once(gzip, 'drain'), once(gzip, 'close')])
  }
  try {
    await once(file, 'open')
    let done = 0
    for (const m of members) {
      const size = m.link !== undefined ? 0 : m.file ? m.file.size : Buffer.byteLength(m.data ?? ''), link = m.link ?? ''
      const plain = (s: string): boolean => Buffer.byteLength(s) <= 100 && /^[\x20-\x7e]*$/.test(s), extra: Record<string, string> = {}
      if (!plain(m.name)) extra.path = m.name; if (!plain(link)) extra.linkpath = link
      if (Object.keys(extra).length) for (const b of pax(extra, time)) await put(b)
      const short = (s: string): string => plain(s) ? s : s.replace(/[^\x20-\x7e]/g, '_').slice(-100)
      await put(header(short(m.name), size, m.link !== undefined ? 0o777 : m.exec ? 0o755 : 0o644, m.link !== undefined ? '2' : '0', short(link), time))
      if (m.file) {
        let got = 0
        for await (const chunk of fs.createReadStream(m.file.abs, { highWaterMark: 1 << 18 })) { got += (chunk as Buffer).length; if (got > size) break; await put(chunk as Buffer) }
        if (got !== size) throw new Problem('changed', m.name)      // while it was packed
      } else if (m.link === undefined) await put(Buffer.from(m.data ?? ''))
      await put(pad(size)); step(++done)
    }
    await put(Buffer.alloc(1024)); gzip.end(); await once(file, 'close'); if (failed) throw failed
    const { size } = fs.statSync(part); fs.renameSync(part, out); return size
  } catch (e) {
    gzip.destroy(); file.destroy(); fs.rmSync(part, { force: true }); throw failed ?? e
  }
}
