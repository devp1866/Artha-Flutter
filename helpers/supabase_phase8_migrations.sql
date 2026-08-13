-- Phase 8 Migrations: Subscriptions, Tags, and Expense Tags

-- 1. Subscriptions Table
CREATE TABLE IF NOT EXISTS public.subscriptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    amount DOUBLE PRECISION NOT NULL,
    category_id TEXT NOT NULL,
    billing_cycle TEXT NOT NULL CHECK (billing_cycle IN ('weekly', 'monthly', 'yearly')),
    next_renewal_date DATE NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- RLS for subscriptions
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own subscriptions"
ON public.subscriptions FOR SELECT
USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own subscriptions"
ON public.subscriptions FOR INSERT
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own subscriptions"
ON public.subscriptions FOR UPDATE
USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own subscriptions"
ON public.subscriptions FOR DELETE
USING (auth.uid() = user_id);


-- 2. Tags Table
CREATE TABLE IF NOT EXISTS public.tags (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    color TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
    UNIQUE(user_id, name) -- Prevent duplicate tag names per user
);

-- RLS for tags
ALTER TABLE public.tags ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own tags"
ON public.tags FOR SELECT
USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own tags"
ON public.tags FOR INSERT
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own tags"
ON public.tags FOR UPDATE
USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own tags"
ON public.tags FOR DELETE
USING (auth.uid() = user_id);


-- 3. Expense Tags (Junction Table)
CREATE TABLE IF NOT EXISTS public.expense_tags (
    expense_id UUID NOT NULL REFERENCES public.expenses(id) ON DELETE CASCADE,
    tag_id UUID NOT NULL REFERENCES public.tags(id) ON DELETE CASCADE,
    PRIMARY KEY (expense_id, tag_id)
);

-- RLS for expense_tags
ALTER TABLE public.expense_tags ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own expense tags"
ON public.expense_tags FOR SELECT
USING (
    EXISTS (
        SELECT 1 FROM public.expenses
        WHERE expenses.id = expense_tags.expense_id
        AND expenses.user_id = auth.uid()
    )
);

CREATE POLICY "Users can insert their own expense tags"
ON public.expense_tags FOR INSERT
WITH CHECK (
    EXISTS (
        SELECT 1 FROM public.expenses
        WHERE expenses.id = expense_tags.expense_id
        AND expenses.user_id = auth.uid()
    )
);

CREATE POLICY "Users can delete their own expense tags"
ON public.expense_tags FOR DELETE
USING (
    EXISTS (
        SELECT 1 FROM public.expenses
        WHERE expenses.id = expense_tags.expense_id
        AND expenses.user_id = auth.uid()
    )
);
