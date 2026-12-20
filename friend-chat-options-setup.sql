-- HOLA PEOPLE: Private chat options (Block, Report, Clear Chat)
-- Run once in the connected Supabase project: Dashboard > SQL Editor.

create table if not exists public.friend_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint friend_blocks_distinct_users check (blocker_id <> blocked_id)
);

create table if not exists public.friend_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reported_id uuid not null references auth.users(id) on delete cascade,
  conversation_id uuid references public.friend_conversations(id) on delete set null,
  reason text not null,
  created_at timestamptz not null default now(),
  constraint friend_reports_distinct_users check (reporter_id <> reported_id)
);

alter table public.friend_blocks enable row level security;
alter table public.friend_reports enable row level security;

drop policy if exists "Users can read their own blocks" on public.friend_blocks;
create policy "Users can read their own blocks" on public.friend_blocks
  for select to authenticated using (blocker_id = auth.uid());

drop policy if exists "Users can block from their own account" on public.friend_blocks;
create policy "Users can block from their own account" on public.friend_blocks
  for insert to authenticated with check (blocker_id = auth.uid());

drop policy if exists "Users can update their own blocks" on public.friend_blocks;
create policy "Users can update their own blocks" on public.friend_blocks
  for update to authenticated using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

drop policy if exists "Users can submit reports" on public.friend_reports;
create policy "Users can submit reports" on public.friend_reports
  for insert to authenticated with check (reporter_id = auth.uid());

drop policy if exists "Users can read their submitted reports" on public.friend_reports;
create policy "Users can read their submitted reports" on public.friend_reports
  for select to authenticated using (reporter_id = auth.uid());

-- Clear Chat deletes messages for both participants in the selected conversation.
drop policy if exists "Conversation participants can clear messages" on public.friend_messages;
create policy "Conversation participants can clear messages" on public.friend_messages
  for delete to authenticated using (
    exists (
      select 1 from public.friend_conversations c
      where c.id = friend_messages.conversation_id
        and (c.user_a = auth.uid() or c.user_b = auth.uid())
    )
  );
