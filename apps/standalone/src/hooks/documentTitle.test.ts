import { describe, expect, it } from 'vitest'
import { documentTitle } from './useManifest'

describe('documentTitle', () => {
  it("uses classic's separator", () => {
    expect(documentTitle('Posts', 'Dummy Admin', 'Dummy Admin')).toBe('Posts | Dummy Admin')
  })

  it('is the site title alone on a page without one', () => {
    expect(documentTitle(undefined, 'Dummy Admin', 'Admin')).toBe('Dummy Admin')
  })

  it("keeps the shell's site title until the manifest arrives", () => {
    expect(documentTitle(undefined, undefined, 'Dummy Admin')).toBe('Dummy Admin')
    expect(documentTitle('Posts', undefined, 'Dummy Admin')).toBe('Posts | Dummy Admin')
    expect(documentTitle('Edit Post', undefined, 'Posts | Dummy Admin')).toBe('Edit Post | Dummy Admin')
  })
})
