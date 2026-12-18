import { expect, test } from 'claude-code/testing'

import { BLUE, GREEN, RED } from './palette'
import { blocks, spans } from './register'

const MSG = {
  plugin: 'needs-you-card',
  surface: 'terminal',
  component: 'AssistantMessage',
} as const

const REPLY = [
  'Every check passes on the branch.',
  '',
  '## 🔴 Needs you',
  '1. **Approve** the entry `open row` and its checks',
  '2. **Check** the demo: line one shows `142k 88%`',
  '3. **Merge?**',
  '',
  '### Review',
  'It found nothing.',
].join('\n')

test('a needs-you section is a card with its points', () => {
  const card = blocks(REPLY).find(b => b.kind === 'card')
  expect(card?.kind === 'card' ? card.points.map(p => p.n) : []).toEqual(['1.', '2.', '3.'])
})

test('a done section is a card; a fence is left alone', () => {
  const kinds = blocks([
    '## ✅ Done',
    '- the row keeps its width',
    '',
    '```',
    '## 🔴 Needs you',
    '1. inside',
    '```',
  ].join('\n')).map(b => b.kind)
  expect(kinds).toEqual(['card', 'blank', 'md'])
})

const titles = (lines: string[]) => blocks(lines.join('\n')).flatMap(b => b.kind === 'card' ? [`${b.title} ${b.points.length}`] : [])

const DONE = ['## ✅ Done', '- the row keeps its width', '']
const INFO = ['## 🔵 Info', '- the recorder starts at the next lock', '- the log stays on this machine', '']
const NEEDS = ['## 🔴 Needs you', '1. **Merge?**']

test('an info section is a card, last or before needs you', () => {
  expect(titles([...DONE, ...INFO])).toEqual(['✓ Done 1', 'i Info 2'])
  expect(titles([...DONE, ...INFO, ...NEEDS])).toEqual(['✓ Done 1', 'i Info 2', '? Needs you 1'])
})

test('each card has its own colour', () => {
  expect(blocks([...DONE, ...INFO, ...NEEDS].join('\n')).flatMap(b => b.kind === 'card' ? [b.colour] : [])).toEqual([GREEN, BLUE, RED])
})

test('a line that only starts with info stays markdown', () => {
  expect(titles(['## Info about the run', '- it took 3 s'])).toEqual([])
  expect(titles(['## Information', '- it took 3 s'])).toEqual([])
})

test('labels, status words and headings stay markdown', () => {
  expect(blocks([
    '### Results',
    '**Cause:** the row kept the old width',
    '- `TestOpenRowTokens` — pass',
  ].join('\n')).map(b => b.kind)).toEqual(['md'])
})

test('bold and code spans are told apart', () => {
  expect(spans('**Check** the `demo`')).toEqual([
    { text: 'Check', kind: 'bold' },
    { text: ' the ', kind: 'plain' },
    { text: 'demo', kind: 'code' },
  ])
})

test('the card draws the title and each ask', async $ => {
  const ui = await $.ui.mount({ ...MSG, props: { text: REPLY, isFirstOfReply: true } })
  expect(await ui.find({ type: 'Text', text: '? Needs you' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'Approve' })).toBeDefined()
  expect(await ui.find({ type: 'Markdown' })).toBeDefined()
  await ui.unmount()
})

test('the info card draws with its count, beside the needs-you card', async $ => {
  const ui = await $.ui.mount({ ...MSG, props: { text: [...INFO, ...NEEDS].join('\n'), isFirstOfReply: true } })
  expect(await ui.find({ type: 'Text', text: 'i Info' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: ' · 2 notes' })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: '? Needs you' })).toBeDefined()
  await ui.unmount()
})

// What a section shows: its header's count, then each part as "<indent><mark> <text>".
const cards = (lines: string[]) => blocks(lines.join('\n')).flatMap(b => b.kind === 'card'
  ? [[`${b.title} ${b.count}`, ...b.points.map(p => `${' '.repeat(p.indent)}${p.n}${p.n && ' '}${p.text}`)]]
  : [])
