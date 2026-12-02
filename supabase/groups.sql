-- Forja: vários grupos por pessoa e privacidade por grupo.
-- Rode DEPOIS do schema.sql e do pilot.sql. SQL Editor > + > Create a new snippet > cole tudo > Run. Pode rodar de novo sem problema.
-- Depois disto, cada pessoa só vê nome, ranking, check-ins e fotos de quem está em algum grupo com ela.

-- 1) Membros de cada grupo (uma pessoa pode estar em vários)
create table if not exists public.group_members (
  grp text not null check (grp ~ '^[A-Z0-9]{4,8}$'),
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (grp, user_id)
);
create index if not exists group_members_user_idx on public.group_members (user_id);
alter table public.group_members enable row level security;

-- 2) Nome de cada grupo
create table if not exists public.groups (
  code text primary key check (code ~ '^[A-Z0-9]{4,8}$'),
  name text not null default '' check (char_length(name) <= 30),
  created_by uuid default auth.uid() references auth.users on delete set null,
  created_at timestamptz not null default now()
);
alter table public.groups enable row level security;

-- Grupos da pessoa logada (função auxiliar, evita regra que consulta a si mesma)
create or replace function public.my_groups() returns setof text
language sql stable security definer set search_path = public as $$
  select grp from public.group_members where user_id = auth.uid();
$$;
revoke all on function public.my_groups() from public, anon;
grant execute on function public.my_groups() to authenticated;

-- Regras dos membros
drop policy if exists "membros: colegas de grupo veem" on public.group_members;
drop policy if exists "membros: entra no grupo" on public.group_members;
drop policy if exists "membros: sai do grupo" on public.group_members;
create policy "membros: colegas de grupo veem" on public.group_members for select to authenticated
  using (user_id = auth.uid() or grp in (select public.my_groups()) or public.is_admin());
create policy "membros: entra no grupo" on public.group_members for insert to authenticated with check (user_id = auth.uid());
create policy "membros: sai do grupo" on public.group_members for delete to authenticated using (user_id = auth.uid());
grant select, insert, delete on table public.group_members to authenticated;

-- Regras dos nomes de grupo
drop policy if exists "grupos: membros leem" on public.groups;
drop policy if exists "grupos: cria" on public.groups;
drop policy if exists "grupos: criador renomeia" on public.groups;
create policy "grupos: membros leem" on public.groups for select to authenticated
  using (code in (select public.my_groups()) or created_by = auth.uid() or public.is_admin());
create policy "grupos: cria" on public.groups for insert to authenticated with check (created_by = auth.uid());
create policy "grupos: criador renomeia" on public.groups for update to authenticated using (created_by = auth.uid()) with check (created_by = auth.uid());
grant select, insert, update on table public.groups to authenticated;

-- 3) Fichas públicas (ranking e feed): só a própria e as de colegas de grupo (e o administrador do piloto)
drop policy if exists "player: contas leem" on public.players;
drop policy if exists "player: colegas de grupo leem" on public.players;
create policy "player: colegas de grupo leem" on public.players for select to authenticated
  using (user_id = auth.uid() or public.is_admin()
         or exists (select 1 from public.group_members gm where gm.user_id = players.user_id and gm.grp in (select public.my_groups())));

-- 4) Migrar quem já estava num grupo
insert into public.group_members (grp, user_id)
  select grp, user_id from public.players where grp ~ '^[A-Z0-9]{4,8}$'
  on conflict do nothing;
insert into public.groups (code, created_by)
  select distinct grp, null::uuid from public.players where grp ~ '^[A-Z0-9]{4,8}$'
  on conflict do nothing;

-- 5) Fotos privadas: o depósito deixa de ser público; cada foto só abre para o dono e colegas de grupo (link temporário)
update storage.buckets set public = false where id = 'checkins';
drop policy if exists "foto: colegas de grupo veem" on storage.objects;
create policy "foto: colegas de grupo veem" on storage.objects for select to authenticated
  using (bucket_id = 'checkins' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.group_members gm
               where gm.user_id::text = (storage.foldername(name))[1] and gm.grp in (select public.my_groups()))));
