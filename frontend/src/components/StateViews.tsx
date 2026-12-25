import type { ReactNode } from 'react'
import { Icon } from './Icon'

export function LoadingState({ text = 'Загружаем данные…' }: { text?: string }) {
  return (
    <div className="loading-state">
      <span className="spinner" aria-hidden="true" />
      <span>{text}</span>
    </div>
  )
}

interface EmptyStateProps {
  iconName?: string
  title: string
  text?: string
  action?: ReactNode
  danger?: boolean
}

export function EmptyState({ iconName = 'info', title, text, action, danger = false }: EmptyStateProps) {
  return (
    <div className="empty-state">
      <div
        className="empty-icon"
        style={danger ? { background: 'var(--red-soft)', color: 'var(--red)' } : undefined}
      >
        <Icon name={iconName} className="icon-xl" />
      </div>
      <h3>{title}</h3>
      {text ? <p>{text}</p> : null}
      {action}
    </div>
  )
}

export function ErrorState({ message, onRetry }: { message: string; onRetry?: () => void }) {
  return (
    <div className="empty-state">
      <div className="empty-icon" style={{ background: 'var(--red-soft)', color: 'var(--red)' }}>
        <Icon name="alert" className="icon-xl" />
      </div>
      <h3>Что-то пошло не так</h3>
      <p>{message}</p>
      {onRetry ? (
        <button type="button" className="btn btn-ghost" onClick={onRetry}>
          <Icon name="refresh" className="icon-sm" />
          Повторить
        </button>
      ) : null}
    </div>
  )
}

interface PageHeaderProps {
  title: string
  subtitle?: string
  actions?: ReactNode
}

export function PageHeader({ title, subtitle, actions }: PageHeaderProps) {
  return (
    <div className="page-head">
      <div>
        <h1 className="page-title">{title}</h1>
        {subtitle ? <p className="page-sub">{subtitle}</p> : null}
      </div>
      {actions ? <div className="page-actions">{actions}</div> : null}
    </div>
  )
}
