import type { EngineInterface, On, SessionState } from 'claude-code'

type Cat = {
  ms: number
  steps: number[]
  once: boolean
  left: string[][]
  right: string[][]
}

const TICK_MS = 250
const SPAWN_MS = 2500
const HURT_MS = 2000
const DONE_MS = 12000
// Most tools finish in well under a second; without this their pose would only flash by.
const HOLD_MS = 2500
const QUEUE_MAX = 2
const QUIET_MS = 5000
const HOME_TICKS = 20
const GAP = 3
const MIN_ROOM = 4
const MARK = /( *)\x1b\[(\d);(\d);0m.*?\x1b\[0;0m/g

const READ_COMMAND =
  /^\s*(?:cd\s+\S+\s*(?:&&|;)\s*)?(?:cat|ls|grep|rg|find|fd|head|tail|sed -n|tree|wc|stat|jq|git (?:log|diff|show|status|blame))\b/
const TOOLS: Record<string, string> = {
  Read: 'sneak',
  Grep: 'sneak',
  Glob: 'sneak',
  LSP: 'sneak',
  ToolSearch: 'sneak',
  WebSearch: 'sneak',
  WebFetch: 'sneak',
  Edit: 'dig',
  MultiEdit: 'dig',
  Write: 'dig',
  NotebookEdit: 'dig',
  Bash: 'run',
}
const TOOL_POSES = new Set(Object.values(TOOLS))
const BUSY_POSES = new Set([...TOOL_POSES, 'walk', 'push'])
const STREAMING = new Set(['thinking', 'responding', 'tool-input'])
const IDLE_POSES = ['sit', 'tail', 'tilt', 'rest', 'yes', 'no']

let cats: Record<string, Cat> = {}
let script: string[] = []
let color = ''

let status: SessionState['status'] = 'idle'
let wasBusy = false
let doneAt = 0
let bornAt = 0
let hurtUntil = 0
let isHungry = false
let mealUntil = 0
let compacting = 0
let hasAgents = false
let isWorking = false
let mode = ''
let activeAt = 0
let tool = ''
let toolsRunning = 0
let queue: string[] = []

let base = ''
let pose = 'sit'
let since = 0
let ticks = 0
let isHunting = false
let idleUntil = 0
let isShown = false
let room = 0
// Cells walked to the left of the spot next to the clock.
let offset = 0
let heading: 1 | -1 = 1
let homeStep = 0
let drawn = ''

export const setStatus = (next: SessionState['status']) => {
  status = next
  if (next === 'busy') {
    if (!wasBusy) {
      activeAt = Date.now()
    }
    wasBusy = true
    isHungry = false
    mealUntil = 0
  } else if (next === 'idle' && wasBusy) {
    wasBusy = false
    doneAt = Date.now()
    isHungry = true
    isHunting = false
    queue = []
  }
}

export const setHasAgents = (next: boolean) => {
  hasAgents = next
}

const isDone = () => Date.now() - doneAt < DONE_MS

export const mainStatus = () => (status === 'busy' ? 'running' : isDone() ? 'completed' : 'idle')

const isGoingHome = () => status === 'idle' && offset > 0

const idlePose = (now: number) => {
  if (!IDLE_POSES.includes(pose)) {
    idleUntil = 0
  }
  if (now < idleUntil) {
    return pose
  }
  const others = IDLE_POSES.filter(p => p !== pose)
  const next = idleUntil === 0 ? 'sit' : (others[Math.floor(Math.random() * others.length)] ?? 'sit')
  const cat = cats[next]
  idleUntil = now + (cat ? cat.ms * cat.left.length * 2 : HOLD_MS)

  return next
}

const wantedPose = (now: number) => {
  if (base === 'dance') return 'dance'
  if (now - bornAt < SPAWN_MS) return 'spawn'
  if (now < hurtUntil) return 'hurt'
  if (compacting > 0) return 'poop'
  if (status === 'busy') {
    if (queue[0]) return queue[0]
    if (now - activeAt > QUIET_MS) return idlePose(now)
    if (toolsRunning > 0) return tool

    return hasAgents ? 'push' : 'walk'
  }
  if (isGoingHome()) return 'run'
  if (isHungry) {
    isHungry = false
    mealUntil = now + DONE_MS
  }
  if (now < mealUntil) return 'eat'
  if (base === 'dead' || base === 'scared' || base === 'sleep') return base

  return idlePose(now)
}

const setPose = (next: string, now: number) => {
  pose = next
  since = now
  ticks = 0
  if (next === 'sneak') {
    isHunting = true
  } else if (next === 'pounce') {
    isHunting = false
    const leap = cats.pounce?.steps.reduce((sum, step) => sum + step, 0) ?? 0
    if (heading === 1 ? offset + leap > room : offset < leap) {
      heading = heading === 1 ? -1 : 1
    }
  }
}

const updatePose = (now: number) => {
  if (isWorking && STREAMING.has(mode)) {
    activeAt = now
  }
  const pounce = cats.pounce
  if (pose === 'pounce' && pounce && now - since < pounce.ms * pounce.left.length) {
    return
  }
  const next = wantedPose(now)
  const isHeld = TOOL_POSES.has(pose) && BUSY_POSES.has(next) && now - since < HOLD_MS && !isGoingHome()
  if (isHeld) {
    return
  }
  if (isHunting && next !== 'sneak' && BUSY_POSES.has(next)) {
    setPose('pounce', now)

    return
  }
  if (next === queue[0]) {
    queue.shift()
  }
  if (next !== pose) {
    setPose(next, now)
  }
}

const walk = () => {
  const steps = cats[pose]?.steps ?? []
  const step = steps[ticks++ % steps.length] ?? 0
  if (room < MIN_ROOM) {
    offset = 0
    heading = 1

    return
  }
  offset = Math.min(offset, room)
  const isHomeward = isGoingHome() && pose !== 'pounce'
  if (!isHomeward) {
    homeStep = 0
  }
  if (step === 0) {
    return
  }
  if (isHomeward) {
    heading = -1
    homeStep ||= Math.max(step, Math.ceil(offset / HOME_TICKS))
  }
  offset += heading * (homeStep || step)
  const isAtEnd = offset >= room || offset <= 0
  offset = Math.max(0, Math.min(offset, room))
  if (isAtEnd && pose !== 'pounce') {
    heading = offset === 0 ? 1 : -1
  }
}

const picture = (now: number) => {
  const cat = cats[pose]
  const side = heading === -1 ? 'right' : 'left'
  const frames = cat?.[side] ?? []
  const n = Math.floor((now - since) / (cat?.ms ?? TICK_MS))
  const at = cat?.once ? Math.min(n, frames.length - 1) : n % frames.length
  const shift = Math.floor(Math.min(offset, room))

  return { rows: frames[at] ?? [], shift, key: `${pose} ${side} ${at} ${shift}` }
}

async function loadCats($: EngineInterface) {
  const wanted = color
  script = []
  try {
    const loaded = JSON.parse(await $.fs.read(`${$.plugin.root}/../../statusline/cat/frames-${wanted}.json`))
    if (wanted === color) {
      ;({ script, cats } = loaded)
      $.ui.invalidate('ui.render')
    }
  } catch {
    $.ui.log('office-map: cat frames not loaded', { to: 'debug' })
  }
}

export function startCat($: EngineInterface) {
  $.clock.every(TICK_MS, () => {
    if (!isShown) {
      return
    }
    const now = Date.now()
    updatePose(now)
    walk()
    if (picture(now).key !== drawn) {
      $.ui.invalidate('ui.render')
    }
  })
}

export const registerCat = (on: On) => {
  on('session.state', ($, e, next) => {
    setStatus(e.status)

    return next(e)
  })

  on('session.compact', async ($, e, next) => {
    if (e.agentId !== undefined || e.trigger === 'precompute') {
      return next(e)
    }
    compacting++
    try {
      return await next(e)
    } finally {
      compacting--
    }
  }).catch(($, e, next) => next(e))

  on('tool.call', async ($, e, next) => {
    activeAt = Date.now()
    if (e.agentId !== undefined) {
      return next(e)
    }
    const isReading = e.tool === 'Bash' && READ_COMMAND.test(String(Reflect.get(e, 'command') ?? ''))
    const found = isReading ? 'sneak' : TOOLS[e.tool]
    if (found) {
      tool = found
      toolsRunning++
      if (found !== (queue.at(-1) ?? pose)) {
        queue = [...queue, found].slice(-QUEUE_MAX)
      }
    }
    try {
      const result = await next(e)
      if (result.isError) {
        hurtUntil = Date.now() + HURT_MS
      }

      return result
    } finally {
      if (found) {
        toolsRunning--
      }
    }
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'Spinner' }, ($, e, next) => {
    mode = e.props.mode

    return next(e)
  })

  on('ui.render', { component: 'StatusLine' }, ($, e, next) => {
    isWorking = e.props.isWorking
    const text = e.props.text ?? ''
    const marks = [...text.matchAll(MARK)]
    const found = marks[0]?.[3]
    if (found && found !== color) {
      color = found
      void loadCats($)
    }
    // A rewritten text is cut at maxRows; the command's own output is not.
    isShown = marks.length === 4 && script.length > 0 && text.trimEnd().split('\n').length <= e.props.maxRows
    if (!isShown) {
      return next(e)
    }
    const now = Date.now()
    base = script[Number(marks[0]?.[2]) - 1] ?? ''
    bornAt ||= now
    room = Math.max(0, Math.min(...marks.map(m => m[1]?.length ?? 0)) - GAP)
    updatePose(now)
    const { rows, shift, key } = picture(now)
    drawn = key
    let row = 0

    return next({
      ...e,
      props: {
        ...e.props,
        text: text.replace(MARK, (_, pad: string) => pad.slice(shift) + (rows[row++] ?? '') + ' '.repeat(shift)),
      },
    })
  })
}
