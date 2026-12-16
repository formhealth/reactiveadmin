import { useCallback, useMemo } from 'react'
import type { Query } from '@/lib/list'
import type { QChanges, useListState } from './useListState'

type List = Pick<ReturnType<typeof useListState>, 'q' | 'cleared' | 'setQ' | 'clearFilters'>

const empty = (value: QChanges[string]) => (Array.isArray(value) ? value.length === 0 : !value)

// Filters the server applied that the URL doesn't carry (a controller's default `params[:q]`) show as chips
// too. Removing one sends it blank, since leaving it out would let the controller apply it again.
export function useAppliedFilters(list: List, applied: Query | undefined) {
  const { q, cleared, setQ, clearFilters } = list
  const defaults = useMemo(
    () => Object.fromEntries(Object.entries(applied ?? {}).filter(([param]) => !(param in q) && !cleared.includes(param))),
    [applied, q, cleared],
  )
  const shown = useMemo(() => ({ ...defaults, ...q }), [defaults, q])
  const setShown = useCallback(
    (changes: QChanges, replace?: boolean) =>
      setQ(Object.fromEntries(Object.entries(changes).map(([param, value]) => [param, empty(value) && param in defaults ? null : value])), replace),
    [setQ, defaults],
  )
  const clearAll = useCallback(() => clearFilters(Object.keys(defaults)), [clearFilters, defaults])
  return { q: shown, setQ: setShown, clearAll }
}
