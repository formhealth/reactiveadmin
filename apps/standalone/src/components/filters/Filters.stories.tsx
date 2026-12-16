import { useState } from 'react'
import type { Meta, StoryObj } from '@storybook/react-vite'
import { expect, userEvent, waitFor, within } from 'storybook/test'
import type { Filter } from '@/api/generated/model'
import type { Query } from '@/lib/list'
import { filters as postFilters } from '@/mocks/fixtures'
import { FilterBar } from './FilterBar'

const byName = (name: string) => postFilters.find((f) => f.name === name)!

const numberFilter: Filter = {
  name: 'views',
  label: 'Views',
  control: 'number',
  predicates: [
    { param: 'views_gteq', label: 'Greater or equal' },
    { param: 'views_lteq', label: 'Less or equal' },
  ],
}

const booleanFilter: Filter = { name: 'seo_checked', label: 'SEO Checked', control: 'boolean', param: 'seo_checked_eq' }

const weightFilter: Filter = {
  name: 'weight',
  label: 'Weight',
  control: 'checkboxes',
  multiple: true,
  param: 'weight_in',
  options: [1, 2, 3].map((n) => ({ label: `Weight ${n}`, value: String(n) })),
}

const allFilters = [...postFilters, numberFilter, booleanFilter, weightFilter]

function Bar({ filters, initial = {} }: { filters: Filter[]; initial?: Query }) {
  const [q, setQ] = useState<Query>(initial)
  return (
    <div className="flex flex-col gap-3">
      <FilterBar
        filters={filters}
        q={q}
        setQ={(changes) => setQ((prev) => Object.fromEntries(Object.entries({ ...prev, ...changes }).filter(([, v]) => v?.length)) as Query)}
        clearAll={() => setQ({})}
      />
      <output aria-label="Query" className="font-mono text-xs text-muted-foreground">
        {JSON.stringify(q)}
      </output>
    </div>
  )
}

const meta = {
  title: 'Filters',
  component: Bar,
  parameters: { viewportSize: { width: 960, height: 160 } },
} satisfies Meta<typeof Bar>

export default meta
type Story = StoryObj<typeof meta>

const open = { viewportSize: { width: 960, height: 520 } }
const body = () => within(document.body)
const query = (canvasElement: HTMLElement) => JSON.parse(within(canvasElement).getByRole('status', { name: 'Query' }).textContent!)

export const Empty: Story = { args: { filters: allFilters } }

export const FilterListOpen: Story = {
  args: { filters: allFilters, initial: { editor_id_eq: '2' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: 'Add filter' }))
    await expect(await body().findByText(`${allFilters.length} filters`)).toBeVisible()
    await expect(body().getByRole('option', { name: /Editor/ })).toHaveAttribute('data-checked', 'true')
    await userEvent.keyboard('zzz')
    await expect(await body().findByText('No matching filters.')).toBeVisible()
  },
}

export const AppliedChips: Story = {
  args: {
    filters: allFilters,
    initial: {
      author_id_gteq: '110',
      editor_id_eq: '3',
      publication_status_eq: 'review_failed',
      published_on_gteq: '2026-09-16',
      published_on_lteq: '2026-10-16',
      views_lteq: '12',
      seo_checked_eq: 'false',
      weight_in: ['1', '2'],
    },
  },
  parameters: { viewportSize: { width: 960, height: 200 } },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await expect(canvas.getByRole('button', { name: 'Author ID greater or equal 110' })).toBeVisible()
    await expect(canvas.getByRole('button', { name: 'Published On between Sep 16 – Oct 16, 2026' })).toBeVisible()
    await expect(canvas.getByRole('button', { name: 'Weight is any of Weight 1, Weight 2' })).toBeVisible()
    await expect(canvas.getByRole('button', { name: 'SEO Checked is No' })).toBeVisible()
  },
}

export const AddTextConditionWithKeyboard: Story = {
  args: { filters: allFilters },
  parameters: open,
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    canvas.getByRole('button', { name: 'Filter' }).focus()
    await userEvent.keyboard('{Enter}')
    await userEvent.keyboard('author id{Enter}')
    await expect(await body().findByRole('textbox', { name: 'Author ID value' })).toHaveFocus()
    await userEvent.keyboard('104{Enter}')
    await expect(query(canvasElement)).toEqual({ author_id_eq: '104' })
    await expect(canvas.getByRole('button', { name: 'Author ID equals 104' })).toBeVisible()
  },
}

export const ChangeOperator: Story = {
  args: { filters: [numberFilter], initial: { views_gteq: '2' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await userEvent.click(canvas.getByRole('button', { name: /^Views/ }))
    await userEvent.click(await body().findByRole('combobox', { name: 'Views operator' }))
    await userEvent.click(await body().findByRole('option', { name: 'Less or equal' }))
    await userEvent.click(body().getByRole('button', { name: 'Apply' }))
    await expect(query(canvasElement)).toEqual({ views_lteq: '2' })
  },
}

export const PickOption: Story = {
  args: { filters: [byName('publication_status')] },
  parameters: open,
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await userEvent.click(canvas.getByRole('button', { name: 'Filter' }))
    await userEvent.click(await body().findByRole('option', { name: /Publication Status/ }))
    await userEvent.click(await body().findByRole('option', { name: 'Rejected' }))
    await expect(query(canvasElement)).toEqual({ publication_status_eq: 'rejected' })
  },
}

