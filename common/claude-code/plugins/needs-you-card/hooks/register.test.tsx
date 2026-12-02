import { expect, test } from 'claude-code/testing'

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
