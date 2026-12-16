import { describe as group, expect, it } from 'vitest'
import type { Filter } from '@/api/generated/model'
import { clearOf, describe, isApplied } from './conditions'

const text: Filter = { name: 'title', label: 'Title', control: 'text', predicates: [{ param: 'title_cont', label: 'Contains' }, { param: 'title_eq', label: 'Equals' }] }
const plain: Filter = { name: 'id', label: 'ID', control: 'number', param: 'id_eq' }
const date: Filter = { name: 'published_on', label: 'Published On', control: 'date_range', range: { from: 'published_on_gteq', to: 'published_on_lteq' } }
const status: Filter = { name: 'status', label: 'Status', control: 'select', param: 'status_eq', options: [{ label: 'Draft', value: 'draft' }] }
const flag: Filter = { name: 'featured', label: 'Featured', control: 'boolean', param: 'featured_eq' }
const tags: Filter = { name: 'tags', label: 'Tags', control: 'checkboxes', multiple: true, param: 'tag_in', options: ['a', 'b', 'c'].map((v) => ({ label: v.toUpperCase(), value: v })) }

group('filter conditions', () => {
  it('reads the operator from whichever predicate is set', () => {
    expect(describe(text, { title_eq: 'Hi' })).toEqual({ op: 'equals', value: 'Hi' })
    expect(describe(text, {})).toEqual({ op: 'contains', value: undefined })
    expect(describe(plain, { id_eq: '7' })).toEqual({ op: 'equals', value: '7' })
    expect(describe(text, { title_cont: 'a', title_eq: 'b' })).toEqual({ op: 'contains', value: 'a, equals b' })
  })

  it('reads one-sided and two-sided date ranges', () => {
    expect(describe(date, { published_on_gteq: '2026-09-08', published_on_lteq: '2026-09-24' })).toEqual({ op: 'between', value: 'Sep 8 – Sep 24, 2026' })
    expect(describe(date, { published_on_gteq: '2025-12-20', published_on_lteq: '2026-01-04' })).toEqual({ op: 'between', value: 'Dec 20, 2025 – Jan 4, 2026' })
    expect(describe(date, { published_on_gteq: '2026-09-08' })).toEqual({ op: 'on or after', value: 'Sep 8, 2026' })
    expect(describe(date, { published_on_lteq: '2026-09-24' })).toEqual({ op: 'on or before', value: 'Sep 24, 2026' })
  })

  it('labels options, booleans and multiple values', () => {
    expect(describe(status, { status_eq: 'draft' })).toEqual({ op: 'is', value: 'Draft' })
    expect(describe(status, { status_eq: 'gone' })).toEqual({ op: 'is', value: 'gone' })
    expect(describe(status, { status_eq: 'gone' }, (v) => `#${v}`)).toEqual({ op: 'is', value: '#gone' })
    expect(describe(flag, { featured_eq: 'false' })).toEqual({ op: 'is', value: 'No' })
    expect(describe(tags, { tag_in: ['a', 'b'] })).toEqual({ op: 'is any of', value: 'A, B' })
    expect(describe(tags, { tag_in: ['a', 'b', 'c'] })).toEqual({ op: 'is any of', value: '3 selected' })
  })

  it('shows a malformed date as typed', () => {
    expect(describe(date, { published_on_gteq: 'soon' })).toEqual({ op: 'on or after', value: 'soon' })
  })

  it('knows when a filter is applied', () => {
    expect(isApplied(text, { title_cont: 'x' })).toBe(true)
    expect(isApplied(text, { title_cont: '' })).toBe(false)
    expect(isApplied(date, { published_on_lteq: '2026-01-01' })).toBe(true)
    expect(isApplied(tags, { tag_in: [] })).toBe(false)
  })

  it('clears every param a filter owns', () => {
    expect(clearOf(text)).toEqual({ title_cont: undefined, title_eq: undefined })
    expect(clearOf(date)).toEqual({ published_on_gteq: undefined, published_on_lteq: undefined })
    expect(clearOf(tags)).toEqual({ tag_in: undefined })
  })
})
