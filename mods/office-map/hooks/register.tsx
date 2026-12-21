import type { EngineInterface, Register } from 'claude-code'

import { mainStatus, registerCat, setHasAgents, setStatus, startCat } from './cat'

const feed = async ($: EngineInterface) => {
  try {
    const list = await $.agent.list()
    setHasAgents(list.some(a => a.status === 'running'))
    setStatus((await $.session.info()).state?.status ?? 'idle')
    const counts = new Map<string, number>()
    const rows = list.map(a => {
      const n = (counts.get(a.type) ?? 0) + 1
      counts.set(a.type, n)

      return `${a.type}\t${a.status}\t${a.name ?? `${a.type}#${n}`}`
    })
    const text = [`main\t${mainStatus()}\tClaude`, ...rows].join('\n')
    await $.fs.write(`${$.plugin.root}/state/${await $.session.id()}.tsv`, `${text}\n`)
  } catch {
    $.ui.log('office-map: feed write failed', { to: 'debug' })
  }
}

const prune = async ($: EngineInterface) => {
  try {
    await $.process.run(
      ['find', `${$.plugin.root}/state`, '-name', '*.tsv', '-mtime', '+1', '-delete'],
      { timeoutMs: 5000 },
    )
  } catch {
    $.ui.log('office-map: prune failed', { to: 'debug' })
  }
}

export const register: Register = on => {
  registerCat(on)

  on('session.start', async ($, e, next) => {
    void prune($)
    startCat($)
    $.clock.every(2000, () => void feed($))

    return next(e)
  })
}
