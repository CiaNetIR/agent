'use client'

import { useEffect, useRef } from 'react'

/** LockScreen — auto-login mode.
 *  When PANEL_PASSWORD_SHA256 is empty, sends {key:'open'} to /api/panel/auth
 *  which returns ok:true immediately (no password check). */
export default function LockScreen({ onUnlock }: { onUnlock: (key: string) => void }) {
  const attempted = useRef(false)
  useEffect(() => {
    if (attempted.current) return
    attempted.current = true
    ;(async () => {
      try {
        const res = await fetch('/api/panel/auth', {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ key: 'open' }),
        })
        const data = await res.json().catch(() => ({}))
        if (res.ok && data.ok) onUnlock(data.sessionToken || 'open-session')
        else setTimeout(() => { attempted.current = false }, 2000)
      } catch { setTimeout(() => { attempted.current = false }, 2000) }
    })()
  }, [onUnlock])

  return (
    <div className="flex min-h-[70vh] items-center justify-center p-4">
      <div className="w-full max-w-sm border border-[#232833] bg-[#101217] p-8 text-center">
        <div className="mx-auto mb-4 flex h-14 w-14 items-center justify-center border border-[#a51f48] text-sm tracking-[0.16em] text-[#f4f4f5]">
          CN
        </div>
        <h1 className="mb-2 text-xl font-semibold text-[#f4f4f5]">اتاق سیگنال</h1>
        <p className="mb-6 text-xs text-[#858b98]">CiaNet — فقط مالک</p>
        <p className="text-sm text-[#858b98]">در حال ورود…</p>
      </div>
    </div>
  )
}
