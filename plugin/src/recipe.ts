// The files that make the package run somewhere else: Dockerfile, init.sh, start.sh and env.example.yaml.
import path from 'node:path'
import type { Need } from './needs.ts'

export type Lang = 'en' | 'zh'
const say = (lang: Lang, en: string, zh: string): string => lang === 'zh' ? zh : en
export const quote = (s: string): string => /^[\w./@%+=:,-]+$/.test(s) ? s : `'${s.replace(/'/g, `'\\''`)}'`

export interface Code { name: string; files: string[] }
/** How the dependencies are installed, from the lock files. What is not certain is a comment. */
export function recipe(code: Code[], lang: Lang): { dockerfile: string; init: string } {
  const sure: string[] = [], maybe: string[] = []; let uv = false
  const hint = (at: string, command: string, en: string, zh: string): void => { maybe.push(`# ${say(lang, en, zh)}\n# (cd ${quote(at)} && ${command})`) }
  for (const c of code) {
    const files = new Set(c.files), dirs = new Set(c.files.map((f) => path.posix.dirname(f)).filter((d) => d === '.' || d.split('/').length <= 2))
    const nodeDone: string[] = []
    for (const dir of [...dirs].sort()) {
      const at = dir === '.' ? c.name : `${c.name}/${dir}`, has = (f: string): boolean => files.has(dir === '.' ? f : `${dir}/${f}`)
      const run = (command: string): void => { sure.push(`(cd ${quote(at)} && ${command})`) }
      const covered = nodeDone.some((d) => d === '.' || dir.startsWith(d + '/'))      // part of a workspace
      if (has('pnpm-lock.yaml')) { run('pnpm install --frozen-lockfile'); nodeDone.push(dir) }
      else if (has('package-lock.json') || has('npm-shrinkwrap.json')) { run('npm ci --no-fund --no-audit'); nodeDone.push(dir) }
      else if (has('yarn.lock')) { hint(at, 'npx -y yarn install --frozen-lockfile', 'yarn.lock: botbox has no yarn. This works for yarn 1:', 'yarn.lock：botbox 里没有 yarn，yarn 1 可以这样装：'); nodeDone.push(dir) }
      else if (has('bun.lock') || has('bun.lockb')) { hint(at, 'npx -y bun install --frozen-lockfile', 'bun.lock: botbox has no bun. Perhaps:', 'bun.lock：botbox 里没有 bun，也许可以：'); nodeDone.push(dir) }
      else if (has('package.json') && !covered) hint(at, 'npm install', 'package.json without a lock file:', 'package.json 没有锁文件：')
      if (has('uv.lock')) { uv = true; run('uv sync --frozen') }
      else if (has('poetry.lock')) hint(at, 'python3 -m venv --clear .venv && .venv/bin/pip install -q poetry && .venv/bin/poetry install', 'poetry.lock: not tried:', 'poetry.lock：没有试过：')
      else if (has('Pipfile.lock')) hint(at, 'python3 -m venv --clear .venv && .venv/bin/pip install -q pipenv && .venv/bin/pipenv sync', 'Pipfile.lock: not tried:', 'Pipfile.lock：没有试过：')
      else if (has('requirements.txt')) run('python3 -m venv --clear .venv && .venv/bin/pip install -q -r requirements.txt')
      else if (has('pyproject.toml')) hint(at, 'python3 -m venv --clear .venv && .venv/bin/pip install -q -e .', 'pyproject.toml without a lock file:', 'pyproject.toml 没有锁文件：')
      for (const [file, command, pkg] of [['go.mod', 'go build ./...', 'golang-go'], ['Cargo.toml', 'cargo build --release', 'cargo'], ['Gemfile.lock', 'bundle install', 'ruby-bundler'], ['composer.lock', 'composer install', 'composer']] as const)
        if (has(file) && (dir === '.' || !files.has(file))) hint(at, command, `${file}: needs ${pkg}, see Dockerfile:`, `${file}：需要 ${pkg}，写在 Dockerfile 里：`)
    }
  }
  const docker = ['FROM botbox']
  if (uv) docker.push('RUN python3 -m venv /opt/uv && /opt/uv/bin/pip install -q uv && ln -s /opt/uv/bin/uv /usr/local/bin/uv')
  docker.push(say(lang, '# For more system software:', '# 要更多系统软件：'), '# RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends sqlite3 >/dev/null && rm -rf /var/lib/apt/lists/*')
  const init = !sure.length && !maybe.length ? '' : ['#!/bin/bash', say(lang, '# Runs once at the import, in ~/project, and again if it failed.', '# 导入时在 ~/project 里运行一次，失败后会再运行。'), 'set -euo pipefail', ...sure, ...maybe].join('\n') + '\n'
  return { dockerfile: docker.join('\n') + '\n', init }
}

export function startScript(folder: string | undefined, command: string, lang: Lang): string {
  const one = !/[;&|\n]|^\s*(cd|export|if|for|while|exec)\b/.test(command) && !/^\s*\w+=/.test(command)
  return ['#!/bin/bash', say(lang, '# Runs at every start of the project.', '# 项目每次启动时运行。'), ...(folder ? [`cd ${quote(folder)}`] : []), one ? `exec ${command.trim()}` : command.trim()].join('\n') + '\n'
}

export function envExample(needs: Need[], box: string, lang: Lang): string {
  const line = (s: string): string => s.replace(/\s+/g, ' ').trim()
  return [say(lang, `# Copy this to env.yaml, fill in the values after the colon and a space, then: ./box import ${box}.box --env env.yaml`, `# 复制成 env.yaml，在冒号和空格后面填上值，再运行：./box import ${box}.box --env env.yaml`),
    ...needs.flatMap((n) => { const why = [line(n.for), n.default !== undefined ? say(lang, `without a value it is: ${line(n.default)}`, `不填就是：${line(n.default)}`) : ''].filter(Boolean).join(say(lang, '; ', '；')); return [...(why ? [`# ${why}`] : []), `${n.name}:`] })].join('\n') + '\n'
}
