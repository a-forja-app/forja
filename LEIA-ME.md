# Forja: como colocar o app no ar

O app é um **PWA**: as pessoas abrem um link e instalam direto do navegador, com ícone na tela inicial e em tela cheia. Não precisa de loja de apps.

Você vai usar dois serviços gratuitos:
- **Supabase**: guarda as contas, o progresso e as fotos.
- **Netlify**: hospeda o app e dá o link para compartilhar.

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

## Passo 2: ligar o app ao banco

Abra o arquivo `config.js` num editor de texto (Bloco de Notas, TextEdit) e cole os dois valores entre as aspas:

```js
window.FORJA_CONFIG = {
  supabaseUrl: 'https://abcdxyz.supabase.co',
  supabaseAnonKey: 'eyJ...'
};
```

A chave "anon public" pode ficar no app. Quem protege os dados são as regras criadas pelo `schema.sql`: cada pessoa só altera o próprio progresso. **Nunca** coloque aqui a chave `service_role`.

## Passo 3: publicar (Netlify)

1. Entre em **app.netlify.com** e crie uma conta.
2. Vá em **Add new site → Deploy manually** e **arraste a pasta `forja-app` inteira** para a área indicada.
3. Em segundos o site estará no ar, com um endereço tipo `https://nome-aleatorio.netlify.app`.
4. Em **Site configuration → Change site name**, troque para algo como `forja-treino`. O link vira `https://forja-treino.netlify.app`.
5. No Supabase, vá em **Authentication → URL Configuration** e coloque esse link em **Site URL**.

Para atualizar o app no futuro, arraste a pasta de novo em **Deploys**.

## Passo 4: instalar e convidar

- **Android (Chrome):** abra o link. Aparece o aviso "Instalar"; se não aparecer, use o menu ⋮ e depois **Instalar app**.
- **iPhone (Safari):** abra o link, toque em **Compartilhar** e depois em **Adicionar à Tela de Início**.
- **Convidar amigos:** no app, vá em **Perfil → Grupo → Criar grupo → Convidar amigos**. Quem abre o convite cria a conta e já cai no seu grupo, com ranking e feed só da turma.

---

## Bom saber

- **Sem configurar o Supabase**, o app ainda funciona, mas em modo local: salva só no aparelho e não tem ranking.
- **Projeto gratuito do Supabase pausa** depois de 7 dias sem nenhum acesso. Basta reativar no painel. Com gente usando, isso não acontece.
- **Privacidade:**
  - O progresso detalhado (pesos, refeições, cargas) é privado.
  - O que aparece no ranking (apelido, personagem, nível, XP, feed e fotos dos check-ins) pode ser lido por qualquer pessoa com conta no app.
  - Os grupos filtram o que cada um vê na tela, mas não são uma trava de segurança.
  - As fotos ficam acessíveis a quem tiver o link delas.
- **Esqueci a senha:** ainda não existe no app. Por enquanto, dá para redefinir pelo painel do Supabase, em **Authentication → Users**.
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
