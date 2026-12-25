import type { StatusInfo } from '../utils/status'

interface StatusBadgeProps {
  info: StatusInfo
  noDot?: boolean
}

export function StatusBadge({ info, noDot = false }: StatusBadgeProps) {
  return <span className={`status-badge is-${info.tone} ${noDot ? 'no-dot' : ''}`.trim()}>{info.label}</span>
}
