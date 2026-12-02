# Forja: como colocar o app no ar

O app é um **PWA**: as pessoas abrem um link e instalam direto do navegador, com ícone na tela inicial e em tela cheia. Não precisa de loja de apps.

Você vai usar dois serviços gratuitos:
- **Supabase**: guarda as contas, o progresso e as fotos.
- **GitHub Pages**: hospeda o app e dá o link para compartilhar.

Tempo estimado: uns 20 minutos.

---

## Passo 1: criar o banco de dados (Supabase)

1. Entre em **supabase.com**, crie uma conta e clique em **New project**.
   - Nome: `forja`. Crie uma senha do banco e guarde-a.
   - Região: **South America (São Paulo)**.
2. Quando o projeto terminar de criar, abra **SQL Editor** no menu da esquerda e clique em **New query**.
3. Abra o arquivo `supabase/schema.sql` desta pasta, copie tudo, cole no editor e clique em **Run**. A mensagem deve ser "Success".
4. Vá em **Authentication → Sign In / Providers → Email** e **desligue "Confirm email"**. Depois salve.
   - Isso é recomendado. O envio de e-mails do plano gratuito permite pouquíssimas mensagens por hora, e cadastros novos travariam esperando a confirmação.
5. Vá em **Project Settings → API** (ou **Data API / API Keys**) e copie:
   - **Project URL**, algo como `https://abcdxyz.supabase.co`
   - A chave **anon public**, um texto longo começando com `eyJ…`

## Passo 1b: recursos do piloto

Depois do `schema.sql`, rode também o `supabase/pilot.sql` (mesmo jeito: SQL Editor → + → Create a new snippet → Run). Ele cria o registro de uso, o feedback, o painel de métricas e a exclusão de conta. Depois rode o `supabase/groups.sql` (grupos múltiplos e privacidade por grupo). Para ver o painel, adicione seu usuário como administrador:

```sql
insert into public.admins (user_id) select id from auth.users where email = 'SEU-EMAIL-AQUI' on conflict do nothing;
```

## Passo 1c: lembretes no celular

1. No Supabase, em **Database → Extensions**, ative **pg_cron** e **pg_net**.
2. Em **Edge Functions → Deploy a new function → Via Editor**, crie a função **forja-lembretes** colando o arquivo `supabase/functions/forja-lembretes/index.ts`. Depois, nas configurações dela, desligue a verificação de JWT.
3. Rode o `supabase/reminders.sql` no SQL Editor.

## Passo 2: ligar o app ao banco

Abra o arquivo `config.js` num editor de texto (Bloco de Notas, TextEdit) e cole os dois valores entre as aspas:

```js
window.FORJA_CONFIG = {
  supabaseUrl: 'https://abcdxyz.supabase.co',
  supabaseAnonKey: 'eyJ...'
};
```

A chave "anon public" pode ficar no app. Quem protege os dados são as regras criadas pelo `schema.sql`: cada pessoa só altera o próprio progresso. **Nunca** coloque aqui a chave `service_role`.

## Passo 3: publicar (GitHub Pages)

O app fica no repositório **a-forja-app/forja** e é publicado pelo GitHub Pages, gratuito e sem créditos.
- Endereço: **https://a-forja-app.github.io/forja/**
- Configuração: no repositório, **Settings → Pages → Deploy from a branch → main / (root)**.
- Atualizar: qualquer mudança enviada para a branch `main` entra no ar em 1 a 2 minutos.
- No Supabase, **Authentication → URL Configuration → Site URL** deve ser o endereço acima.

## Passo 4: instalar e convidar

- **Android (Chrome):** abra o link. Aparece o aviso "Instalar"; se não aparecer, use o menu ⋮ e depois **Instalar app**.
- **iPhone (Safari):** abra o link, toque em **Compartilhar** e depois em **Adicionar à Tela de Início**.
- **Convidar amigos:** no app, vá em **Perfil → Grupos → dê um nome → Criar grupo → Convidar**. Quem abre o convite cria a conta e já cai no seu grupo, com ranking e feed só da turma.

---

## Bom saber

- **Sem configurar o Supabase**, o app ainda funciona, mas em modo local: salva só no aparelho e não tem ranking.
- **Projeto gratuito do Supabase pausa** depois de 7 dias sem nenhum acesso. Basta reativar no painel. Com gente usando, isso não acontece.
- **Privacidade:**
  - O progresso detalhado (pesos, refeições, cargas) é privado.
  - Não existe placar geral. Apelido, personagem, nível, XP, feed e fotos dos check-ins só podem ser lidos por quem está em algum grupo com a pessoa (a regra fica no banco, via `supabase/groups.sql`).
  - Cada pessoa pode estar em até 5 grupos.
  - As fotos ficam num depósito privado e abrem por links temporários (1 hora).
  - Cada um pode apagar a foto ou o check-in no próprio post do feed.
- **Esqueci a senha:** o app envia o link por e-mail. O envio de e-mails padrão do Supabase só entrega para membros do projeto; para chegar aos jogadores, configure um SMTP próprio em **Authentication → Emails → SMTP Settings** (por exemplo, Brevo, gratuito).
- **Lojas de apps (Google Play / App Store):** é possível empacotar este mesmo app depois, com Capacitor ou PWABuilder. Custa US$ 25 (Google, uma vez) e US$ 99 por ano (Apple).

## Arquivos

| Arquivo | Para que serve |
|---|---|
| `index.html` | O app inteiro |
| `config.js` | Onde você cola as chaves do Supabase |
| `supabase.js` | Biblioteca do Supabase (versão 2.45.4), incluída para funcionar offline |
| `sw.js` | Faz o app abrir sem internet |
| `manifest.webmanifest` e `icons/` | Nome, cores e ícones para instalar |
| `supabase/schema.sql` | Tabelas e regras de segurança do banco |
