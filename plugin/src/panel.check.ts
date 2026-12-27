import { defineCheck } from 'orca/testing'
import { bots, requests } from '../test/sample.ts'

const both = { chosen: ['fruit', 'stock'] }
export default defineCheck({
  choose: { requests: requests() },
  mentions: { requests: requests({ scan: () => ({ code: [], refused: [], bots: [{ by: 'Fruit seller', id: 'stock', name: 'Stock keeper', file: 'SOUL.md' }] }) }), persisted: { plugin: { chosen: ['fruit'] } } },
  none: { requests: { ...requests(), 'bots.list': () => ({ bots: [], partial: false }) } },
  offline: { requests: { ...requests(), 'bots.list': () => ({ bots, partial: true }) } },
  code: { requests: requests(), persisted: { plugin: { page: 'code', ...both } } },
  review: { requests: requests(), persisted: { plugin: { page: 'review', ...both } } },
  failed: { requests: requests({ plan: () => ({ state: 'failed', code: 'git-failed', detail: '~/code/stock' }) }), persisted: { plugin: { page: 'review', ...both } } }
})
