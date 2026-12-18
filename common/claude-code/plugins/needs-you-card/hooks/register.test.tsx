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
  'The review found nothing.',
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
