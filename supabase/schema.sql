-- Forja: banco de dados no Supabase.
-- Cole tudo isto em SQL Editor > New query e clique em Run. Pode rodar de novo sem problema.

-- 1) Progresso privado de cada pessoa (só o dono lê e escreve)
create table if not exists public.states (
  user_id uuid primary key references auth.users on delete cascade,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.states enable row level security;
drop policy if exists "state: dono lê" on public.states;
drop policy if exists "state: dono cria" on public.states;
drop policy if exists "state: dono altera" on public.states;
drop policy if exists "state: dono apaga" on public.states;
create policy "state: dono lê"     on public.states for select to authenticated using (auth.uid() = user_id);
create policy "state: dono cria"   on public.states for insert to authenticated with check (auth.uid() = user_id);
create policy "state: dono altera" on public.states for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "state: dono apaga"  on public.states for delete to authenticated using (auth.uid() = user_id);

-- 2) Ficha pública para ranking e feed (quem tem conta lê; cada um só altera a sua)
create table if not exists public.players (
  user_id uuid primary key references auth.users on delete cascade,
  grp text not null default '',
  data jsonb not null,
  updated_at timestamptz not null default now()
);
create index if not exists players_grp_idx on public.players (grp);
create index if not exists players_updated_idx on public.players (updated_at desc);
alter table public.players enable row level security;
drop policy if exists "player: contas leem" on public.players;
drop policy if exists "player: dono cria" on public.players;
drop policy if exists "player: dono altera" on public.players;
drop policy if exists "player: dono apaga" on public.players;
create policy "player: contas leem" on public.players for select to authenticated using (true);
create policy "player: dono cria"   on public.players for insert to authenticated with check (auth.uid() = user_id);
create policy "player: dono altera" on public.players for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "player: dono apaga"  on public.players for delete to authenticated using (auth.uid() = user_id);

-- Permissões de acesso pela API (projetos novos do Supabase podem criar tabelas sem elas)
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on table public.states  to authenticated;
grant select, insert, update, delete on table public.players to authenticated;

-- 3) Fotos dos check-ins (até 2 MB, só imagem; cada pessoa grava só na própria pasta)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('checkins', 'checkins', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 2097152, allowed_mime_types = array['image/jpeg','image/png','image/webp'];
drop policy if exists "foto: envia na própria pasta" on storage.objects;
drop policy if exists "foto: apaga da própria pasta" on storage.objects;
create policy "foto: envia na própria pasta" on storage.objects for insert to authenticated
  with check (bucket_id = 'checkins' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "foto: apaga da própria pasta" on storage.objects for delete to authenticated
  using (bucket_id = 'checkins' and (storage.foldername(name))[1] = auth.uid()::text);
