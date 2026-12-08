# Forja — notas para quem for mexer no projeto

App de treino gamificado (PWA) em português. Site estático publicado pelo GitHub Pages em
https://a-forja-app.github.io/forja/ a partir da branch `main` (raiz). Backend: Supabase.

## Arquivos
- `index.html`: o app inteiro (HTML, CSS e JS num arquivo só). Sem build.
- `config.js`: URL e chave publishable do Supabase (são públicas por natureza).
- `supabase.js`: supabase-js 2.45.4 (UMD) incluído localmente.
- `sw.js`: service worker (rede primeiro, cópia em cache como reserva). Aumente `VERSION` ao trocar ícones ou arquivos do shell.
- `supabase/schema.sql`: tabelas `states` (progresso privado) e `players` (ficha pública), regras RLS, grants e bucket `checkins` para fotos.
- `supabase/pilot.sql`: piloto — `events` (registro de uso via `track()`), `feedback` (sugestões, pesquisa semanal, interesse no Pro), `admins`,
  funções `pilot_activity`/`pilot_days` (métricas só para admins) e `delete_my_account`. Rode depois do schema.sql.
- `supabase/groups.sql`: `group_members` (vários grupos por pessoa), `groups` (nome), `my_groups()`; `players` só legível por colegas de grupo
  (e admins); bucket `checkins` privado (fotos via `createSignedUrls`). Rode depois do pilot.sql.

## Navegação e visual
- 5 abas embaixo: `hoje` (resumo: personagem, nível, água com +ml, `#sumTreino`, `#sumFood`, missões), `treino` (registro + Músculos),
  `comida` (alimentação), `rank`, `evo`. O Perfil (`tab='perfil'`) abre pelo avatar `#meBtn` no canto superior direito (`drawMe(G)`).
- Troque de aba com `goTab(t)`; qualquer elemento com `data-go="treino"` etc. leva à aba. `renderSummary(c)` monta os resumos da aba Hoje.
- Tema: `data-theme` no `<html>` ('light' | 'dark'; sem atributo = automático), salvo em `localStorage` `forja_theme`; `applyTheme(v)`,
  seletor `#themeSeg` em Perfil → Aparência. Script no `<head>` aplica antes de desenhar. Cores sempre por variáveis (`--bg`, `--surface`,
  `--surface2`, `--line`, `--ink`, `--muted`, `--accent`...), definidas para os dois temas. Fonte Inter; Archivo (`--brand`) só no logo.

## Recompensa na hora
- `reward(pv)` (chamado no fim de `live()`) compara com a chamada anterior (`rw`): se `preview().xp` subiu logo depois de um toque/digitação
  (`lastAct` < 4 s), mostra `floatXP` (+N XP e barrinha do nível) perto do toque; músculos com mais XP pulsam (`pulseUntil`, `.grow`);
  missão nova cumprida → `celebrateMission` (vibração curta; as 3 → confete). Respeita `prefers-reduced-motion` (`RM()`).
- Avisos (`#toasts`) ficam fixos acima da barra de abas, fora do palco.
- `rollover` grava `P.recap` (XP, missões, músculos que subiram, PRs, streak, níveis) e `afterRoll(ev)` abre a janela "Resumo de ontem"
  uma vez por aparelho (`localStorage` `forja_recap_<uid>`); sem resumo, cai no toast antigo.

## Streak e escudos
- O dia conta se `dayCountsHow(c,g)` devolve 'train' (treino), 'rest' (descanso marcado, até 2 seguidos via `game.restRun`) ou 'care'
  (meta de água + 2 refeições). Regra aplicada em `processDay`, então vale também para os dias sem abrir o app (`rollover`).
- `game.shields` (0–2): +1 a cada 7 dias de streak; dia que não conta gasta 1 e o streak não zera. Saves antigos: 0 (`migrate`).
- No topo: escudos ao lado do streak (`#shields`) e dica `#streakHint` enquanto o dia ainda não conta. O HUD mostra o streak salvo
  (não o projetado) até o dia contar.
- Lembrete "Seu streak de N dias acaba hoje" (slot `streak`, 19h–23h, streak ≥ 3, dia sem contar) na Edge Function; com escudo,
  a mensagem avisa que vai gastar um. Mudou a função → publicar de novo (`supabase functions deploy forja-lembretes --no-verify-jwt`).

## Grupos e feed
- Sem placar geral. A lista oficial de grupos é `group_members` (`myGroups` no cliente; `P.groups` é só cópia). `rankGroup` = grupo aberto no ranking.
  `players.grp` guarda o primeiro grupo só para o painel do piloto. `P.group` (versão antiga, um grupo) é migrado em `loadGroups()`.
