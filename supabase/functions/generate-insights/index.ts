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
const MAX_REQUEST_BYTES = 8192
const DAILY_AI_LIMIT = 10

const GUARDRAIL_WARNING =
  "Caution: Ask Artha only answers direct questions about your tracked expenses, budgets, subscriptions, forecasts, and balances. Unrelated or general questions aren't supported."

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

function hasVerifiedMfaFactor(user: any): boolean {
  return Array.isArray(user?.factors) &&
    user.factors.some((f: any) => f?.status === 'verified')
}

function resolveActiveModel(configuredModel?: string | null): string {
  const cleaned = (configuredModel || '').replace(/^models\//, '').trim()
  if (!cleaned) return DEFAULT_MODEL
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

function sanitizeCurrencyCode(raw?: string | null): string {
  const code = (raw || '').trim().toUpperCase()
  return /^[A-Z]{3}$/.test(code) ? code : 'INR'
}

async function callGeminiInteraction(params: {
  apiKey: string
  primaryModel: string
  systemInstruction: string
  input: string
}): Promise<{ text: string; model: string; status: number }> {
  const candidates = Array.from(new Set([params.primaryModel, ...FALLBACK_MODELS]))

  let lastStatus = 502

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
    const errBody = await res.text()
    console.warn(`[generate-insights] model call failed (${res.status})`)

    const lowerErr = errBody.toLowerCase()
    const isModelUnavailable =
      res.status === 404 ||
      ((res.status === 400 || res.status === 403) && lowerErr.includes('model'))
    if (!isModelUnavailable) {
      break
    }
  }

  return { text: '', model: candidates[0], status: lastStatus }
}

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const authHeader = req.headers.get('Authorization')
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const declaredLength = Number(req.headers.get('content-length') || '0')
    if (declaredLength > MAX_REQUEST_BYTES) {
      return new Response(
        JSON.stringify({ error: 'Request payload too large' }),
        { status: 413, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const rawBody = await req.text()
    if (new TextEncoder().encode(rawBody).length > MAX_REQUEST_BYTES) {
      return new Response(
        JSON.stringify({ error: 'Request payload too large' }),
        { status: 413, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    let body: Record<string, any> = {}
    if (rawBody.trim().length > 0) {
      try {
        const parsed = JSON.parse(rawBody)
        if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
          return new Response(
            JSON.stringify({ error: 'Invalid request body' }),
            { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
          )
        }
        body = parsed
      } catch {
        return new Response(
          JSON.stringify({ error: 'Invalid JSON body' }),
          { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    const geminiApiKey = Deno.env.get('GEMINI_API_KEY')

    if (!supabaseUrl || !serviceRoleKey || !geminiApiKey) {
      console.error('[generate-insights] missing required server secrets')
      return new Response(
        JSON.stringify({ error: 'Service temporarily unavailable' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    })

    const token = authHeader.slice('Bearer '.length).trim()
    const { data: { user }, error: userError } = await supabaseAdmin.auth.getUser(token)

    if (userError || !user) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Enforce aal2 when the user has a verified MFA factor
    if (hasVerifiedMfaFactor(user)) {
      const aal = decodeJwtPayload(token)?.aal
      if (aal !== 'aal2') {
        return new Response(
          JSON.stringify({ error: 'Two-factor verification required' }),
          { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        )
      }
    }

    const userId = user.id

    // Never auto-opt-in from a request flag — require persisted opt-in in profiles
    const { data: profile } = await supabaseAdmin
      .from('profiles')
      .select('ai_insights_enabled, currency_code')
      .eq('id', userId)
      .maybeSingle()

    if (!profile?.ai_insights_enabled) {
      return new Response(
        JSON.stringify({
          error: 'AI Insights are disabled',
          requiresOptIn: true,
        }),
        { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Enforce atomic daily per-user quota in Postgres
    const { data: quota, error: quotaErr } = await supabaseAdmin.rpc(
      'consume_ai_quota',
      { p_user_id: userId, p_daily_limit: DAILY_AI_LIMIT }
    )
    if (quotaErr) {
      console.error('[generate-insights] quota check failed')
      return new Response(
        JSON.stringify({ error: 'Service temporarily unavailable' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }
    if (!quota?.allowed) {
      return new Response(
        JSON.stringify({ error: 'Daily AI insight limit reached. Please try again tomorrow.' }),
        { status: 429, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const currencyCode = sanitizeCurrencyCode(profile?.currency_code)

    const { data: config } = await supabaseAdmin
      .from('app_config')
      .select('gemini_model')
      .eq('id', true)
      .maybeSingle()

    const model = resolveActiveModel(config?.gemini_model)

    // Branch A: Ask Artha concise commentary
    if (body.mode === 'ask_artha') {
      const question = typeof body.question === 'string' ? body.question.slice(0, 220).trim() : ''
      const deterministicAnswer = typeof body.deterministicAnswer === 'string'
        ? body.deterministicAnswer.slice(0, 500).trim()
        : ''
      const metrics = typeof body.metrics === 'object' && body.metrics !== null && !Array.isArray(body.metrics)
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
        `(2) Stay strictly grounded in the provided verified figures (${currencyCode}) with one brief practical observation. ` +
        `(3) Never give stock, crypto, tax, or legal advice, and never write generic theory. ` +
        `(4) If off-topic or unrelated to personal finance/budgets/expenses, reply ONLY with: ${GUARDRAIL_WARNING}`

      const input =
        `User currency: ${currencyCode}\n` +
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

    // Branch B: Monthly single insight card tip (aggregate numbers ONLY)
    const topCategoryName = typeof body.topCategoryName === 'string' ? body.topCategoryName.slice(0, 50) : 'General'
    const healthScore = typeof body.healthScore === 'number' && Number.isFinite(body.healthScore)
      ? Math.max(0, Math.min(100, Math.round(body.healthScore)))
      : 75
    const overBudgetCategories = typeof body.overBudgetCategories === 'number' && Number.isFinite(body.overBudgetCategories)
      ? Math.max(0, Math.round(body.overBudgetCategories))
      : 0
    const highestSpendDay = typeof body.highestSpendDay === 'string' ? body.highestSpendDay.slice(0, 30) : 'None'
    const totalSpend = typeof body.totalSpend === 'number' && Number.isFinite(body.totalSpend) && body.totalSpend >= 0
      ? body.totalSpend
      : null

    let inputPrompt = `Analyze the aggregated monthly stats and provide ONE concise actionable tip:\n`
    inputPrompt += `Currency: ${currencyCode}\n`
    inputPrompt += `Top spend: ${topCategoryName}\n`
    inputPrompt += `Health score: ${healthScore}/100\n`
    inputPrompt += `Over budget: ${overBudgetCategories > 0 ? 'yes' : 'none'}\n`
    inputPrompt += `High spend day: ${highestSpendDay}\n`
    if (totalSpend !== null) {
      inputPrompt += `Monthly spend: ${currencyCode} ${totalSpend.toFixed(0)}\n`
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
        JSON.stringify({ error: 'Unable to generate insight right now.' }),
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
  } catch {
    console.error('[generate-insights] unhandled failure')
    return new Response(
      JSON.stringify({ error: 'Service temporarily unavailable' }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})
