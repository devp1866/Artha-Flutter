// @ts-nocheck
import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.3"

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

const DEFAULT_MODEL = 'gemini-4-hydrogen'
const FALLBACK_MODELS = ['gemini-4-hydrogen', 'gemini-3.8-flash', 'gemini-3.5-flash-lite']
const INTERACTIONS_ENDPOINT = 'https://generativelanguage.googleapis.com/v1beta/interactions'

const GUARDRAIL_WARNING =
  "Caution: Ask Artha only answers direct questions about your tracked expenses, budgets, subscriptions, forecasts, and balances. Unrelated or general questions aren't supported."

function resolveActiveModel(configuredModel?: string | null): string {
  const cleaned = (configuredModel || '').replace(/^models\//, '').trim()
  if (!cleaned) return DEFAULT_MODEL
  // Automatically upgrade any deprecated 1.x / 2.x or retired 3.5/3.7 flash IDs
  const lower = cleaned.toLowerCase()
  if (
    lower.startsWith('gemini-1.') ||
    lower.startsWith('gemini-2.') ||
    lower === 'gemini-3.5-flash' ||
    lower === 'gemini-3.7-flash'
  ) {
    return DEFAULT_MODEL
  }
  return cleaned
}

function extractInteractionText(data: any): string {
  // Primary Interactions API response schema (`Api-Revision: 2026-05-20`): steps[]
  if (Array.isArray(data?.steps)) {
    const modelSteps = data.steps.filter((s: any) => s?.type === 'model_output')
    for (let i = modelSteps.length - 1; i >= 0; i--) {
      const content = modelSteps[i]?.content
      if (Array.isArray(content)) {
        const text = content
          .filter((c: any) => c?.type === 'text' && typeof c?.text === 'string')
          .map((c: any) => c.text)
          .join(' ')
          .trim()
        if (text) return text
      }
    }
  }

  // Secondary compatibility: flat outputs[] if revision header omitted by proxy
  if (Array.isArray(data?.outputs)) {
    for (let i = data.outputs.length - 1; i >= 0; i--) {
      const text = data.outputs[i]?.text
      if (typeof text === 'string' && text.trim()) {
        return text.trim()
      }
    }
  }

  return ''
}

async function callGeminiInteraction(params: {
  apiKey: string
  primaryModel: string
  systemInstruction: string
  input: string
}): Promise<{ text: string; model: string; status: number; errText?: string }> {
  const candidates = Array.from(new Set([params.primaryModel, ...FALLBACK_MODELS]))

  let lastStatus = 502
  let lastErr = ''

  for (const model of candidates) {
    const res = await fetch(INTERACTIONS_ENDPOINT, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': params.apiKey,
        'Api-Revision': '2026-05-20',
      },
      body: JSON.stringify({
        model,
        system_instruction: params.systemInstruction,
        input: params.input,
        store: false,
        generation_config: {
          thinking_level: 'low',
        },
      }),
    })

    if (res.ok) {
      const json = await res.json()
      const text = extractInteractionText(json)
      return { text, model, status: 200 }
    }

    lastStatus = res.status
    lastErr = await res.text()
    console.warn(`[generate-insights] Interactions call failed for model=${model} (${res.status}):`, lastErr)

    // Try the next fallback model when this model ID is unavailable or unsupported for the tier
    const lowerErr = lastErr.toLowerCase()
    const isModelUnavailable =
      res.status === 404 ||
      ((res.status === 400 || res.status === 403) && lowerErr.includes('model'))
    if (!isModelUnavailable) {
      break
    }
  }

  return { text: '', model: candidates[0], status: lastStatus, errText: lastErr }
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

    const model = resolveActiveModel(config?.gemini_model)

    // ── Branch A: Ask Artha Concise Commentary Mode ──────────────────────────
    if (body.mode === 'ask_artha') {
      const question = typeof body.question === 'string' ? body.question.slice(0, 220).trim() : ''
      const deterministicAnswer = typeof body.deterministicAnswer === 'string'
        ? body.deterministicAnswer.slice(0, 500).trim()
        : ''
      const metrics = typeof body.metrics === 'object' && body.metrics !== null
        ? JSON.stringify(body.metrics).slice(0, 700)
        : '{}'

      if (!question || question.length < 3 || !deterministicAnswer) {
        return new Response(
          JSON.stringify({ success: true, answer: GUARDRAIL_WARNING, model }),
          { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }

      const systemInstruction =
        `You are Artha's concise personal finance analyst. ` +
        `Rules: (1) Write 1 to 2 direct sentences (max 50 words), plain text only, no markdown or emojis. ` +
        `(2) Stay strictly grounded in the provided verified figures with one brief practical observation. ` +
        `(3) Never give stock, crypto, tax, or legal advice, and never write generic theory. ` +
        `(4) If off-topic or unrelated to personal finance/budgets/expenses, reply ONLY with: ${GUARDRAIL_WARNING}`

      const input =
        `User question: ${question}\n` +
        `Verified on-device calculation: ${deterministicAnswer}\n` +
        `Aggregated metrics (anonymized): ${metrics}`

      const result = await callGeminiInteraction({
        apiKey: geminiApiKey,
        primaryModel: model,
        systemInstruction,
        input,
      })

      if (result.status !== 200 || !result.text) {
        return new Response(
          JSON.stringify({ success: true, answer: deterministicAnswer, fallback: true, model: result.model }),
          { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }

      const answer = result.text.replaceAll(/\n{2,}/g, ' ').trim()
      return new Response(
        JSON.stringify({
          success: true,
          answer: answer || deterministicAnswer,
          model: result.model,
        }),
        { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // ── Branch B: Monthly Single Insight Card Tip ────────────────────────────
    // STRICT PRIVACY: Aggregate numbers ONLY. No raw notes, payees, or contact names.
    const topCategoryName = typeof body.topCategoryName === 'string' ? body.topCategoryName.slice(0, 50) : 'General'
    const healthScore = typeof body.healthScore === 'number' ? Math.round(body.healthScore) : 75
    const overBudgetCategories = typeof body.overBudgetCategories === 'number' ? body.overBudgetCategories : 0
    const highestSpendDay = typeof body.highestSpendDay === 'string' ? body.highestSpendDay.slice(0, 30) : 'None'
    const totalSpend = typeof body.totalSpend === 'number' ? body.totalSpend : null

    let inputPrompt = `Analyze the aggregated monthly stats and provide ONE concise actionable tip:\n`
    inputPrompt += `Top spend: ${topCategoryName}\n`
    inputPrompt += `Health score: ${healthScore}/100\n`
    inputPrompt += `Over budget: ${overBudgetCategories > 0 ? 'yes' : 'none'}\n`
    inputPrompt += `High spend day: ${highestSpendDay}\n`
    if (totalSpend !== null) {
      inputPrompt += `Monthly spend: ₹${totalSpend.toFixed(0)}\n`
    }

    const result = await callGeminiInteraction({
      apiKey: geminiApiKey,
      primaryModel: model,
      systemInstruction:
        'Act as a realistic personal finance coach. Provide ONE direct, practical observation or tip under 150 characters, plain text only, no markdown, no emojis.',
      input: inputPrompt,
    })

    if (result.status !== 200) {
      return new Response(
        JSON.stringify({ error: `Gemini Interactions API returned status ${result.status}`, details: result.errText }),
        { status: 502, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const tipText = (result.text || '').replaceAll('\n', ' ').trim() ||
      'Review recurring subscriptions and food orders to keep your budget on track this week.'

    return new Response(
      JSON.stringify({
        success: true,
        tip: tipText,
        model: result.model,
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
