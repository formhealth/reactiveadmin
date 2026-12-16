import { describe, expect, it } from 'vitest'
import type { MenuItem, ResourceSummary } from '@/api/generated/model'
import { findGroup, fullPath, groupRoute, hereOf, isGroup, menuGroups, menuLeaves, menuRoute, paletteLeaves, pruneMenu, searchMenu, trailTo } from './menu'

const leaf = (id: string, label: string, description?: string): MenuItem => ({ id, label, resource: id, description, children: [] })

const menu: MenuItem[] = [
  { id: 'dashboard', label: 'Dashboard', url: '/admin', children: [] },
  {
    id: 'setup',
    label: 'Setup',
    kind: 'group',
    children: [
      { id: 'setup/billing', label: 'Billing', kind: 'group', description: 'Plans and rates', children: [leaf('billing_plans', 'Billing plans'), leaf('rate_cards', 'Rate cards')] },
      leaf('roles', 'Team roles'),
    ],
  },
  { id: 'empty', label: 'Empty', kind: 'group', children: [] },
]

describe('menu groups', () => {
  it('lists every non-empty group with the path above it', () => {
    expect(menuGroups(menu).map((g) => [g.id, fullPath(g)])).toEqual([
      ['setup', 'Setup'],
      ['setup/billing', 'Setup / Billing'],
    ])
  })

  it('finds a group and its ancestors by id', () => {
    const found = findGroup(menu, 'setup/billing')
    expect(found?.group.label).toBe('Billing')
    expect(found?.path.map((g) => g.id)).toEqual(['setup'])
    expect(findGroup(menu, 'billing_plans')).toBeUndefined()
  })

  it('treats an item with children, or kind group, as a group', () => {
    expect(isGroup(menu[1])).toBe(true)
    expect(isGroup(menu[0])).toBe(false)
  })
})

describe('a parent that is also a resource or page', () => {
  const parents: MenuItem[] = [
    { id: 'patients', label: 'Patients', resource: 'patients', icon: 'users', children: [leaf('allergies', 'Allergies')] },
    { id: 'reports', label: 'Reports', page: 'reports', children: [{ id: 'exports', label: 'Exports', page: 'exports', children: [] }] },
  ]

  it('becomes a group that leads with the item itself', () => {
    const [patients] = pruneMenu(parents)
    expect(patients).toMatchObject({ id: 'patients', kind: 'group', resource: null })
    expect(patients.children.map((c) => [c.label, c.resource, c.children.length])).toEqual([
      ['Patients', 'patients', 0],
      ['Allergies', 'allergies', 0],
    ])
  })

  it('stays reachable from the menu, search and the current-place trail', () => {
    expect(menuLeaves(parents).map((l) => fullPath(l))).toEqual(['Patients / Patients', 'Patients / Allergies', 'Reports / Reports', 'Reports / Exports'])
    expect(menuRoute(menuLeaves(parents)[0], () => undefined)).toBe('/patients')
    const tree = pruneMenu(parents)
    expect(trailTo(tree, hereOf('/patients'))).toEqual(['patients', tree[0].children[0].id])
    expect(trailTo(tree, hereOf('/reports'))).toEqual(['reports', tree[1].children[0].id])
  })
})

describe('paletteLeaves', () => {
  const summary = (key: string, extra: Partial<ResourceSummary> = {}) =>
    ({ key, label: key, plural_label: key[0].toUpperCase() + key.slice(1), actions: ['index', 'show'], permissions: { index: true }, meta_path: '', ...extra }) as ResourceSummary
  const items: MenuItem[] = [
    { id: 'dashboard', label: 'Dashboard', page: 'dashboard', children: [{ id: 'dev', label: 'Dev', page: 'dev', children: [] }] },
    { id: 'patients', label: 'Patients', resource: 'patients', children: [leaf('allergies', 'Allergies')] },
  ]
  const site = {
    utility_menu: [
      { id: 'status', label: 'Status', page: 'status', children: [] },
      { id: 'logout', label: 'Logout', url: '/logout', children: [] },
    ],
    logout: { url: '/logout', method: 'delete' },
  } as never
  const resources = [
    summary('patients'),
    summary('allergies'),
    summary('archives'),
    summary('patient_notes', { belongs_to: { parent: 'patients', param: 'patient_id', optional: false } }),
    summary('comments', { belongs_to: { parent: 'patients', param: 'patient_id', optional: true } }),
    summary('secrets', { api_denied: { actions: ['index'] } }),
    summary('reports', { actions: ['show'] }),
    summary('locked', { permissions: { index: false } }),
  ]
  const routes = (leaves: ReturnType<typeof paletteLeaves>) => leaves.map((l) => menuRoute(l, () => undefined) ?? l.url)

  it('lists a parent that is a page or resource as well as its children', () => {
    expect(routes(paletteLeaves(items))).toEqual(['/dashboard', '/dev', '/patients', '/allergies'])
  })

  it('adds utility pages, but not sign out', () => {
    expect(routes(paletteLeaves(items, { site, resources: [] }))).toEqual(['/dashboard', '/dev', '/patients', '/allergies', '/status'])
  })

  it('adds every listable resource the menu leaves out, by its plural name', () => {
    const extra = paletteLeaves(items, { site, resources }).slice(5)
    expect(extra.map((l) => [l.label, menuRoute(l, () => undefined)])).toEqual([
      ['Archives', '/archives'],
      ['Comments', '/comments'],
    ])
  })
})

describe('searchMenu', () => {
  it('matches the full path, so a parent word finds its children', () => {
    expect(searchMenu(menu, 'setup billing rate').leaves.map(fullPath)).toEqual(['Setup / Billing / Rate cards'])
  })

  it('also matches descriptions and returns groups separately', () => {
    const { leaves, groups } = searchMenu(menu, 'plans')
    expect(leaves.map((l) => l.id)).toEqual(['billing_plans'])
    expect(groups.map((g) => g.id)).toEqual(['setup/billing'])
  })

  it('keeps leaves in menu order', () => {
    expect(menuLeaves(menu).map((l) => l.id)).toEqual(['dashboard', 'billing_plans', 'rate_cards', 'roles'])
  })
})

describe('routes', () => {
  it('routes a group to its overview page and recognises it as the current place', () => {
    expect(groupRoute('setup/billing')).toBe('/groups/setup/billing')
    expect(hereOf('/groups/setup/billing')).toEqual({ group: 'setup/billing' })
    expect(trailTo(menu, hereOf('/groups/setup/billing'))).toEqual(['setup', 'setup/billing'])
    expect(trailTo(menu, hereOf('/rate_cards'))).toEqual(['setup', 'setup/billing', 'rate_cards'])
  })
})

describe('menuRoute', () => {
  const mapUrl = (url: string) => url.replace('/admin', '')

  it('routes resources, pages and mappable classic URLs', () => {
    expect(menuRoute({ resource: 'authors' }, mapUrl)).toBe('/authors')
    expect(menuRoute({ page: 'ops' }, mapUrl)).toBe('/ops')
    expect(menuRoute({ url: '/admin/billing' }, mapUrl)).toBe('/billing')
  })

  it('leaves a classic-only item as a link out, though it still names its resource', () => {
    expect(menuRoute({ resource: 'staff', url: '/admin/staff', api_denied: true }, mapUrl)).toBeUndefined()
    expect(menuRoute({ page: 'back_office', url: '/admin/back_office', api_denied: true }, mapUrl)).toBeUndefined()
  })
})
