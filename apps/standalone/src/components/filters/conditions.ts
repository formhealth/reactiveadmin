import { format, isValid, parseISO } from 'date-fns'
import type { Filter, Option } from '@/api/generated/model'
import type { QChanges } from '@/hooks/useListState'
import { asList, asText, type Query } from '@/lib/list'

const BOOLEAN: Option[] = [
  { label: 'Yes', value: 'true' },
  { label: 'No', value: 'false' },
]

// A hand-edited link can carry anything; show it as typed rather than fail to render.
const day = (value: string, pattern: string) => (isValid(parseISO(value)) ? format(parseISO(value), pattern) : value)
const pretty = (value: string) => day(value, 'MMM d, yyyy')
// Chips are narrow on a phone, so a range within one year names the year once.
const span = (from: string, to: string) => `${from.slice(0, 4) === to.slice(0, 4) ? day(from, 'MMM d') : pretty(from)} – ${pretty(to)}`

export const paramOf = (f: Filter) => f.param ?? f.name
export const optionsOf = (f: Filter) => f.options ?? (f.control === 'boolean' ? BOOLEAN : [])
export const isMulti = (f: Filter) => f.control === 'checkboxes' || !!f.multiple
export const isTyped = (f: Filter) => f.control === 'text' || f.control === 'number'
// A text or number filter without declared predicates still has one: its own param, matched exactly.
export const predicatesOf = (f: Filter) => (f.predicates?.length ? f.predicates : [{ param: paramOf(f), label: 'Equals' }])

export function isApplied(f: Filter, q: Query) {
  if (f.control === 'date_range') return !!f.range && !!(asText(q[f.range.from]) || asText(q[f.range.to]))
  if (isTyped(f)) return predicatesOf(f).some((p) => asText(q[p.param]))
  return asList(q[paramOf(f)]).length > 0
}

// What a condition chip reads, from the q params alone, so a pasted link shows the same chips.
export function describe(f: Filter, q: Query, labelOf?: (value: string) => string): { op: string; value?: string } {
  if (f.control === 'date_range') {
    const [from, to] = f.range ? [asText(q[f.range.from]), asText(q[f.range.to])] : []
    if (from && to) return { op: 'between', value: span(from, to) }
    if (from) return { op: 'on or after', value: pretty(from) }
    if (to) return { op: 'on or before', value: pretty(to) }
    return { op: 'between' }
  }
  if (isTyped(f)) {
    const preds = predicatesOf(f)
    const [first = preds[0], ...rest] = preds.filter((p) => asText(q[p.param]))
    // A link can set two bounds at once (gteq and lteq); both stay visible.
    const more = rest.map((p) => `, ${p.label.toLowerCase()} ${asText(q[p.param])}`).join('')
    return { op: first.label.toLowerCase(), value: asText(q[first.param]) ? asText(q[first.param]) + more : undefined }
  }
  const labels = asList(q[paramOf(f)]).map((v) => optionsOf(f).find((o) => o.value === v)?.label ?? labelOf?.(v) ?? v)
  return {
    op: isMulti(f) && labels.length > 1 ? 'is any of' : 'is',
    value: labels.length > 2 ? `${labels.length} selected` : labels.join(', ') || undefined,
  }
}

export function clearOf(f: Filter): QChanges {
  if (f.control === 'date_range') return f.range ? { [f.range.from]: undefined, [f.range.to]: undefined } : {}
  if (isTyped(f)) return Object.fromEntries(predicatesOf(f).map((p) => [p.param, undefined]))
  return { [paramOf(f)]: undefined }
}