- Fotos: use `photoUrl(path)` depois de `signPhotos(paths)` (cache `photoSrc`). Nunca volte a usar a URL pública.
- Apagar: o dono apaga foto/check-in no feed; `P.feedDel`/`P.photoDel` são marcas de exclusão respeitadas em `mergeStates` (não remova).

## Músculos
- 14 grupos (`MUSC`, chaves em `MK`); `game.mass/peak/since` por músculo e `game.mxp` (XP por músculo, nível via `mlevel`).
  Saves antigos com 4 regiões (`arms/torso/legs/core`) são convertidos por `migrateMuscles()`; `sanitizeMass()` aceita os dois formatos
  (fichas públicas antigas de outros jogadores).
- Treinos salvos: `P.routines=[{id,nome,ex:[nomes],upd}]` (cartão "Meus treinos" no topo da aba Treinos; editor `#rtModal`, `openRoutine`/`saveRoutine`,
  `applyRoutine` preenche com `lastLift`). Exclusões em `P.routineDel`; `mergeStates` junta por id e vence o `upd` maior. `TPL` aparece como sugestão.
- Só conta XP o exercício com ✓: `exDone(e)` = `exValid(e)` e `e.done!==false` (linhas antigas sem `done` contam). Novas linhas entram com `done:false`;
  `−/+` muda 2,5 kg (ou 1 repetição nos de peso do corpo); "Fiz tudo igual" (`#exAll`) marca todas.
- Biblioteca `EXLIB` (~135 exercícios, "Nome|principais|secundários|bw"); `exValid()` aceita peso do corpo só com repetições.
- `charSVG(m,v,lk,{view:'f'|'b',sel,pulse})` desenha frente/costas; áreas tocáveis `.mhit[data-m]` abrem a janela do músculo.
- Números no desenho (`.mbadge`) e nos botões são a localização fixa de cada músculo (`MNUM`, 1–14, ordem de `MUSC`), não o nível; o nível aparece como "nv N".
- Personagens: `look.sp` = 'humano' | chave de `SPECIES` (tigre, touro, tubarao, jacare = masculinos; gato, coelho, gaviao = femininos,
  campo `g` força `look.base`; desenho próprio, sem copiar séries). `look.skin` vira índice da pelagem (`furs`: c/l/m/p1/p2/pat).
- TODOS os personagens usam o corpo da arte do tigre (`charSVG` chama `tgChar`; o código antigo de desenho ficou num `if(false)` só como referência):
  `TIGER_T` (frente magra), `TIGER_M` (frente forte), `TIGER_TB`/`TIGER_B` (costas magra/forte, mesmos pontos). `tgMorph()` faz cada músculo crescer sozinho
  (`tgGrow`: massa 18 = magro, 85 = forte) com a grade `TGW`. Costas: interpola ponto a ponto. Frente: entorta as duas artes e mostra a forte por máscara por músculo.
- `TGX`: etiqueta de cada camada (`tg`: o pelo, c pelo claro, k linha escura, h tênis, w meia, s short), remendos das listras (`st`), máscara da cabeça (`hm`),
  cauda (`tail`/`tidx`), roupas desenhadas sobre a arte (`cl.f` no espaço da frente forte, `cl.b` no das costas forte) e a grade costas forte→magra (`bt`).
  `tgPal(lk,...)` monta as cores; `tgCols` recolore por etiqueta; `tgFem(x,y)` afina ombros/cintura e alarga quadril (feminino; também busto em `tgChar`).
- DESLIGADO por enquanto (`CLOTHES_ON=false` antes de `charSVG`): todos desenhados de short, sem acessórios, feminino com top esportivo; o editor só mostra
  cor do top (feminino), cor do short e calçado. As escolhas antigas ficam salvas no look. Blusas/calças/acessórios não encaixavam bem na arte.
- Top feminino (`top==='top'`, frente e costas): recortado do próprio corpo = silhueta do `#tgb` (encolhida 9, mais o pescoço `R.NK[0]`)
  ∩ área `keep` − zonas dos braços (`R.Z` ombros/bíceps/tríceps/antebraço, já com crescimento e `tgFem`; cabeça da arte `R.hm` na gata).
  Frente: altura pelo `peito` (topo = decote/alças, faixa 30 abaixo do peitoral), cavas até a axila, sombras das taças pelas zonas do peito.
  Costas: nadador pela zona `costas`. Só a cor (`tank`) muda; logo na faixa. Depois redesenha o contorno do ombro (`R.NK[1]`).
