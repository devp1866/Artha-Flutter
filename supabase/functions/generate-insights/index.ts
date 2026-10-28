// @ts-nocheck
import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.3"

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req: Request) => {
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
    const geminiApiKey = Deno.env.get('GEMINI_API_KEY')

    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(
        JSON.stringify({ error: 'Server misconfiguration: missing Supabase env vars' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (!geminiApiKey) {
      return new Response(
        JSON.stringify({ error: 'GEMINI_API_KEY is not configured on Supabase Secrets' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Admin client to verify user and query dynamic app_config
    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    })

    const token = authHeader.replace('Bearer ', '')
    const { data: { user }, error: userError } = await supabaseAdmin.auth.getUser(token)

    if (userError || !user) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized', details: userError?.message }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const userId = user.id
    const body = await req.json().catch(() => ({}))

    // ── Check AI Insights Opt-in ─────────────────────────────────────────────
    // Check if user has opted in via profiles table or request body
    const { data: profile } = await supabaseAdmin
      .from('profiles')
      .select('ai_insights_enabled')
      .eq('id', userId)
      .maybeSingle()

    const isOptedIn = profile?.ai_insights_enabled ?? false

    if (!isOptedIn && !body.optIn) {
      return new Response(
        JSON.stringify({
          error: 'AI Insights are disabled',
          requiresOptIn: true,
          message: 'Explicit user opt-in is required before transmitting anonymized data to Gemini.'
        }),
        { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // If user provided opt-in flag in this request, persist it to profile
    if (!isOptedIn && body.optIn) {
      await supabaseAdmin
        .from('profiles')
        .upsert({ id: userId, ai_insights_enabled: true })
    }

    // ── Fetch Dynamic Gemini Model from app_config ───────────────────────────
    const { data: config } = await supabaseAdmin
      .from('app_config')
      .select('gemini_model')
      .eq('id', true)
      .maybeSingle()

    const model = config?.gemini_model || 'gemini-2.5-flash'

    // ── Build Privacy-Preserving Aggregate Prompt ───────────────────────────
    // STRICT PRIVACY: Aggregate numbers ONLY. No raw notes, payees, or contact names.
    const topCategoryName = typeof body.topCategoryName === 'string' ? body.topCategoryName.slice(0, 50) : 'General'
    const healthScore = typeof body.healthScore === 'number' ? Math.round(body.healthScore) : 75
    const overBudgetCategories = typeof body.overBudgetCategories === 'number' ? body.overBudgetCategories : 0
    const highestSpendDay = typeof body.highestSpendDay === 'string' ? body.highestSpendDay.slice(0, 30) : 'None'
    const totalSpend = typeof body.totalSpend === 'number' ? body.totalSpend : null

    let prompt = `Act as a realistic personal finance coach for an Indian user. Analyze the data and provide ONE insightful, actionable observation or tip (max 150 chars, plain text only, no emojis):\n`
    prompt += `Top spend: ${topCategoryName}\n`
    prompt += `Health score: ${healthScore}/100\n`
    prompt += `Over budget: ${overBudgetCategories > 0 ? 'yes' : 'none'}\n`
    prompt += `High spend day: ${highestSpendDay}\n`
    if (totalSpend !== null) {
      prompt += `Monthly spend: ₹${totalSpend.toFixed(0)}\n`
    }

    // ── Invoke Google Gemini API ─────────────────────────────────────────────
    const geminiEndpoint = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiApiKey}`

    const payload = {
      contents: [
        {
          parts: [{ text: prompt }]
        }
      ],
      generationConfig: {
        maxOutputTokens: 100,
        temperature: 0.7,
      }
    }

    const geminiRes = await fetch(geminiEndpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    })

    if (!geminiRes.ok) {
      const errText = await geminiRes.text()
      console.error(`[generate-insights] Gemini API error (${geminiRes.status}):`, errText)
      return new Response(
        JSON.stringify({ error: `Gemini API returned status ${geminiRes.status}`, details: errText }),
        { status: 502, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const geminiData = await geminiRes.json()
    const candidates = geminiData?.candidates
    let tipText = ''

    if (candidates && candidates.length > 0) {
      const parts = candidates[0]?.content?.parts
      if (parts && parts.length > 0) {
        tipText = (parts[0]?.text || '').replaceAll('\n', ' ').trim()
      }
    }

    if (!tipText) {
      tipText = 'Review recurring subscriptions and food orders to keep your budget on track this week.'
    }

    return new Response(
      JSON.stringify({
        success: true,
        tip: tipText,
        model: model,
      }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )

  } catch (error) {
    console.error('[generate-insights] Unhandled error:', error)
    return new Response(
      JSON.stringify({ error: (error as Error)?.message ?? 'Internal Server Error' }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})

