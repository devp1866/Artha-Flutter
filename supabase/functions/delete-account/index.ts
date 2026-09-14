import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.3"

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req: Request) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      return new Response(
        JSON.stringify({ error: 'Missing Authorization header' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(
        JSON.stringify({ error: 'Server misconfiguration: missing env vars' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Admin client bypasses RLS — safe for server-side deletion
    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    })

    // Verify the incoming JWT and extract the requesting user
    const token = authHeader.replace('Bearer ', '')
    const { data: { user }, error: userError } = await supabaseAdmin.auth.getUser(token)

    if (userError || !user) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized', details: userError?.message }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const userId = user.id
    console.log(`[delete-account] Starting deletion for user: ${userId}`)

    // ── Step 1: Delete user data in correct FK dependency order ────────────────

    // Junction table first (expense_tags references both expenses and tags)
    const { error: etErr } = await supabaseAdmin
      .from('expense_tags')
      .delete()
      .in('expense_id',
        supabaseAdmin.from('expenses').select('id').eq('user_id', userId)
      )
    if (etErr) console.warn('[delete-account] expense_tags delete warning:', etErr.message)

    // Core data tables
    const tables = [
      'expenses',
      'categories',
      'budgets',
      'subscriptions',
      'tags',
      'import_jobs',
      // Ledger entries BEFORE ledger_people (ledger_entries.person_id -> ledger_people)
      'ledger_entries',
      'ledger_people',
      // Entitlements last — FK references auth.users directly
      'user_entitlements',
    ]

    for (const table of tables) {
      const { error: tErr } = await supabaseAdmin
        .from(table)
        .delete()
        .eq('user_id', userId)
      if (tErr) {
        // Log but don't abort — missing rows are fine, wrong order is not
        console.warn(`[delete-account] ${table} delete warning:`, tErr.message)
      }
    }

    // ── Step 2: Clean up storage (receipts bucket) ─────────────────────────────
    try {
      const { data: files } = await supabaseAdmin.storage
        .from('receipts')
        .list(userId)
      if (files && files.length > 0) {
        const paths = files.map((f: { name: string }) => `${userId}/${f.name}`)
        const { error: storageErr } = await supabaseAdmin.storage
          .from('receipts')
          .remove(paths)
        if (storageErr) {
          console.warn('[delete-account] storage delete warning:', storageErr.message)
        }
      }
    } catch (storageEx) {
      // Non-fatal: storage bucket may not exist or may be empty
      console.warn('[delete-account] storage exception:', storageEx)
    }

    // ── Step 3: Delete the auth.users row ──────────────────────────────────────
    // With all FK child rows gone (or cascaded), this will now succeed.
    const { error: deleteAuthError } = await supabaseAdmin.auth.admin.deleteUser(userId)
    if (deleteAuthError) {
      console.error('[delete-account] auth.admin.deleteUser failed:', deleteAuthError)
      return new Response(
        JSON.stringify({
          error: 'Failed to delete auth user',
          details: deleteAuthError.message,
        }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    console.log(`[delete-account] Successfully deleted user: ${userId}`)

    return new Response(
      JSON.stringify({ success: true }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )

  } catch (error) {
    console.error('[delete-account] Unhandled error:', error)
    return new Response(
      JSON.stringify({ error: (error as Error)?.message ?? 'Internal Server Error' }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})

