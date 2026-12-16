import { lazy, Suspense, useEffect, useRef, useState } from 'react'
import { endOfMonth, format, isBefore, isValid, parseISO, startOfMonth, subDays } from 'date-fns'
import { Calendar, CircleDot, Hash, ListChecks, ListFilter, Plus, Search, ToggleLeft, Type, X, type LucideIcon } from 'lucide-react'
import type { Filter } from '@/api/generated/model'
import { Button } from '@/components/ui/button'
import { Command, CommandGroup, CommandInput, CommandItem, CommandList } from '@/components/ui/command'
import { Input } from '@/components/ui/input'
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { Skeleton } from '@/components/ui/skeleton'
import { OptionList } from '@/forms/fields/OptionList'
import { useOptionSource } from '@/forms/fields/useOptionSource'
import type { QChanges } from '@/hooks/useListState'
import { asList, asText, type Query } from '@/lib/list'
import { cn } from '@/lib/utils'
import { clearOf, describe, isApplied, isMulti, isTyped, optionsOf, paramOf, predicatesOf } from './conditions'

const DateRangeCalendar = lazy(() => import('./DateRangeCalendar').then((m) => ({ default: m.DateRangeCalendar })))

// The `/` shortcut opens the picker through this id.
export const ADD_FILTER_ID = 'add-filter'

const ICON: Record<Filter['control'], LucideIcon> = {
  text: Type,
  number: Hash,
  select: CircleDot,
  boolean: ToggleLeft,
  typeahead: Search,
  checkboxes: ListChecks,
  date_range: Calendar,
}

const KIND: Record<Filter['control'], string> = {
  text: 'Text',
  number: 'Number',
  select: 'Choice',
  boolean: 'Yes/No',
  typeahead: 'Choice',
  checkboxes: 'Any of',
  date_range: 'Date',
}

const presets: [string, () => [Date, Date]][] = [
  ['Today', () => [new Date(), new Date()]],
  ['Last 7 days', () => [subDays(new Date(), 6), new Date()]],
  ['Last 30 days', () => [subDays(new Date(), 29), new Date()]],
  ['This month', () => [startOfMonth(new Date()), endOfMonth(new Date())]],
]

const ymd = (date: Date) => format(date, 'yyyy-MM-dd')

// `flush` lets an editor commit what's typed or half-picked when its popover closes without Apply.
// `done(true)` means a value was set, so a new chip should wait for it rather than vanish.
type EditorProps = { filter: Filter; q: Query; setQ: (changes: QChanges) => void; done: (applied: boolean) => void; flush: (commit: (() => boolean) | null) => void }

function TextEditor({ filter, q, setQ, done, flush }: EditorProps) {
  const preds = predicatesOf(filter)
  const current = preds.find((p) => asText(q[p.param])) ?? preds[0]
  const [param, setParam] = useState(current.param)
  const [value, setValue] = useState(asText(q[current.param]))
  // Only the edited predicate changes, so a second bound set by a link survives.
  const commit = () => {
    setQ({ [current.param]: undefined, [param]: value.trim() || undefined })
    return !!value.trim()
  }
  const changed = param !== current.param || value.trim() !== asText(q[current.param])
  useEffect(() => flush(changed ? commit : null))

  return (
    <form
      className="flex flex-col gap-2"
      onSubmit={(e) => {
        e.preventDefault()
        done(commit())
      }}
    >
      {preds.length > 1 && (
        <Select value={param} onValueChange={setParam}>
          <SelectTrigger aria-label={`${filter.label} operator`} className="w-full">
            <SelectValue />
          </SelectTrigger>
          <SelectContent>
            {preds.map((p) => (
              <SelectItem key={p.param} value={p.param}>
                {p.label}
              </SelectItem>
            ))}
          </SelectContent>
        </Select>
      )}
      <Input autoFocus value={value} onChange={(e) => setValue(e.target.value)} aria-label={`${filter.label} value`} type={filter.control === 'number' ? 'number' : 'text'} />
      <Button type="submit" size="sm" className="self-end">
        Apply
      </Button>
    </form>
  )
}