const below = (lines: string[]) => blocks(lines.join('\n')).flatMap(b => b.kind === 'md' ? [b.text] : [])

const PARAGRAPH = [
  '## 🔴 Needs you',
  '',
  '**Try the menu:** press `prefix ?` and open each item.',
  'Then tell me what to change.',
]

test('a section that is a plain paragraph is a card, without a count', () => {
  expect(cards(PARAGRAPH)).toEqual([['? Needs you 0', '**Try the menu:** press `prefix ?` and open each item. Then tell me what to change.']])
  expect(below(PARAGRAPH)).toEqual([])
  expect(cards(['## ✅ Done', 'Pushed.', '', '## 🔵 Info', '', 'It is live.'])).toEqual([['✓ Done 0', 'Pushed.'], ['i Info 0', 'It is live.']])
})

test('the paragraph card draws its text, and no heading with a circle', async $ => {
  const ui = await $.ui.mount({ ...MSG, props: { text: PARAGRAPH.join('\n'), isFirstOfReply: true } })
  expect(await ui.find({ type: 'Text', text: /^\? Needs you$/ })).toBeDefined()
  expect(await ui.find({ type: 'Text', text: 'Then tell me what to change.' })).toBeDefined()
  expect(await ui.findAll({ text: /🔴/ })).toEqual([])
  await ui.unmount()
})

test('paragraphs before and after the list are in the card; only the list counts', () => {
  expect(cards(['## 🔴 Needs you', 'Two things:', '', '1. **Merge?**', '2. **Check** the demo', '   on the phone', '', 'No hurry.'])).toEqual([
    ['? Needs you 2', 'Two things:', '1. **Merge?**', '2. **Check** the demo on the phone', 'No hurry.'],
  ])
})

test('a nested list keeps its indent and does not count', () => {
  expect(cards(['## ✅ Done', '- the card', '  - its tests', '- the docs'])).toEqual([['✓ Done 2', '• the card', '  • its tests', '• the docs']])
})

test('a fence or a table ends the card and shows below it, with all that follows', () => {
  const fence = ['```', '## 🔵 Info', 'make', '```', '', '2. **Merge?**']
  expect(cards(['## 🔴 Needs you', '1. **Run** this:', ...fence])).toEqual([['? Needs you 2', '1. **Run** this:']])
  expect(below(['## 🔴 Needs you', '1. **Run** this:', ...fence])).toEqual([fence.join('\n')])
  for (const table of [['| a | b |', '| - | - |', '| 1 | 2 |'], ['a | b', '--- | ---', '1 | 2']]) {
    expect(cards(['## 🔵 Info', 'The sizes:', ...table])).toEqual([['i Info 0', 'The sizes:']])
    expect(below(['## 🔵 Info', 'The sizes:', ...table])).toEqual([table.join('\n')])
  }
})

test('a section with nothing a card can draw stays markdown, heading included', () => {
  const text = ['## ✅ Done', '', '```', 'make', '```']
  expect(blocks(text.join('\n'))).toEqual([{ kind: 'md', text: text.join('\n') }])
})

test('the card ends at the next heading', () => {
  const text = ['## 🔴 Needs you', 'Merge it?', '', '### Notes', 'The run took 3 s.']
  expect(cards(text)).toEqual([['? Needs you 0', 'Merge it?']])
  expect(below(text)).toEqual(['### Notes\nThe run took 3 s.'])
})

test('without a heading only a list makes a card', () => {
  for (const text of [
    ['Needs you to approve this.', 'It is ready.'],
    ['Done', 'The run took 3 s.'],
    ['**Info**', 'The run took 3 s.'],
    ['## Needs you to approve', 'It is ready.'],
  ]) {
    expect(blocks(text.join('\n'))).toEqual([{ kind: 'md', text: text.join('\n') }])
  }
  expect(cards(['**Done**', '- the card', '', 'More prose.'])).toEqual([['✓ Done 1', '• the card']])
})
