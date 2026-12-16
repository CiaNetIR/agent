import { NextRequest, NextResponse } from 'next/server'
import { verifyKey } from '@/lib/panel-server'
import { testProvider } from '@/lib/llm-providers'

export const runtime = 'nodejs'
export const dynamic = 'force-dynamic'

/** POST /api/panel/llm/providers/:id/test — used by the provider list UI. */
type Ctx = { params: Promise<{ id: string }> }

export async function POST(req: NextRequest, ctx: Ctx) {
  if (!verifyKey(req.headers.get('x-panel-key'))) {
    return NextResponse.json({ ok: false }, { status: 401 })
  }
  const { id } = await ctx.params
  let body: { modelId?: string } = {}
  try {
    body = (await req.json()) as { modelId?: string }
  } catch {
    // empty body is valid — the provider's default model will be used
  }
  const res = await testProvider(id, body.modelId)
  if (!res.ok) {
    return NextResponse.json(
      { ok: false, error: res.error, kind: res.kind, record: res.record },
      { status: 502 }
    )
  }
  return NextResponse.json({ ok: true, record: res.record })
}