type RangeOp = 'between' | 'after' | 'before'
const RANGE_OPS: [RangeOp, string][] = [
  ['between', 'Between'],
  ['after', 'On or after'],
  ['before', 'On or before'],
]

function DateEditor({ filter, q, setQ, done, flush }: EditorProps) {
  const { from: fromParam = '', to: toParam = '' } = filter.range ?? {}
  const [from, to] = [asText(q[fromParam]), asText(q[toParam])].map((v) => (v && isValid(parseISO(v)) ? parseISO(v) : undefined))
  const [op, setOp] = useState<RangeOp>(from && !to ? 'after' : to && !from ? 'before' : 'between')
  // The first click of a range starts a new one, even when editing an existing range.
  const [anchor, setAnchor] = useState<Date>()
  const commit = (a?: Date, b?: Date) => {
    setQ({ [fromParam]: a && ymd(a), [toParam]: b && ymd(b) })
    done(true)
  }
  const pickDay = (day: Date) => {
    if (!anchor) return setAnchor(day)
    const [a, b] = isBefore(day, anchor) ? [day, anchor] : [anchor, day]
    commit(a, b)
  }
  // Closing after one click keeps that day as the start, open-ended.
  useEffect(() =>
    flush(
      anchor
        ? () => {
            setQ({ [fromParam]: ymd(anchor), [toParam]: undefined })
            return true
          }
        : null,
    ),
  )

  return (
    <div className="flex flex-col gap-2">
      <Select value={op} onValueChange={(v) => setOp(v as RangeOp)}>
        <SelectTrigger aria-label={`${filter.label} operator`} className="w-full">
          <SelectValue />
        </SelectTrigger>
        <SelectContent>
          {RANGE_OPS.map(([value, label]) => (
            <SelectItem key={value} value={value}>
              {label}
            </SelectItem>
          ))}
        </SelectContent>
      </Select>
      <div className="flex flex-col gap-2 sm:flex-row">
        {op === 'between' && (
          <div className="flex flex-wrap gap-0.5 border-b pb-2 sm:flex-col sm:border-r sm:border-b-0 sm:pt-1 sm:pr-2 sm:pb-0">
            {presets.map(([label, range]) => (
              <Button key={label} variant="ghost" size="sm" className="justify-start" onClick={() => commit(...range())}>
                {label}
              </Button>
            ))}
          </div>
        )}
        <Suspense fallback={<Skeleton className="h-64 w-64" />}>
          {op === 'between' ? (
            <DateRangeCalendar mode="range" defaultMonth={anchor ?? from} selected={anchor ? { from: anchor, to: undefined } : { from, to }} onSelect={(_, day) => pickDay(day)} />
          ) : (
            <DateRangeCalendar
              mode="single"
              defaultMonth={op === 'after' ? from : to}
              selected={op === 'after' ? from : to}
              onSelect={(day) => day && (op === 'after' ? commit(day) : commit(undefined, day))}
            />
          )}
        </Suspense>
      </div>
    </div>
  )
}

function OptionsEditor({ filter, q, setQ, done }: EditorProps) {
  const param = paramOf(filter)
  const selected = asList(q[param])
  const source = useOptionSource({ path: filter.options_path, inline: optionsOf(filter), selected, open: true })

  return (
    <OptionList
      source={source}
      inline={optionsOf(filter)}
      remote={!!filter.options_path}
      selected={selected}
      placeholder={`Search ${filter.label.toLowerCase()}…`}
      onPick={(option) => {
        source.remember(option)
        if (!isMulti(filter)) {
          setQ({ [param]: option.value })
          done(true)
        } else setQ({ [param]: selected.includes(option.value) ? selected.filter((v) => v !== option.value) : [...selected, option.value] })
      }}
      onClear={() => {
        setQ({ [param]: undefined })
        done(false)
      }}
      clearLabel="Any"
    />
  )
}

