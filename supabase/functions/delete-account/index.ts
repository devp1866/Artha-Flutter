// @ts-nocheck
import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.3"

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

const RECENT_LOGIN_MAX_AGE_SECONDS = 600 // 10 minutes
const STORAGE_PAGE_SIZE = 100

function decodeJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const parts = token.split('.')
    if (parts.length !== 3) return null
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/')
    const padded = base64 + '='.repeat((4 - (base64.length % 4)) % 4)
    return JSON.parse(atob(padded))
  } catch {
    return null
  }
}

function getLatestAuthTimestampSeconds(
  token: string,
  lastSignInAt?: string | null,
): number | null {
  const payload = decodeJwtPayload(token)
  if (payload && Array.isArray(payload.amr) && payload.amr.length > 0) {
    let latest = 0
    for (const entry of payload.amr) {
      const ts = typeof entry === 'object' && entry !== null
        ? Number((entry as { timestamp?: unknown }).timestamp)
        : NaN
      if (Number.isFinite(ts) && ts > latest) latest = ts
    }
    if (latest > 0) return latest
  }
  if (lastSignInAt) {
    const ms = Date.parse(lastSignInAt)
    if (Number.isFinite(ms)) return Math.floor(ms / 1000)
  }
  return null
}

function isBucketNotFoundError(err: { message?: string; statusCode?: string | number } | null): boolean {
  if (!err) return false
  const msg = (err.message ?? '').toLowerCase()
  const code = String(err.statusCode ?? '')
  return code === '404' || msg.includes('not found') || msg.includes('nosuchbucket')
}

async function deleteAllReceiptFiles(supabaseAdmin: any, userId: string): Promise<void> {
  // Always inspect page offset 0 until empty because each iteration removes the batch.
  while (true) {
    const { data: files, error: listErr } = await supabaseAdmin.storage
      .from('receipts')
      .list(userId, { limit: STORAGE_PAGE_SIZE, offset: 0 })

    if (listErr) {
      if (isBucketNotFoundError(listErr)) return
      throw new Error('Failed to list stored receipt files')
    }

    if (!files || files.length === 0) return

    const paths = files.map((f: { name: string }) => `${userId}/${f.name}`)
    const { error: removeErr } = await supabaseAdmin.storage
      .from('receipts')
      .remove(paths)

    if (removeErr) {
      throw new Error('Failed to delete stored receipt files')
    }

    if (files.length < STORAGE_PAGE_SIZE) return
  }
}

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const authHeader = req.headers.get('Authorization')
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return new Response(
        JSON.stringify({ error: 'Missing Authorization header' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(
        JSON.stringify({ error: 'Server misconfiguration' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    })

    // Verify JWT signature and load authoritative user record from GoTrue
    const token = authHeader.slice('Bearer '.length).trim()
    const { data: { user }, error: userError } = await supabaseAdmin.auth.getUser(token)

    if (userError || !user) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Require aal2 when the user has a verified MFA factor
    const hasVerifiedMfa = Array.isArray(user.factors) &&
      user.factors.some((f: { status?: string }) => f?.status === 'verified')
    if (hasVerifiedMfa) {
      const aal = decodeJwtPayload(token)?.aal
      if (aal !== 'aal2') {
        return new Response(
          JSON.stringify({
            error: 'Two-factor verification required before deleting your account.',
            code: 'MFA_REQUIRED',
          }),
          { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }
    }

    // Require recent login (within 10 minutes) before destructive account deletion
    const authTs = getLatestAuthTimestampSeconds(token, user.last_sign_in_at)
    const nowTs = Math.floor(Date.now() / 1000)
    if (authTs === null || nowTs - authTs > RECENT_LOGIN_MAX_AGE_SECONDS) {
      return new Response(
        JSON.stringify({
          error: 'Recent sign-in required. Please verify your identity and try again.',
          code: 'REAUTH_REQUIRED',
        }),
        { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // 1. Delete all storage objects for this user (abort on non-404 errors)
    await deleteAllReceiptFiles(supabaseAdmin, user.id)

    // 2. Delete the auth.users row (all user tables + profiles cascade via FK)
    const { error: deleteAuthError } = await supabaseAdmin.auth.admin.deleteUser(user.id)
    if (deleteAuthError) {
      console.error('[delete-account] auth deletion failed')
      return new Response(
        JSON.stringify({ error: 'Failed to delete account' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    return new Response(
      JSON.stringify({ success: true }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  } catch (error) {
    console.error('[delete-account] unhandled failure')
    return new Response(
      JSON.stringify({ error: 'Account deletion failed. Please try again.' }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})
