import { describe, expect, it } from 'vitest'
import { mergeRow } from './live-rows'

const a = { id: 'a', name: 'Anna' }
const b = { id: 'b', name: 'Bo' }

describe('mergeRow', () => {
  it('legger til, bytter ut på samme plass og fjerner', () => {
    expect(mergeRow([a], { eventType: 'INSERT', new: b, old: {} })).toEqual([a, b])
    expect(mergeRow([a, b], { eventType: 'UPDATE', new: { id: 'a', name: 'Ada' }, old: { id: 'a' } })).toEqual([{ id: 'a', name: 'Ada' }, b])
    expect(mergeRow([a, b], { eventType: 'DELETE', new: {}, old: { id: 'a' } })).toEqual([b])
  })
  it('samme INSERT to ganger gir ikke dobbel rad', () => {
    expect(mergeRow([a], { eventType: 'INSERT', new: a, old: {} })).toEqual([a])
  })
  it('oppdatering av en ukjent rad tas med (INSERT kan ha gått tapt)', () => {
    expect(mergeRow([a], { eventType: 'UPDATE', new: b, old: { id: 'b' } })).toEqual([a, b])
  })
  it('DELETE fra en annen økt og tom rad endrer ingenting', () => {
    const rows = [a]
    expect(mergeRow(rows, { eventType: 'DELETE', new: {}, old: { id: 'x' } })).toBe(rows)
    expect(mergeRow(rows, { eventType: 'UPDATE', new: {}, old: {} })).toBe(rows)
  })
})