export const PickSeveral: Story = {
  args: { filters: [weightFilter], initial: { weight_in: ['1'] } },
  parameters: open,
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await userEvent.click(canvas.getByRole('button', { name: 'Weight is Weight 1' }))
    await userEvent.click(await body().findByRole('option', { name: 'Weight 3' }))
    await expect(query(canvasElement)).toEqual({ weight_in: ['1', '3'] })
    await userEvent.keyboard('{Escape}')
    await userEvent.click(canvas.getByRole('button', { name: 'Remove Weight filter' }))
    await expect(query(canvasElement)).toEqual({})
  },
}

export const TypeaheadEditing: Story = {
  args: { filters: [byName('editor')], initial: { editor_id_eq: '2' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: /^Editor is/ }))
    await expect(await body().findByPlaceholderText(/search editor/i)).toBeVisible()
  },
}

// `as: :datalist, collection: [...]` (an array or a lambda): a typeahead whose options all arrive inline, with no `options_path`.
const datalistFilter: Filter = {
  name: 'region',
  label: 'Region',
  control: 'typeahead',
  param: 'region_eq',
  options: ['North', 'South', 'East', 'West'].map((r) => ({ label: r, value: r })),
}

export const InlineTypeahead: Story = {
  args: { filters: [datalistFilter] },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: 'Filter' }))
    await userEvent.click(await body().findByRole('option', { name: /Region/ }))
    await userEvent.keyboard('so')
    await waitFor(() => expect(body().queryByRole('option', { name: 'North' })).toBeNull())
    await userEvent.click(await body().findByRole('option', { name: 'South' }))
    await expect(query(canvasElement)).toEqual({ region_eq: 'South' })
  },
}

export const DateRangeEditing: Story = {
  args: { filters: [byName('published_on')], initial: { published_on_gteq: '2026-09-08', published_on_lteq: '2026-09-24' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: /^Published On between/ }))
    await expect(await body().findByRole('button', { name: 'Last 7 days' })).toBeVisible()
  },
}

export const DateRangePickTwoDays: Story = {
  args: { filters: [byName('published_on')], initial: { published_on_gteq: '2026-09-08', published_on_lteq: '2026-09-24' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: /^Published On between/ }))
    // The first click starts a new range rather than moving an end of the old one.
    await userEvent.click(await body().findByRole('button', { name: /20 September 2026/ }))
    await userEvent.click(body().getByRole('button', { name: /12 September 2026/ }))
    await expect(query(canvasElement)).toEqual({ published_on_gteq: '2026-09-12', published_on_lteq: '2026-09-20' })
  },
}

export const DateOnOrAfter: Story = {
  args: { filters: [byName('published_on')], initial: { published_on_gteq: '2026-09-08' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    await expect(within(canvasElement).getByRole('button', { name: 'Published On on or after Sep 8, 2026' })).toBeVisible()
  },
}

export const ClearAll: Story = {
  args: { filters: allFilters, initial: { editor_id_eq: '2', views_gteq: '1' } },
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: 'Clear all' }))
    await expect(query(canvasElement)).toEqual({})
    await expect(within(canvasElement).getByRole('button', { name: 'Filter' })).toBeVisible()
  },
}

export const TypedValueKeptOnClose: Story = {
  args: { filters: [byName('author_id')] },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: 'Filter' }))
    await userEvent.click(await body().findByRole('option', { name: /Author ID/ }))
    await userEvent.type(await body().findByRole('textbox', { name: 'Author ID value' }), '104')
    await userEvent.keyboard('{Escape}')
    await expect(query(canvasElement)).toEqual({ author_id_eq: '104' })
    await waitFor(() => expect(within(canvasElement).getByRole('button', { name: 'Author ID equals 104' })).toHaveFocus())
  },
}

export const BothBoundsKept: Story = {
  args: { filters: [numberFilter], initial: { views_gteq: '2', views_lteq: '9' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await userEvent.click(canvas.getByRole('button', { name: 'Views greater or equal 2, less or equal 9' }))
    const input = await body().findByRole('spinbutton', { name: 'Views value' })
    await userEvent.clear(input)
    await userEvent.type(input, '3{Enter}')
    await expect(query(canvasElement)).toEqual({ views_gteq: '3', views_lteq: '9' })
  },
}

export const HalfPickedRangeKeepsStart: Story = {
  args: { filters: [byName('published_on')], initial: { published_on_gteq: '2026-09-08', published_on_lteq: '2026-09-24' } },
  parameters: open,
  play: async ({ canvasElement }) => {
    await userEvent.click(within(canvasElement).getByRole('button', { name: /^Published On between/ }))
    await userEvent.click(await body().findByRole('button', { name: /15 September 2026/ }))
    await userEvent.keyboard('{Escape}')
    await expect(query(canvasElement)).toEqual({ published_on_gteq: '2026-09-15' })
  },
}

export const EmptyChipGoesAwayFocusKept: Story = {
  args: { filters: allFilters },
  parameters: open,
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await userEvent.click(canvas.getByRole('button', { name: 'Filter' }))
    await userEvent.click(await body().findByRole('option', { name: /Author ID/ }))
    await userEvent.keyboard('{Escape}')
    await expect(canvas.queryByRole('button', { name: /^Author ID/ })).toBeNull()
    await waitFor(() => expect(canvas.getByRole('button', { name: 'Filter' })).toHaveFocus())
  },
}

export const RemoveMovesFocus: Story = {
  args: { filters: allFilters, initial: { editor_id_eq: '2' } },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement)
    await userEvent.click(canvas.getByRole('button', { name: 'Remove Editor filter' }))
    await waitFor(() => expect(canvas.getByRole('button', { name: 'Filter' })).toHaveFocus())
  },
}

export const Dark: Story = { ...AppliedChips, globals: { theme: 'dark' } }
