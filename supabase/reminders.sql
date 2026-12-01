-- Forja: lembretes no celular. Rode DEPOIS do schema.sql e do pilot.sql, e DEPOIS de criar a Edge Function "forja-lembretes".
-- SQL Editor > + > Create a new snippet > cole tudo > Run. Pode rodar de novo sem problema.

-- 1) Inscrições de notificação (uma por aparelho)
create table if not exists public.push_subs (
  endpoint text primary key,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  p256dh text not null,
  auth text not null,
  tz text not null default 'America/Sao_Paulo',
  prefs jsonb not null default '{"agua":true,"treino":true,"noite":true,"saudade":true}'::jsonb,
  sent jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists push_subs_user_idx on public.push_subs (user_id);
alter table public.push_subs enable row level security;
drop policy if exists "push: dono lê" on public.push_subs;
drop policy if exists "push: dono cria" on public.push_subs;
drop policy if exists "push: dono altera" on public.push_subs;
drop policy if exists "push: dono apaga" on public.push_subs;
create policy "push: dono lê"     on public.push_subs for select to authenticated using (auth.uid() = user_id);
create policy "push: dono cria"   on public.push_subs for insert to authenticated with check (auth.uid() = user_id);
create policy "push: dono altera" on public.push_subs for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "push: dono apaga"  on public.push_subs for delete to authenticated using (auth.uid() = user_id);
grant select, insert, update, delete on table public.push_subs to authenticated;

-- 2) Configuração pública (chave pública das notificações, lida pelo app)
create table if not exists public.app_public (key text primary key, value text not null);
alter table public.app_public enable row level security;
drop policy if exists "config pública: todos leem" on public.app_public;
create policy "config pública: todos leem" on public.app_public for select to anon, authenticated using (true);
grant select on table public.app_public to anon, authenticated;

-- 3) Configuração privada (chaves VAPID e segredo do agendamento). Só o servidor lê.
create table if not exists public.push_config (
  id int primary key default 1 check (id = 1),
  vapid_public text,
  vapid_private_jwk jsonb,
  cron_secret text not null default replace(gen_random_uuid()::text, '-', '')
);
alter table public.push_config enable row level security;   -- sem regras: ninguém do app lê
revoke all on table public.push_config from anon, authenticated;
insert into public.push_config (id) values (1) on conflict (id) do nothing;

-- O servidor (Edge Function) usa a chave de serviço: garantir acesso às tabelas que ele lê/escreve
grant select, insert, update, delete on table public.push_config, public.app_public, public.push_subs to service_role;
grant select on table public.states to service_role;

-- 4) Agendamento: chamar a função a cada 15 minutos
create extension if not exists pg_cron;
create extension if not exists pg_net;
select cron.unschedule(jobid) from cron.job where jobname = 'forja-lembretes';
select cron.schedule(
  'forja-lembretes',
  '*/15 * * * *',
  $job$
  select net.http_post(
    url := 'https://nhtwsmnbjeklxuhawgmn.supabase.co/functions/v1/forja-lembretes',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', (select cron_secret from public.push_config where id = 1)),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $job$
);

-- 5) Primeira chamada agora: cria as chaves das notificações sem esperar 15 minutos
select net.http_post(
  url := 'https://nhtwsmnbjeklxuhawgmn.supabase.co/functions/v1/forja-lembretes',
  headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', (select cron_secret from public.push_config where id = 1)),
  body := '{"action":"setup"}'::jsonb
);
