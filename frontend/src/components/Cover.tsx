type CoverVariant = 'north' | 'park' | 'wave' | 'default'

export function coverVariant(hotelId: number, hotelName: string): CoverVariant {
  if (/Север/i.test(hotelName) || Number(hotelId) === 1) return 'north'
  if (/Парк/i.test(hotelName) || Number(hotelId) === 2) return 'park'
  if (/Волна/i.test(hotelName) || Number(hotelId) === 3) return 'wave'
  return 'default'
}

export function coverClass(hotelId: number, hotelName: string): string {
  return `cover-${coverVariant(hotelId, hotelName)}`
}

export function CoverArt({ hotelId, hotelName }: { hotelId: number; hotelName: string }) {
  const variant = coverVariant(hotelId, hotelName)
  if (variant === 'north') {
    return (
      <svg className="cover-art" viewBox="0 0 420 200" preserveAspectRatio="none" aria-hidden="true">
        <circle cx="338" cy="46" r="27" fill="rgba(255,255,255,.22)" />
        <circle cx="338" cy="46" r="42" fill="none" stroke="rgba(255,255,255,.14)" strokeWidth="1.5" />
        <path d="M0 200V156l46-2v-34h34v20h42V93h44v60h32v-38h42v42h34V109h46v49h38v42Z" fill="rgba(255,255,255,.11)" />
        <path d="M0 200V170l58-2v-26h36v18h50v-56h38v60h42v-30h52v38h44v-38h50v66Z" fill="rgba(9,35,32,.22)" />
        <path d="M132 116h7v8h-7zm0 15h7v8h-7zm-8-13h5v36h-5zm97 8h6v7h-6zm0 13h6v7h-6z" fill="rgba(255,255,255,.3)" />
      </svg>
    )
  }
  if (variant === 'park') {
    return (
      <svg className="cover-art" viewBox="0 0 420 200" preserveAspectRatio="none" aria-hidden="true">
        <circle cx="322" cy="52" r="30" fill="rgba(255,255,255,.2)" />
        <path d="M0 200V134c62-30 118 16 192-2s138-36 228 2v66Z" fill="rgba(255,255,255,.12)" />
        <path d="M0 200v-44c72-24 138 12 210-2s146-22 210 6v40Z" fill="rgba(20,45,16,.24)" />
        <g fill="rgba(255,255,255,.23)">
          <circle cx="72" cy="132" r="22" />
          <circle cx="96" cy="142" r="16" />
          <rect x="69" y="148" width="6" height="28" />
          <circle cx="356" cy="138" r="18" />
          <circle cx="336" cy="148" r="13" />
          <rect x="351" y="150" width="5" height="24" />
        </g>
      </svg>
    )
  }
  if (variant === 'wave') {
    return (
      <svg className="cover-art" viewBox="0 0 420 200" preserveAspectRatio="none" aria-hidden="true">
        <circle cx="330" cy="50" r="26" fill="rgba(255,255,255,.22)" />
        <path d="M0 128c58-34 106 28 178 8s136-42 242-6v70H0Z" fill="rgba(255,255,255,.12)" />
        <path d="M0 154c68-28 124 20 202 2s134-24 218 6v38H0Z" fill="rgba(12,28,75,.28)" />
        <path d="M0 174c82-18 138 14 214 2s138-10 206 8v16H0Z" fill="rgba(255,255,255,.13)" />
        <path
          d="M48 122c24-18 44 16 68-2s42-4 56 6M262 128c22-16 38 10 60-2s38-2 48 4"
          fill="none"
          stroke="rgba(255,255,255,.32)"
          strokeWidth="2.5"
          strokeLinecap="round"
        />
      </svg>
    )
  }
  return (
    <svg className="cover-art" viewBox="0 0 420 200" preserveAspectRatio="none" aria-hidden="true">
      <circle cx="336" cy="48" r="30" fill="rgba(255,255,255,.2)" />
      <path d="M0 200V148c68-34 128 14 202-2s142-34 218 2v52Z" fill="rgba(255,255,255,.12)" />
      <path d="M0 200v-30c80-20 142 8 220-4s134-8 200 8v26Z" fill="rgba(35,15,8,.22)" />
    </svg>
  )
}

interface StayCoverProps {
  hotelId: number
  hotelName: string
  city: string
  badge?: string
  subtitle?: string
}

export function StayCover({ hotelId, hotelName, city, badge, subtitle }: StayCoverProps) {
  return (
    <div className={`stay-cover ${coverClass(hotelId, hotelName)}`}>
      <CoverArt hotelId={hotelId} hotelName={hotelName} />
      <div className="cover-content">
        <div className="cover-top">
          <span className="city-pill">
            <svg className="icon" aria-hidden="true"><use href="#i-pin" /></svg>
            {city}
          </span>
          {badge ? <span className="cover-badge">{badge}</span> : null}
        </div>
        <div>
          <div className="cover-hotel">{hotelName}</div>
          {subtitle ? <div className="cover-room">{subtitle}</div> : null}
        </div>
      </div>
    </div>
  )
}