const focusAddFilter = () => requestAnimationFrame(() => document.getElementById(ADD_FILTER_ID)?.focus())

type ChipProps = Pick<EditorProps, 'filter' | 'q' | 'setQ'> & { open: boolean; onOpen: () => void; onClose: (applied: boolean) => void; onRemove: () => void }

function ConditionChip({ filter, q, setQ, open, onOpen, onClose, onRemove }: ChipProps) {
  const remote = asList(q[paramOf(filter)])
  // A remote typeahead has no inline options, so its chip looks labels up the way its editor does.
  const source = useOptionSource({ path: filter.options_path, selected: filter.options_path ? remote : [], open: false })
  const { op, value } = describe(filter, q, filter.options_path ? source.labelOf : undefined)
  const Icon = ICON[filter.control]
  const list = filter.control !== 'date_range' && !isTyped(filter)
  const pendingCommit = useRef<(() => boolean) | null>(null)
  const flush = (commit: (() => boolean) | null) => {
    pendingCommit.current = commit
  }
  const trigger = useRef<HTMLButtonElement>(null)
  const done = (applied: boolean) => {
    pendingCommit.current = null
    onClose(applied)
  }

  return (
    <div className="inline-flex h-8 max-w-full items-stretch overflow-hidden rounded-md border border-primary/25 bg-info-soft text-sm">
      <Popover
        open={open}
        onOpenChange={(next) => {
          if (next) return onOpen()
          done(pendingCommit.current?.() ?? false)
        }}
      >
        <PopoverTrigger asChild>
          <button ref={trigger} type="button" className="inline-flex min-w-0 items-center gap-1.5 pr-1 pl-2.5 outline-none hover:bg-primary/5 focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-inset">
            <Icon aria-hidden className="size-3.5 shrink-0 text-primary" />
            <span className="shrink-0 font-medium">{filter.label}</span>
            <span className="shrink-0 text-muted-foreground">{op}</span>
            {value ? <span className="truncate font-semibold text-primary">{value}</span> : <span className="text-muted-foreground">(no value)</span>}
          </button>
        </PopoverTrigger>
        <PopoverContent
          align="start"
          aria-label={`${filter.label} filter`}
          className={cn('max-w-[calc(100vw-1rem)]', list ? 'w-72 p-0' : filter.control === 'date_range' ? 'w-auto' : 'w-80')}
          onCloseAutoFocus={(e) => {
            // A chip closed without a value goes away; focus moves on to Add filter instead of being lost.
            e.preventDefault()
            requestAnimationFrame(() => (trigger.current?.isConnected ? trigger.current : document.getElementById(ADD_FILTER_ID))?.focus())
          }}
        >
          {!list && <p className="text-sm font-medium">{filter.label}</p>}
          {filter.control === 'date_range' ? (
            <DateEditor filter={filter} q={q} setQ={setQ} done={done} flush={flush} />
          ) : list ? (
            <OptionsEditor filter={filter} q={q} setQ={setQ} done={done} flush={flush} />
          ) : (
            <TextEditor filter={filter} q={q} setQ={setQ} done={done} flush={flush} />
          )}
        </PopoverContent>
      </Popover>
      <button
        type="button"
        aria-label={`Remove ${filter.label} filter`}
        onClick={() => {
          onRemove()
          focusAddFilter()
        }}
        className="shrink-0 px-1.5 text-muted-foreground outline-none hover:bg-primary/10 hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-inset"
      >
        <X className="size-3.5" />
      </button>
    </div>
  )
}

type FilterBarProps = { filters: Filter[]; q: Query; setQ: (changes: QChanges) => void; clearAll: () => void }

