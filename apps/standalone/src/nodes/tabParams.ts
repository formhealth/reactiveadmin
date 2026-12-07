import { createContext, useCallback } from 'react'
import { useSearchParams } from 'react-router'
import type { Node as NodeData } from '@/api/generated/model'

export const TabParamsContext = createContext<Map<NodeData, string> | undefined>(undefined)

const nested = (node: NodeData): NodeData[] => [
  ...(node.header_actions ?? []),
  ...(node.summary_nodes ?? []),
  ...(node.children ?? []),
  ...(node.rows ?? []).flatMap((row) => (Array.isArray(row) ? row : row.value)),
]

// Each tab group on a page keeps its own query param, so picking a tab in one leaves the others alone. The first keeps
// the plain `?tab=` that single-group links already use; the rest are numbered in page order.
export function tabParams(nodes: NodeData[], prefix = 'tab'): Map<NodeData, string> {
  const params = new Map<NodeData, string>()
  const walk = (node: NodeData) => {
    if (node.type === 'tabs') params.set(node, params.size ? `${prefix}${params.size + 1}` : prefix)
    nested(node).forEach(walk)
  }
  nodes.forEach(walk)
  return params
}

export const withoutPrefix = (params: URLSearchParams, prefix: string) => {
  const next = new URLSearchParams(params)
  ;[...params.keys()].filter((key) => key.startsWith(prefix)).forEach((key) => next.delete(key))
  return next
}

// Drops the tab params a closed overlay or a removed row left behind, so a shared link doesn't carry them. Touches the
// URL only when one is there, since every change is a navigation.
export function useDropTabParams() {
  const [params, setParams] = useSearchParams()
  return useCallback(
    (prefix: string) => {
      if ([...params.keys()].some((key) => key.startsWith(prefix))) setParams((prev) => withoutPrefix(prev, prefix), { replace: true })
    },
    [params, setParams],
  )
}
