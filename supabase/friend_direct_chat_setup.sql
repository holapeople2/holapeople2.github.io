-- HOLA PEOPLE: persistent Messenger-style direct chats between accepted friends
-- Run once in Supabase Dashboard > SQL Editor.

create table if not exists public.friend_conversations (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null references auth.users(id) on delete cascade,
  user_b uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint friend_conversations_distinct_users check (user_a <> user_b),
  constraint friend_conversations_ordered_pair check (user_a < user_b),
  constraint friend_conversations_unique_pair unique (user_a, user_b)
);

create table if not exists public.friend_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.friend_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now()
);

create index if not exists friend_messages_conversation_created_idx
  on public.friend_messages(conversation_id, created_at);

alter table public.friend_conversations enable row level security;
alter table public.friend_messages enable row level security;

drop policy if exists "Accepted friends can view direct conversations" on public.friend_conversations;
create policy "Accepted friends can view direct conversations"
on public.friend_conversations for select to authenticated
using (
  auth.uid() in (user_a, user_b)
  and exists (
    select 1 from public.friend_requests fr
    where fr.status = 'accepted'
      and ((fr.sender_id = user_a and fr.recipient_id = user_b)
        or (fr.sender_id = user_b and fr.recipient_id = user_a))
  )
);

drop policy if exists "Accepted friends can create direct conversations" on public.friend_conversations;
create policy "Accepted friends can create direct conversations"
on public.friend_conversations for insert to authenticated
with check (
  auth.uid() in (user_a, user_b)
  and exists (
    select 1 from public.friend_requests fr
    where fr.status = 'accepted'
      and ((fr.sender_id = user_a and fr.recipient_id = user_b)
        or (fr.sender_id = user_b and fr.recipient_id = user_a))
  )
);

drop policy if exists "Accepted friends can read direct messages" on public.friend_messages;
create policy "Accepted friends can read direct messages"
on public.friend_messages for select to authenticated
using (
  exists (
    select 1 from public.friend_conversations fc
    join public.friend_requests fr
      on fr.status = 'accepted'
     and ((fr.sender_id = fc.user_a and fr.recipient_id = fc.user_b)
       or (fr.sender_id = fc.user_b and fr.recipient_id = fc.user_a))
    where fc.id = conversation_id and auth.uid() in (fc.user_a, fc.user_b)
  )
);

drop policy if exists "Accepted friends can send direct messages" on public.friend_messages;
create policy "Accepted friends can send direct messages"
on public.friend_messages for insert to authenticated
with check (
  sender_id = auth.uid()
  and exists (
    select 1 from public.friend_conversations fc
    join public.friend_requests fr
      on fr.status = 'accepted'
     and ((fr.sender_id = fc.user_a and fr.recipient_id = fc.user_b)
       or (fr.sender_id = fc.user_b and fr.recipient_id = fc.user_a))
    where fc.id = conversation_id and auth.uid() in (fc.user_a, fc.user_b)
  )
);

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'friend_messages'
  ) then
    alter publication supabase_realtime add table public.friend_messages;
  end if;
end $$;

-- Permit the original sender to resend a previously declined request.
drop policy if exists "Senders can resend declined requests" on public.friend_requests;
create policy "Senders can resend declined requests"
on public.friend_requests for update to authenticated
using (auth.uid() = sender_id and status = 'declined')
with check (auth.uid() = sender_id and status = 'pending');
