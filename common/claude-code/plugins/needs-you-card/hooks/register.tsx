import type { Register } from 'claude-code'

import { BLUE, GREEN, OVERLAY1, PEACH, RED, TEAL, YELLOW } from './palette'

// A card: a header line of its own, then numbered or bulleted points.
const CARDS = [
  { re: /^\s*(?:>\s*)?(?:#{1,6}\s+)?(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?needs you\b/iu, title: '? Needs you', colour: RED, unit: ['ask', 'asks'] },
  { re: /^\s*(?:#{1,6}\s+)?(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?done\b(?:\*\*)?\s*:?\s*$/iu, title: '✓ Done', colour: GREEN, unit: ['point', 'points'] },
  { re: /^\s*(?:#{1,6}\s+)?(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?info\b(?:\*\*)?\s*:?\s*$/iu, title: 'i Info', colour: BLUE, unit: ['note', 'notes'] },
] as const

const FENCE = /^\s*(```|~~~)/
const ITEM = /^\s*(?:>\s*)?(\d+[.)]|[-*])\s+(.*)$/

export type Ask = { n: string, text: string }

export type Block =
  | { kind: 'md', text: string }
  | { kind: 'blank' }
  | { kind: 'card', title: string, colour: string, unit: readonly [string, string], points: Ask[] }

export function blocks(text: string): Block[] {
  const lines = text.split('\n')
  const out: Block[] = []
  let md: string[] = []
  const flush = () => {
    if (md.length > 0) {
      out.push({ kind: 'md', text: md.join('\n') })
      md = []
    }
  }
  let fence = false
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i] ?? ''
    if (FENCE.test(line)) {
      fence = !fence
      md.push(line)
      continue
    }
    if (fence) {
      md.push(line)
      continue
    }
    const card = CARDS.find(c => c.re.test(line))
    if (card) {
      const points: Ask[] = []
      let j = i + 1
      while (j < lines.length) {
        const item = ITEM.exec(lines[j] ?? '')
        if (item) {
          points.push({ n: (item[1] ?? '').startsWith('-') || item[1] === '*' ? '•' : (item[1] ?? '').replace(')', '.'), text: (item[2] ?? '').trim() })
        } else if ((lines[j] ?? '').trim() !== '' || points.length > 0) {
          break
        }
        j++
      }
      if (points.length > 0) {
        flush()
        out.push({ kind: 'card', title: card.title, colour: card.colour, unit: card.unit, points })
        i = j - 1
        continue
      }
    }
    if (line.trim() === '' && md.length === 0) {
      out.push({ kind: 'blank' })
      continue
    }
    md.push(line)
  }
  flush()
  return out
}

type Span = { text: string, kind: 'plain' | 'bold' | 'code' }

export function spans(text: string): Span[] {
  const out: Span[] = []
  const re = /\*\*([^*]+)\*\*|`([^`]+)`/g
  let last = 0
  for (let m = re.exec(text); m !== null; m = re.exec(text)) {
    if (m.index > last) {
      out.push({ text: text.slice(last, m.index), kind: 'plain' })
    }
    out.push(m[1] !== undefined ? { text: m[1], kind: 'bold' } : { text: m[2] ?? '', kind: 'code' })
    last = m.index + m[0].length
  }
  if (last < text.length) {
    out.push({ text: text.slice(last), kind: 'plain' })
  }
  return out
}

export const register: Register = on => {
  on('ui.render', { component: 'AssistantMessage' }, async ($, e, next) => {
    if (e.surface !== 'terminal' || e.props.isSummary) {
      return next(e)
    }
    const bs = blocks(e.props.text)
    if (bs.every(b => b.kind === 'md' || b.kind === 'blank')) {
      return next(e)
    }
    const { Box, Text, Markdown } = $.ui.resolve(e)
    const inline = (text: string, bold: string | undefined) => spans(text).map(s => s.kind === 'bold'
      ? <Text color={bold} weight="bold">{s.text}</Text>
      : s.kind === 'code'
        ? <Text color={TEAL}>{s.text}</Text>
        : <Text>{s.text}</Text>)
    const first = bs[0]
    const head = first?.kind === 'md' ? await next({ ...e, props: { ...e.props, text: first.text } }) : null

    return (
      <Box flexDirection="column">
        {bs.map((b, i) => {
          if (i === 0 && head !== null) {
            return head
          }
          switch (b.kind) {
            case 'md':
              return <Markdown text={b.text} />
            case 'blank':
              return <Text> </Text>
            case 'card': {
              const n = b.points.length
              return (
                <Box flexDirection="column" borderStyle="round" borderColor={b.colour} paddingX={1} marginLeft={2}>
                  <Text>
                    <Text color={b.colour} weight="bold">{b.title}</Text>
                    <Text color={OVERLAY1}>{` · ${n} ${n === 1 ? b.unit[0] : b.unit[1]}`}</Text>
                  </Text>
                  {b.points.map(p => (
                    <Text>
                      <Text color={PEACH} weight="bold">{p.n + ' '}</Text>
                      {inline(p.text, YELLOW)}
                    </Text>
                  ))}
                </Box>
              )
            }
          }
        })}
      </Box>
    )
  })
}
