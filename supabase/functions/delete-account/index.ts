import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.3"

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  // Handle CORS
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'Missing Authorization header' }), { status: 401, headers: corsHeaders })
    }

    // Initialize Supabase admin client with service role key to bypass RLS
    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(JSON.stringify({ error: 'Missing environment variables' }), { status: 500, headers: corsHeaders })
    }

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      }
    })

    // Verify JWT and get user
    const token = authHeader.replace('Bearer ', '')
    const { data: { user }, error: userError } = await supabaseAdmin.auth.getUser(token)

    if (userError || !user) {
      return new Response(JSON.stringify({ error: 'Unauthorized', details: userError }), { status: 401, headers: corsHeaders })
    }

    const userId = user.id
    console.log('Starting deletion for user account')

    // 1. Delete all database records (RLS bypassed)
    // expense_tags cascades when expenses or tags are deleted
    await supabaseAdmin.from('expenses').delete().eq('user_id', userId)
    await supabaseAdmin.from('categories').delete().eq('user_id', userId)
    await supabaseAdmin.from('budgets').delete().eq('user_id', userId)
    await supabaseAdmin.from('subscriptions').delete().eq('user_id', userId)
    await supabaseAdmin.from('tags').delete().eq('user_id', userId)
    await supabaseAdmin.from('ledger_people').delete().eq('user_id', userId)
    await supabaseAdmin.from('ledger_entries').delete().eq('user_id', userId)

    // 2. Empty receipts bucket for this user
    // Assumes files are stored under receipts/{userId}/...
    const { data: files } = await supabaseAdmin.storage.from('receipts').list(userId)
    if (files && files.length > 0) {
      const paths = files.map(f => `${userId}/${f.name}`)
      await supabaseAdmin.storage.from('receipts').remove(paths)
    }

    // 3. Delete the user from auth.users
    const { error: deleteUserError } = await supabaseAdmin.auth.admin.deleteUser(userId)
    if (deleteUserError) {
      throw deleteUserError
    }

    console.log('Successfully deleted user account')

    return new Response(JSON.stringify({ success: true }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 200,
    })
  } catch (error) {
    console.error('Error deleting account:', error)
    return new Response(JSON.stringify({ error: error.message || 'Internal Server Error' }), {
      status: 400,
      headers: corsHeaders,
    })
  }
})
