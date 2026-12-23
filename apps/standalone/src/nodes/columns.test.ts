import { describe, expect, it } from 'vitest'
import type { Node as NodeData } from '@/api/generated/model'
import { columnsLayout } from './columns'

const column = (extra: Partial<NodeData> = {}): NodeData => ({ type: 'column', children: [], ...extra })
const only = (extra?: Partial<NodeData>) => columnsLayout([column(extra)]).columns[0]

describe('columnsLayout', () => {
  it('stacks until the page is wide enough, then wraps rather than overflowing', () => {
    expect(columnsLayout([column()]).className).toBe('flex flex-col gap-4 @2xl/page:flex-row @2xl/page:flex-wrap')
  })

  it('shares the row by span, equally by default', () => {
    expect(columnsLayout([column({ span: 2 }), column()]).columns.map((c) => c.style)).toEqual([{ '--span': 2 }, { '--span': 1 }])
    expect(only().className).toBe('@2xl/page:flex-(--span) min-w-0')
  })

  it('keeps a column at least its min width, but never wider than the row', () => {
    expect(only({ min_width_css: '200px' })).toEqual({ style: { '--span': 1, '--min': 'min(200px, 100%)' }, className: '@2xl/page:flex-(--span) min-w-(--min)' })
  })

  it('reads percentages as of the whole row', () => {
    expect(only({ max_width_css: '50%', min_width_css: '10rem' })).toEqual({
      style: { '--span': 1, '--min': 'min(10rem, 100%)', '--max': '50cqw' },
      className: '@2xl/page:flex-(--span) min-w-(--min) max-w-(--max)',
    })
  })
})
