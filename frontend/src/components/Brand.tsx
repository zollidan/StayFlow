import { Link } from 'react-router-dom'

export function BrandMark({ className = 'brand-mark' }: { className?: string }) {
  return (
    <svg className={className} viewBox="0 0 64 64" aria-hidden="true">
      <defs>
        <linearGradient id="sfLogoGrad" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="#23766b" />
          <stop offset="1" stopColor="#0b322e" />
        </linearGradient>
      </defs>
      <rect width="64" height="64" rx="17" fill="url(#sfLogoGrad)" />
      <path
        d="M45 21c-7-5-19-3-21 6-2 8 9 9 15 12 7 3 6 12-4 14-6 1-13-1-17-5"
        fill="none"
        stroke="#fff"
        strokeWidth="6"
        strokeLinecap="round"
      />
      <circle cx="47" cy="15" r="5" fill="#ffb48a" />
    </svg>
  )
}

export function Brand({ to = '/' }: { to?: string }) {
  return (
    <Link className="brand" to={to} aria-label="StayFlow — на главную">
      <BrandMark />
      <span className="brand-name">
        Stay<span>Flow</span>
      </span>
    </Link>
  )
}