- Pescoço das cabeças desenhadas: `TG_NECK` (espaço da arte forte, preparado em `R.NK` e desenhado com o `path()` do morph, então segue
  crescimento e feminino). O último caminho é a área cortada do corpo (máscara `tgnk` no `#tgb`) para tirar as pontas da juba do tigre
  e deixar trapézio/ombro lisos. Calçado fixo: só tênis (`charSVG` força `shoe:'tenis'`); o editor mostra só a cor do tênis.
- Roupas (`tgChar`, bloco ROUPAS): cada peça = (forma da peça engordada) ∩ (silhueta do próprio corpo `#tgb{u}`, via filtro `sil`). Assim seguem
  músculos, espécie e feminino. `wear(k,d,cor,o,W,inner,cut,add,neck,drop,sh)`: `add` soma áreas sem pele na arte (quadril sob o short, remendo da cauda
  `R.R.tp` nas costas), `neck` = elipse da gola, `sh` = ombro liso para cabeças desenhadas, com calça a blusa é cortada abaixo do cós (y 980, só no tronco).
  Estampa do logo (chama + barra): `LOGO(x,y,escala,cor,miolo)`, cor por `emC(cor da peça)`; peito e costas das blusas, elástico do top, coxa da calça.
- `tgChar`: corpo + pescoço (`tgNeck`, no lugar da juba do tigre) + pés descalços/chinelo (`tgFeet`, desenhados POR BAIXO do corpo com a largura do tornozelo da arte; a arte é cortada em y 1600 e tênis/meia somem pela máscara `hide:'hw'`) + roupas (`TOPS`/`BOTTOMS`, seguem o crescimento)
  + acessórios + cauda da espécie (`tgTail`; tigre/gata/touro usam a cauda da arte) + cabeça (`tgHead`) + acessórios da cabeça (`tgHeadAcc`, pelas âncoras
  `a={cx,top,fy,hw,eyes,er,ears}` que cada cabeça devolve). Tigre e gata usam a cabeça da arte e `TIGER_FACE` (sad/neutral/happy); as outras cabeças
  (`tgHead`: touro, tubarão-martelo, jacaré, coelha, gaviã, humano com `hHair`) são desenhadas no mesmo estilo, com olhos `hEyes` e boca `hMouth` por humor.
  Nas costas, sem cauda da arte: a cauda do tigre sai por máscara e é refeita espelhando; `R.tp` remenda o short onde ficava a base da cauda.
- CORPO FEMININO NOVO (coelha, gata, gaviã; `charSVG` chama `tfChar` quando `lk.base==='f'`): arte própria `FEMART` (magra `T` e forte `M`,
  frente `f` e costas `b`), já convertida para o espaço da arte do tigre (`x'=80+.95x, y'=.95y` dos SVGs originais 1287x1989).
  Camadas `[cor,d,etiqueta]`: k contorno, o pelo, p top, s short, h tênis, q pompom, . fixo. `tfCols` recolore pela claridade
  (pelo pela `pal.fur`, top pela cor `tank`, short, tênis, pompom pela `pal.light`). `tfMorph`: como a frente do tigre, a magra é entortada até a
  forte (grade `tm`) e a forte até a magra (`mt`), grades de fluxo óptico (OpenCV DIS) passo 32; a forte aparece por músculo pelas zonas do tigre
  (`tgPrep(...).Z` com `tgFem`), que também dão os toques (`.mhit`) e os números. Coelha usa a cabeça e o pompom da arte; as outras tiram a
  cabeça por máscara (`o.cut`/curva acima do pescoço), o pompom vira short, e entra a cabeça da espécie (gata: cabeça da arte do tigre via
  `tgMorph` recortada; gaviã: `tgHead`) e a cauda (`tgTail`, inclui gata). O top é parte da arte (o bloco antigo de top não é usado aqui).
- `mini` (avatares): filtros usam `<feOffset/>` no lugar do desfoque (filtro vazio escondia o corpo).
- Humor: o próprio personagem usa `myMood()` (sem água nem comida hoje = triste, um pouco = neutro, água + refeições = feliz); fichas de outros usam a vitalidade (`tgMoodV`).
- Só personagens animais (`SPS` sem humano; cabelo escondido). Gênero no editor (`oBase`/`pBase`) vem antes de Personagem e filtra a lista
  (`lookControls`: espécies com `g` igual); trocar o gênero leva à primeira espécie dele. Saves com humano (`isHumanLook`): ao abrir o app vão para
  Perfil com o aviso "Escolha seu novo personagem" (`renderLookNew`), e "Pronto, é esse" só aceita animal. O desenho humano continua existindo (fichas antigas). Feminino sempre de top (só a cor muda), masculino sempre sem camisa.
