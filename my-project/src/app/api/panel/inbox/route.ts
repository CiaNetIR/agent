import { NextRequest, NextResponse } from 'next/server'
import { existsSync, readFileSync } from 'fs'
import path from 'path'
import { db } from '@/lib/db'
import { INSTANCES_DIR } from '@/lib/panel-ops'

export const runtime = 'nodejs'
export const dynamic = 'force-dynamic'

function envOf(id: string) {
  const out: Record<string, string> = {}
  try {
    for (const line of readFileSync(path.join(INSTANCES_DIR, id, 'env'), 'utf8').split('\n')) {
      const i = line.indexOf('=')
      if (i > 0) out[line.slice(0, i)] = line.slice(i + 1)
    }
  } catch {
    /* no env yet */
  }
  return out
}

function live(id: string) {
  return existsSync(path.join(INSTANCES_DIR, id, 'watcher.lock'))
}

async function graph(url: string, token: string, body: unknown) {
  await fetch(url, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
}

export async function GET(req: NextRequest) {
  const url = new URL(req.url)
  const expect = process.env.META_VERIFY_TOKEN || 'cianet-signal'
  if (url.searchParams.get('hub.mode') === 'subscribe' && url.searchParams.get('hub.verify_token') === expect) {
    return new NextResponse(url.searchParams.get('hub.challenge') || '', { status: 200 })
  }
  return new NextResponse('forbidden', { status: 403 })
}

export async function POST(req: NextRequest) {
  const payload = (await req.json().catch(() => null)) as {
    entry?: Array<{
      id?: string
      changes?: Array<{ value?: { metadata?: { phone_number_id?: string }; messages?: Array<{ from?: string; text?: { body?: string } }> } }>
      messaging?: Array<{ sender?: { id?: string }; message?: { text?: string; is_echo?: boolean } }>
    }>
  } | null
  if (!payload?.entry) return NextResponse.json({ ok: true })

  for (const entry of payload.entry) {
    const change = entry.changes?.[0]?.value
    const phoneId = change?.metadata?.phone_number_id
    const msg = change?.messages?.[0]
    if (phoneId && msg?.from && msg.text?.body) {
      const row = await db.tgAccount.findFirst({ where: { phone: phoneId, topic: 'واتساپ', enabled: true } })
      if (row && live(row.id)) {
        const token = envOf(row.id).WHATSAPP_TOKEN
        if (token) {
          await graph(`https://graph.facebook.com/v21.0/${phoneId}/messages`, token, {
            messaging_product: 'whatsapp',
            to: msg.from,
            type: 'text',
            text: { body: `سلام. ایجنت CiaNet روشن است.\nپیام‌ات رسید: ${msg.text.body.slice(0, 160)}` },
          })
        }
      }
    }
    const ig = entry.messaging?.[0]
    if (ig?.sender?.id && ig.message?.text && !ig.message.is_echo && entry.id) {
      const row = await db.tgAccount.findFirst({ where: { phone: entry.id, topic: 'اینستاگرام', enabled: true } })
      if (row && live(row.id)) {
        const token = envOf(row.id).INSTAGRAM_TOKEN
        if (token) {
          await graph(`https://graph.facebook.com/v21.0/${entry.id}/messages`, token, {
            recipient: { id: ig.sender.id },
            message: { text: `سلام. ایجنت CiaNet روشن است.\nپیام‌ات رسید: ${ig.message.text.slice(0, 160)}` },
          })
        }
      }
    }
  }
  return NextResponse.json({ ok: true })
}
