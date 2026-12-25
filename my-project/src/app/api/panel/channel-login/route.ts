import { NextRequest, NextResponse } from 'next/server'
import { mkdirSync } from 'fs'
import path from 'path'
import { db } from '@/lib/db'
import { verifyKey, readJsonSafe } from '@/lib/panel-server'
import { INSTANCES_DIR, audit, writeJsonAtomic, writeTextAtomic } from '@/lib/panel-ops'

export const runtime = 'nodejs'
export const dynamic = 'force-dynamic'

const PLATFORMS = {
  whatsapp: 'واتساپ',
  instagram: 'اینستاگرام',
  rubika: 'روبیکا',
} as const

type Platform = keyof typeof PLATFORMS

async function tokenWorks(platform: Platform, token: string, externalId: string) {
  if (platform === 'rubika') {
    const res = await fetch(`https://botapi.rubika.ir/v3/${encodeURIComponent(token)}/getMe`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
    })
    if (!res.ok) return false
    const body = (await res.json().catch(() => null)) as { bot?: unknown; status?: string } | null
    return Boolean(body && (body.bot || body.status === 'OK' || body.status === 'ok'))
  }
  const url =
    platform === 'whatsapp'
      ? `https://graph.facebook.com/v21.0/${encodeURIComponent(externalId)}?fields=display_phone_number,verified_name&access_token=${encodeURIComponent(token)}`
      : `https://graph.facebook.com/v21.0/${encodeURIComponent(externalId)}?fields=username,name&access_token=${encodeURIComponent(token)}`
  const res = await fetch(url)
  if (!res.ok) return false
  const body = (await res.json().catch(() => null)) as { id?: string; error?: unknown } | null
  return Boolean(body && body.id && !body.error)
}

export async function POST(req: NextRequest) {
  if (!verifyKey(req.headers.get('x-panel-key'))) {
    return NextResponse.json({ ok: false }, { status: 401 })
  }
  let body: { platform?: string; label?: string; token?: string; externalId?: string }
  try {
    body = await req.json()
  } catch {
    return NextResponse.json({ ok: false, error: 'بدنه نامعتبر' }, { status: 400 })
  }
  const platform = String(body.platform || '') as Platform
  if (!(platform in PLATFORMS)) {
    return NextResponse.json({ ok: false, error: 'پلتفرم نامعتبر' }, { status: 400 })
  }
  const label = String(body.label || '').trim()
  const token = String(body.token || '').trim()
  const externalId = String(body.externalId || '').trim()
  if (!label || label.length > 40) {
    return NextResponse.json({ ok: false, error: 'عنوان لازم است' }, { status: 400 })
  }
  if (token.length < 12 || token.length > 2000) {
    return NextResponse.json({ ok: false, error: 'توکن معتبر نیست' }, { status: 400 })
  }
  if (platform !== 'rubika' && !/^[A-Za-z0-9._-]{4,64}$/.test(externalId)) {
    return NextResponse.json({ ok: false, error: 'شناسهٔ صفحه یا شماره معتبر نیست' }, { status: 400 })
  }
  let ok = false
  try {
    ok = await tokenWorks(platform, token, externalId)
  } catch {
    ok = false
  }
  if (!ok) {
    return NextResponse.json(
      { ok: false, error: 'توکن یا شناسه پذیرفته نشد. رمز عبور اکانت را نفرست؛ توکن رسمی خودت را بگذار.' },
      { status: 400 }
    )
  }

  const persona = 'تو دستیار CiaNet هستی. کوتاه، فارسی و دقیق جواب بده. توکن و رمز را هرگز تکرار نکن.'
  const row = await db.tgAccount.create({
    data: {
      label,
      topic: PLATFORMS[platform],
      phone: externalId,
      session: token,
      persona,
      footer: '',
      thinking: true,
      enabled: true,
    },
  })
  const dir = path.join(INSTANCES_DIR, row.id)
  mkdirSync(dir, { recursive: true })
  const env =
    platform === 'rubika'
      ? `RUBIKA_TOKEN=${token}\n`
      : platform === 'whatsapp'
        ? `WHATSAPP_TOKEN=${token}\nWHATSAPP_PHONE_ID=${externalId}\n`
        : `INSTAGRAM_TOKEN=${token}\nINSTAGRAM_ID=${externalId}\n`
  writeTextAtomic(path.join(dir, 'env'), env)
  const cfg = readJsonSafe<Record<string, unknown>>(path.join(dir, 'config.json'), {})
  cfg.label = label
  cfg.topic = PLATFORMS[platform]
  cfg.platform = platform
  cfg.externalId = externalId
  cfg.persona = persona
  cfg.thinking = true
  writeJsonAtomic(path.join(dir, 'config.json'), cfg)
  audit('channel_login', `${platform} ${row.id}`)
  const webhook =
    platform === 'rubika'
      ? ''
      : `${req.nextUrl.origin}/api/panel/inbox`
  return NextResponse.json({ ok: true, id: row.id, webhook })
}