- Prévia fixa (`.lookprev`, `drawPrev`) no Perfil e na criação (celular) enquanto monta o visual.
- `P.lookV<2` mostra o convite "Novos personagens" (Hoje e Perfil) até a pessoa tocar em "Pronto, é esse".
- XP do músculo aparece na hora (prévia do dia); o tamanho muda ao fechar o dia (`processDay`).

## Cardio, aulas e esportes
- `ACTS` (catálogo: cardio, aulas como Tônus/Velocity/Hot Sculpt/spinning, lutas, pilates/yoga, esportes coletivos e individuais, `outra` com nome livre),
  categorias em `ACAT`. Cada um tem `met:[leve,moderada,intensa]` (Compendium of Physical Activities 2024), `km` (registra distância) e `m` (músculos).
- Registro do dia: `P.today.acts=[{id,a,min,km,lv,nm,upd}]` (exclusões em `P.today.actDel`; `mergeToday` junta por id, vence `upd` maior).
  `P.today.liftMin` = duração da musculação (MET `LIFT_MET`). Gasto: `actKcal(a,kg)` = MET × peso × horas; corrida/esteira/caminhada/bike com
  distância usam o ritmo (`ASPD`). `choicesFromToday` devolve `acts`, `actMin`, `burn`, `cardio` (minutos que contam para a missão de cardio).
- Atividade ≥ 5 min conta (`actOk`); ≥ 20 min no total = dia treinado; dá XP aos músculos por `actWork` (proporcional ao tempo, sem limite). `t.cardio` antigo vira atividade `legacy` em `migrate`.
- Ao fechar o dia, `recordActs` grava em `P.actLog` (Evolução → cartão Atividades, `renderActEvo`).

## Alimentação
- Item de refeição: `[id, quantidade, info]`; `info` guarda nome, base (`u:'p'` porções ou `u:'g'` gramas por 100 g) e macros, para o registro
  não depender da base estar carregada. Itens antigos `[id, qtd]` são convertidos por `mealItems()`.
- Bases: `FOODS` (porções médias, inclui suplementos genéricos), `data/taco.json` (TACO, 591 alimentos, gerado de raulfdm/taco-api, MIT),
  Open Food Facts (código de barras via `/api/v2/product`, busca por nome via search.openfoodfacts.org) e `P.myFoods` (criados pelo usuário).
- Busca (`searchFoods`): ignora palavras como "de/com" (`FSTOP`), aceita plural e sinônimos (`FSYN`: empanado = milanesa, aipim = mandioca…) e
  joga itens crus da TACO para baixo. Com 3+ letras, `queueOff` busca também na Open Food Facts (0,7 s depois de digitar, cache `offCache`) e mostra
  "Produtos de marca" abaixo; ao escolher um, ele vai para `P.myFoods`. `FOODS` tem ~180 itens sem marca (inclui pratos prontos, categoria `prato`).
- Campos decimais usam `type="text" inputmode="decimal"` (vírgula funciona no iPhone).

## Lembretes (Web Push)
- `supabase/functions/forja-lembretes/index.ts`: Edge Function chamada pelo pg_cron a cada 15 min; decide (`decide()`) e envia no máximo 3 lembretes/dia
  por aparelho, no fuso de cada um. Web Push + VAPID implementados com WebCrypto (sem bibliotecas). Chaves VAPID ficam em `push_config` (só servidor);
  a pública é publicada em `app_public`. `supabase/reminders.sql` cria tabelas, agendamento e a primeira chamada. A função precisa ter a verificação de JWT desligada
  (o cron se autentica pelo cabeçalho `x-cron-secret`).
- No app: cartão Lembretes (Perfil) e convite na aba Hoje. No iPhone só funciona com o app instalado (iOS 16.4+).

## Piloto
- O painel do piloto aparece em Perfil só para quem está na tabela `admins`.
- Eventos: use `track(tipo, props)`; são enviados em lote. `day_closed` resume cada dia fechado (água, treino, refeições, XP).
- Retenção no painel usa janelas já encerradas (dia 1, dias 7–13, dias 30–36) a partir do primeiro evento de cada jogador.

## Regras importantes
- Use só caminhos relativos: o site vive em `/forja/`, não na raiz do domínio.
- Sincronização entre aparelhos: cada gravação aumenta `P.rev` e grava um `P.wid` único; antes de salvar e ao voltar para o app,
  compara com a nuvem e junta (`mergeStates`/`mergeToday`) em vez de sobrescrever. Não remova isso.
- Ao carregar da nuvem com erro, NUNCA mostre a criação de personagem (isso já fez usuário perder progresso).
- Teste mudanças no navegador (Playwright) antes de publicar; o usuário não é programador e usa o app no iPhone instalado como PWA.
