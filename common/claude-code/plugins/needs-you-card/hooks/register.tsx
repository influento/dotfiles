import type { Register } from 'claude-code'

import { BLUE, GREEN, OVERLAY1, PEACH, RED, TEAL, YELLOW } from './palette'

// A card: a header line of its own, then its points: a list, and under a markdown heading
// paragraphs too.
const CARDS = [
  { re: /^\s*(?:>\s*)?(?:#{1,6}\s+)?(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?needs you\b/iu, title: '? Needs you', colour: RED, unit: ['ask', 'asks'] },
  { re: /^\s*(?:#{1,6}\s+)?(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?done\b(?:\*\*)?\s*:?\s*$/iu, title: '✓ Done', colour: GREEN, unit: ['point', 'points'] },
  { re: /^\s*(?:#{1,6}\s+)?(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?info\b(?:\*\*)?\s*:?\s*$/iu, title: 'i Info', colour: BLUE, unit: ['note', 'notes'] },
] as const

const FENCE = /^\s*(```|~~~)/
const ITEM = /^(\s*(?:>\s*)?)(\d+[.)]|[-*])\s+(.*)$/
// The header as a whole markdown heading. Without the # only a list makes a card, or prose
// such as "Needs you to approve this" would become one.
const SECTION = /^\s*(>\s*)?#{1,6}\s+(?:\*\*)?\s*(?:[^\p{L}\p{N}\s]+\s*)?(?:needs you|done|info)\s*(?:\*\*)?\s*:?\s*(?:\*\*)?\s*$/iu
// The next heading or a rule ends a section.
const SECTION_END = /^\s*(?:#{1,6}\s|([-*_])(?:\s*\1){2,}\s*$)/
// A quote or a table row; a table's delimiter row can be the line after.
const UNDRAWN = /^\s*[>|]/
const TABLE_RULE = /^\s*\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)+\|?\s*$/

// n is '' for a paragraph. gap: a blank line is drawn before it.
export type Ask = { n: string, text: string, indent: number, gap: boolean }

export type Block =
  | { kind: 'md', text: string }
  | { kind: 'blank' }
  | { kind: 'card', title: string, colour: string, unit: readonly [string, string], count: number, points: Ask[] }

function item(line: string): Ask | null {
  const m = ITEM.exec(line)
  if (!m) {
    return null
  }
  const mark = m[2] ?? ''
  return { n: /\d/.test(mark) ? mark.replace(')', '.') : '•', text: (m[3] ?? '').trim(), indent: (m[1] ?? '').length, gap: false }
}

// What a header line's card holds. items: the indents of its list items. end: the line after it.
type Section = { points: Ask[], items: number[], end: number }

// The list right under a header line.
function list(lines: string[], from: number): Section {
  const points: Ask[] = []
  let j = from
  for (; j < lines.length; j++) {
    const point = item(lines[j] ?? '')
    if (point) {
      points.push(point)
    } else if ((lines[j] ?? '').trim() !== '' || points.length > 0) {
      break
    }
  }
  return { points, items: points.map(p => p.indent), end: j }
}

// The lists and paragraphs under a markdown heading. A fence, a table or a quote ends the card:
// it shows below as markdown, with the rest of the section, whose items still count.
// quoted: the heading stands in a quote, so the mark goes from each of its lines.
function section(lines: string[], from: number, quoted: boolean): Section {
  const bare = (j: number) => quoted ? (lines[j] ?? '').replace(/^\s*>\s?/, '') : lines[j] ?? ''
  const points: Ask[] = []
  const items: number[] = []
  let end = from
  let blank = false
  let fence = false
  let cut = false
  for (let j = from; j < lines.length; j++) {
    const line = bare(j)
    if (FENCE.test(line)) {
      fence = !fence
      cut = true
    }
    if (fence) {
      continue
    }
    if (line.trim() === '') {
      blank = true
      continue
    }
    if (SECTION_END.test(line) || (quoted && !/^\s*>/.test(lines[j] ?? '')) ||
      (CARDS.some(c => c.re.test(line)) && list(lines, j + 1).points.length > 0)) {
      break
    }
    const point = item(line)
    if (point) {
      items.push(point.indent)
    }
    cut ||= (!point && UNDRAWN.test(line)) || TABLE_RULE.test(bare(j + 1))
    if (cut) {
      continue
    }
    const last = points[points.length - 1]
    if (point) {
      points.push({ ...point, gap: blank && last?.n === '' })
    } else if (last && !blank) {
      last.text += ' ' + line.trim()
    } else {
      points.push({ n: '', text: line.trim(), indent: line.search(/\S/), gap: last !== undefined })
    }
    blank = false
    end = j + 1
  }
  return { points, items, end }
}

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
      const heading = SECTION.exec(line)
      const { points, items, end } = heading ? section(lines, i + 1, heading[1] !== undefined) : list(lines, i + 1)
      if (points.length > 0) {
        const left = Math.min(...points.map(p => p.indent))
        const top = Math.min(...items)
        flush()
        out.push({
          kind: 'card',
          title: card.title,
          colour: card.colour,
          unit: card.unit,
          count: items.filter(n => n <= top + 1).length,
          points: points.map(p => ({ ...p, indent: p.indent - left })),
        })
        i = end - 1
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
              const n = b.count
              return (
                <Box flexDirection="column" borderStyle="round" borderColor={b.colour} paddingX={1} marginLeft={2}>
                  <Text>
                    <Text color={b.colour} weight="bold">{b.title}</Text>
                    {n > 0 ? <Text color={OVERLAY1}>{` · ${n} ${n === 1 ? b.unit[0] : b.unit[1]}`}</Text> : null}
                  </Text>
                  {b.points.map(p => (
                    <Box marginLeft={p.indent} marginTop={p.gap ? 1 : 0}>
                      <Text>
                        {p.n !== '' ? <Text color={PEACH} weight="bold">{p.n + ' '}</Text> : null}
                        {inline(p.text, YELLOW)}
                      </Text>
                    </Box>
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
