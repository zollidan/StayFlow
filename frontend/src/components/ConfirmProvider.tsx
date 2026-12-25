import { createContext, useCallback, useContext, useRef, useState, type ReactNode } from 'react'
import { Modal } from './Modal'

interface ConfirmOptions {
  title: string
  message: ReactNode
  confirmText?: string
  cancelText?: string
  tone?: 'primary' | 'danger'
}

type ConfirmFn = (options: ConfirmOptions) => Promise<boolean>

const ConfirmContext = createContext<ConfirmFn | null>(null)

export function ConfirmProvider({ children }: { children: ReactNode }) {
  const [options, setOptions] = useState<ConfirmOptions | null>(null)
  const resolveRef = useRef<((value: boolean) => void) | null>(null)

  const confirm = useCallback<ConfirmFn>((nextOptions) => {
    return new Promise<boolean>((resolve) => {
      resolveRef.current?.(false)
      resolveRef.current = resolve
      setOptions(nextOptions)
    })
  }, [])

  const settle = (value: boolean) => {
    const resolve = resolveRef.current
    resolveRef.current = null
    setOptions(null)
    resolve?.(value)
  }

  return (
    <ConfirmContext.Provider value={confirm}>
      {children}
      {options ? (
        <Modal title={options.title} size="modal-sm" center onClose={() => settle(false)}>
          <div className="modal-form">
            <p className="muted" style={{ fontSize: 14, lineHeight: 1.55 }}>
              {options.message}
            </p>
            <div className="modal-foot">
              <button type="button" className="btn btn-ghost" onClick={() => settle(false)}>
                {options.cancelText || 'Отмена'}
              </button>
              <button
                type="button"
                className={`btn ${options.tone === 'danger' ? 'btn-danger' : 'btn-primary'}`}
                onClick={() => settle(true)}
              >
                {options.confirmText || 'Подтвердить'}
              </button>
            </div>
          </div>
        </Modal>
      ) : null}
    </ConfirmContext.Provider>
  )
}

export function useConfirm(): ConfirmFn {
  const ctx = useContext(ConfirmContext)
  if (!ctx) throw new Error('useConfirm must be used within ConfirmProvider')
  return ctx
}
