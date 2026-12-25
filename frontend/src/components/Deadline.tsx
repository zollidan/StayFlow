import { useEffect, useState } from 'react'
import { deadlineText } from '../utils/format'

function useDeadlineText(iso: string): string {
  const [text, setText] = useState(() => deadlineText(iso))

  useEffect(() => {
    setText(deadlineText(iso))
    const timer = window.setInterval(() => setText(deadlineText(iso)), 1000)
    return () => window.clearInterval(timer)
  }, [iso])

  return text
}

export function Deadline({ iso, className = 'countdown' }: { iso: string; className?: string }) {
  const text = useDeadlineText(iso)
  return (
    <span className={`${className} ${text === 'срок истёк' ? 'is-expired' : ''}`.trim()}>{text}</span>
  )
}
