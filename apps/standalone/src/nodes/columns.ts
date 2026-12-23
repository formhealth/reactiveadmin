import type { CSSProperties } from 'react'
import type { Node as NodeData } from '@/api/generated/model'

// One breakpoint for the whole page: columns stack until the page content (the named `page` container, so nested
// columns follow the page, not their parent column) reaches 42rem. From there they sit side by side as declared,
// and wrap like classic AA's floats when their min widths don't fit.
const ROW = 'flex flex-col gap-4 @2xl/page:flex-row @2xl/page:flex-wrap'

// AA's percentages are of the whole row; inside a column they'd be of its share.
const ofRow = (length: string) => length.replace(/%$/, 'cqw')

// A min width never pushes a column past its row, so nothing scrolls sideways.
const atMost = (length: string) => `min(${ofRow(length)}, 100%)`

// Each column grows by its `span` (AA's `column span:`) from nothing; its limits hold when stacked too.
function columnLayout({ span, min_width_css: min, max_width_css: max }: NodeData): { style: CSSProperties; className: string } {
  const style = { '--span': span ?? 1, ...(min && { '--min': atMost(min) }), ...(max && { '--max': ofRow(max) }) } as CSSProperties
  return { style, className: ['@2xl/page:flex-(--span)', min ? 'min-w-(--min)' : 'min-w-0', max && 'max-w-(--max)'].filter(Boolean).join(' ') }
}

export const columnsLayout = (columns: NodeData[]) => ({ className: ROW, columns: columns.map(columnLayout) })
