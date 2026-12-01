-- Forja: recursos do piloto (registro de uso, feedback, painel de métricas e exclusão de conta).
-- Rode DEPOIS do schema.sql. Cole em SQL Editor > + > Create a new snippet > Run. Pode rodar de novo sem problema.

-- 1) Registro de uso: o app grava eventos (abriu, água, treino, refeição...). Ninguém lê, exceto administradores.
create table if not exists public.events (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  type text not null check (char_length(type) between 1 and 40),
  props jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists events_created_idx on public.events (created_at);
create index if not exists events_user_idx on public.events (user_id, created_at);
alter table public.events enable row level security;

-- 2) Feedback, pesquisa semanal e interesse no Forja Pro
create table if not exists public.feedback (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  kind text not null check (kind in ('feedback','survey','pro')),
  answer text check (char_length(answer) <= 60),
  message text check (char_length(message) <= 2000),
  created_at timestamptz not null default now()
);
create index if not exists feedback_created_idx on public.feedback (created_at desc);
alter table public.feedback enable row level security;

-- 3) Administradores (quem vê o painel do piloto)
create table if not exists public.admins (
  user_id uuid primary key references auth.users on delete cascade
);
alter table public.admins enable row level security;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- Regras de acesso
drop policy if exists "eventos: cada um grava os seus" on public.events;
drop policy if exists "eventos: admins leem" on public.events;
create policy "eventos: cada um grava os seus" on public.events for insert to authenticated with check (auth.uid() = user_id);
create policy "eventos: admins leem" on public.events for select to authenticated using (public.is_admin());

drop policy if exists "feedback: cada um envia o seu" on public.feedback;
drop policy if exists "feedback: admins leem" on public.feedback;
create policy "feedback: cada um envia o seu" on public.feedback for insert to authenticated with check (auth.uid() = user_id);
create policy "feedback: admins leem" on public.feedback for select to authenticated using (public.is_admin());

drop policy if exists "admins: cada um vê se é admin" on public.admins;
create policy "admins: cada um vê se é admin" on public.admins for select to authenticated using (auth.uid() = user_id);

grant usage on schema public to authenticated;
grant insert, select on table public.events to authenticated;
grant insert, select on table public.feedback to authenticated;
grant select on table public.admins to authenticated;

-- 4) Métricas agregadas para o painel (só administradores recebem dados)
create or replace function public.pilot_activity(since date default (current_date - 120))
returns table (user_id uuid, day date, counts jsonb)
language sql stable security definer set search_path = public as $$
  select e.user_id, e.d, jsonb_object_agg(e.type, e.n)
  from (
    select ev.user_id, (ev.created_at at time zone 'America/Sao_Paulo')::date as d, ev.type, count(*)::int as n
    from public.events ev
    where ev.created_at >= since and ev.type <> 'day_closed' and public.is_admin()
    group by 1, 2, 3
  ) e
  group by 1, 2
  order by 2, 1;
$$;

create or replace function public.pilot_days(since date default (current_date - 120))
returns table (user_id uuid, props jsonb)
language sql stable security definer set search_path = public as $$
  select ev.user_id, ev.props
  from public.events ev
  where ev.type = 'day_closed' and ev.created_at >= since and public.is_admin()
  order by ev.created_at;
$$;

-- 5) Excluir a própria conta (apaga login, progresso, ficha pública, eventos e feedback)
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'não autenticado'; end if;
  delete from auth.users where id = auth.uid();
end;
$$;

-- 6) Fotos: permitir que cada pessoa liste as próprias fotos (para apagá-las ao excluir a conta)
drop policy if exists "foto: lista da própria pasta" on storage.objects;
create policy "foto: lista da própria pasta" on storage.objects for select to authenticated
  using (bucket_id = 'checkins' and (storage.foldername(name))[1] = auth.uid()::text);

revoke all on function public.pilot_activity(date) from public, anon;
revoke all on function public.pilot_days(date) from public, anon;
revoke all on function public.delete_my_account() from public, anon;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.pilot_activity(date) to authenticated;
grant execute on function public.pilot_days(date) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.is_admin() to authenticated;