// Filters are conditions: pick a declared filter from the list, then set its operator and value. Applied ones read as chips.
export function FilterBar({ filters, q, setQ, clearAll }: FilterBarProps) {
  // A filter picked from the list shows as a chip before it has a value. It stays while its editor is open, and after
  // a commit until the new q arrives, so the chip doesn't blink out between the two.
  const [pending, setPending] = useState<string>()
  const [editing, setEditing] = useState<string>()
  const [picking, setPicking] = useState(false)
  const [term, setTerm] = useState('')
  // Focus goes to the picked filter's editor, not back to the Add filter button.
  const picked = useRef(false)
  const applied = filters.filter((f) => isApplied(f, q))
  const pendingFilter = filters.find((f) => f.name === pending && !applied.includes(f))
  const shown = pendingFilter ? [...applied, pendingFilter] : applied
  const words = term.toLowerCase().split(/\s+/).filter(Boolean)
  const matches = filters.filter((f) => words.every((w) => f.label.toLowerCase().includes(w)))

  // Once the q a closed chip waited for arrives, it's applied and no longer pending.
  const qKey = JSON.stringify(q)
  const [seenQ, setSeenQ] = useState(qKey)
  if (qKey !== seenQ) {
    setSeenQ(qKey)
    if (editing === undefined) setPending(undefined)
  }

  const pick = (name: string) => {
    picked.current = true
    setPicking(false)
    setPending(name)
    setEditing(name)
  }

  return (
    <div className="flex flex-wrap items-center gap-2">
      {shown.map((f) => (
        <ConditionChip
          key={f.name}
          filter={f}
          q={q}
          setQ={setQ}
          open={editing === f.name}
          onOpen={() => setEditing(f.name)}
          onClose={(applied) => {
            setEditing(undefined)
            if (!applied && pending === f.name) setPending(undefined)
          }}
          onRemove={() => {
            setQ(clearOf(f))
            if (pending === f.name) setPending(undefined)
          }}
        />
      ))}
      <Popover
        open={picking}
        onOpenChange={(next) => {
          setPicking(next)
          if (!next) setTerm('')
        }}
      >
        <PopoverTrigger asChild>
          <Button id={ADD_FILTER_ID} variant="outline" className="border-dashed text-muted-foreground hover:text-foreground">
            {shown.length ? <Plus /> : <ListFilter />}
            {shown.length ? 'Add filter' : 'Filter'}
          </Button>
        </PopoverTrigger>
        <PopoverContent
          align="start"
          aria-label="Add filter"
          className="w-72 max-w-[calc(100vw-1rem)] p-0"
          onCloseAutoFocus={(e) => {
            if (picked.current) e.preventDefault()
            picked.current = false
          }}
        >
          {/* Filtered here, not by cmdk, so an empty result can still give the listbox an option, as ARIA requires. */}
          <Command shouldFilter={false}>
            <CommandInput placeholder="Filter by…" value={term} onValueChange={setTerm} />
            <CommandList className="max-h-96">
              {matches.length === 0 ? (
                <CommandItem disabled value="none" className="justify-center py-6 text-muted-foreground">
                  No matching filters.
                </CommandItem>
              ) : (
                <CommandGroup heading={term ? `${matches.length} of ${filters.length}` : `${filters.length} ${filters.length === 1 ? 'filter' : 'filters'}`}>
                  {matches.map((f) => {
                    const Icon = ICON[f.control]
                    return (
                      <CommandItem key={f.name} value={f.name} onSelect={() => pick(f.name)} data-checked={shown.includes(f)}>
                        <Icon aria-hidden className="text-muted-foreground" />
                        {f.label}
                        {shown.includes(f) && <span className="sr-only">(applied)</span>}
                        <span className="flex-1 text-right text-xs text-muted-foreground group-data-[checked=true]/command-item:hidden">{KIND[f.control]}</span>
                      </CommandItem>
                    )
                  })}
                </CommandGroup>
              )}
            </CommandList>
          </Command>
        </PopoverContent>
      </Popover>
      {applied.length > 0 && (
        <Button variant="ghost" size="sm" onClick={clearAll} className="text-muted-foreground">
          Clear all
        </Button>
      )}
    </div>
  )
}
