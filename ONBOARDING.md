# NavStar — Guia de entrada no projeto

> Leia este documento inteiro antes de mexer no código. Ele explica **o que é o sistema**, **como ele está montado**,
> **como rodar** e **as regras para alterar sem quebrar nada**.

---

## 1. O que é o NavStar

Plataforma da **São Tomé Expresso** para **venda e operação de passagens de lancha** nas linhas do Amazonas e Pará
(Manaus, Itacoatiara, Parintins, Juruti, Óbidos, Santarém, Maués…).

Um único sistema cobre:

| Área | O que faz |
|---|---|
| **Site público** | Busca de viagens, calendário, mapa de poltronas, dados dos passageiros, pagamento PIX (reserva de 30 min), bilhete com QR Code, rastreio de encomenda, páginas de festivais |
| **Balcão (admin)** | Venda em 3 passos, troca de trecho, desconto livre, taxa de embarque ajustável na venda, impressão térmica do bilhete |
| **Embarque** | Validação do QR Code na porta da lancha |
| **Viagens** | Saídas regulares (geradas da programação semanal), viagens extras e fretamentos (ida e volta), mapa de ocupação por trecho, manifesto |
| **Encomendas** | Cadastro, etiqueta com QR, avanço de status, rastreio público |
| **Caixa** | Abertura, sangria/suprimento, fechamento com conferência — por operador |
| **Agências** | Internas (comissão) e **parceiras** (portal próprio em `/agencia`, vendem acima do piso e repassam piso + taxa) |
| **Gestão** | Financeiro, relatórios (geral, fiscal, por viagem, vendas e entradas…), convênios, usuários e perfis |

### Conceitos de negócio que você PRECISA entender

- **Linha** = rota com paradas em ordem (ex.: Manaus → Parintins → Juruti → Óbidos → Santarém).
- **Trecho** = pedaço da linha entre duas paradas (`origem_ordem` → `destino_ordem`). O passageiro paga e ocupa a
  poltrona **só no trecho dele**. A mesma poltrona pode ser vendida duas vezes na mesma viagem se os trechos não se
  sobrepõem (ex.: Manaus→Parintins e Parintins→Santarém).
- **Tarifa** é por trecho (`tarifas_trecho`), não por linha.
- **Taxa de embarque**: o valor do **trecho** (tela *Trechos*) tem prioridade; só quando ele está vazio vale o do **porto
  de origem** (tela *Portos*). Confira as duas telas antes de afirmar quanto se cobra. No balcão o vendedor pode
  desligar/alterar a taxa naquela venda; no site sempre segue o cadastro.
- **Cliente** (tabela `empresas`): a plataforma atende várias empresas no mesmo banco. Cada uma tem os **setores**
  contratados (`src/lib/setores.ts`) e pode ser suspensa. Só o dono da plataforma (`perfis.dono_plataforma`) vê
  *Clientes*. O site de vendas mostra apenas a empresa com `site_publico`.
- **Tipos de passageiro**: inteira, meia, gratuidades, criança de colo (sem poltrona). Alguns tipos são isentos de taxa
  (`descontos_tipo_passageiro.isento_taxa`).
- **Pedido** agrupa as **passagens** de uma compra. Canal: `SITE`, `BALCAO`, `AGENCIA`.
- **Agência parceira**: o pedido registra só piso + taxa (o que a empresa recebe). O valor real cobrado do cliente fica
  em `bilhetes_agencia`. A diferença é a margem da agência. O repasse é baixado em *Agências parceiras*.

---

## 2. Stack

| Camada | Tecnologia |
|---|---|
| Front + back | **Next.js 16** (App Router, Server Components, Server Actions) + React 19 |
| Estilo | Tailwind CSS 4 |
| Banco / Auth | **Supabase** (Postgres + Auth + RLS) — projeto `eoeoconepbwrjxjsymug` |
| Deploy | **Vercel** (Node 24) |
| Linguagem | TypeScript estrito |

> ⚠️ **Next.js 16 não é o Next que você conhece.** Há mudanças de API (ex.: o middleware agora é `src/proxy.ts`).
> Antes de usar uma API do Next, consulte `node_modules/next/dist/docs/`. Veja `AGENTS.md`.

> `prisma` aparece no `package.json` mas **não é usado** — o acesso ao banco é pelo cliente Supabase.

---

## 3. Estrutura de pastas

```
src/
  proxy.ts                 # "middleware" do Next 16: sessão Supabase e proteção de rotas
  app/
    (site)/                # site público: home, viagens, pedido, rastreio, festivais
    admin/                 # painel da empresa (uma pasta por área — ver tabela de permissões)
    agencia/               # portal das agências parceiras (sessão própria, não usa Supabase Auth)
    bilhete/               # bilhete/cartão de embarque
    login, acesso, primeiro-acesso, recuperar-senha, auth/
  components/              # componentes de UI (balcao-flow, booking-flow, seat-map, bilhete-termico…)
  lib/
    types.ts               # tipos de domínio (Pedido, Passagem, Viagem, Db…)
    data/                  # ACESSO AO BANCO — uma função por operação, sempre server-side
      map.ts               # converte linhas do banco (snake_case) → tipos de domínio (camelCase)
    *-actions.ts, actions.ts   # Server Actions ("use server") chamadas pelos formulários
    permissoes.ts          # quem acessa cada rota do /admin
    auth.ts, sessao.ts     # usuário atual e exigirPapel()
    agencia/               # lógica do portal das parceiras
    relatorios.ts          # geradores de relatório (+ relatorios-lista.ts = catálogo)
    format.ts              # dinheiro, datas, fuso de Manaus
    supabase/
      server.ts            # cliente com a sessão do usuário (respeita RLS) — USE ESTE por padrão
      admin.ts             # cliente com SECRET KEY (ignora RLS) — só quando estritamente necessário
      publico.ts           # cliente anônimo (site)
      database.types.ts    # tipos gerados do banco (npm run db:types)
supabase/
  migrations/              # TODO o esquema do banco, em ordem cronológica
  tests/                   # testes pgTAP (pedidos, RLS)
  roteiros/                # scripts SQL de apoio
scripts/                   # seed de dev, carga inicial de produção, correções pontuais
docs/banco-de-dados.md     # documentação do banco
```

### Fluxo padrão de uma funcionalidade

```
Página (Server Component)  ──lê──▶  lib/data/*.ts  ──▶  Supabase (RLS)
Formulário (client)  ──chama──▶  Server Action (lib/*-actions.ts)
                                   ├─ exigirPapel(...)        ← checa permissão
                                   ├─ lib/data/*.ts / RPC     ← grava
                                   └─ revalidatePath(...)     ← atualiza a tela
```

Regras de negócio críticas (criar pedido, cancelar, caixa, embarque, mapa de assentos) ficam em **funções SQL (RPC)**
no banco — ex.: `criar_pedido_balcao`, `cancelar_pedido`, `abrir_caixa`, `validar_embarque`. Isso garante
atomicidade e evita venda duplicada de poltrona em vendas simultâneas. **Não reimplemente essas regras no TypeScript.**

---

## 4. Perfis e permissões

| Perfil | Acesso |
|---|---|
| `ADMIN` | Tudo, incluindo usuários, configurações e agências parceiras |
| `GERENTE` | Gestão: relatórios, financeiro, cadastros (linhas, trechos, portos, embarcações, convênios…) |
| `VENDEDOR` | Vender, pedidos, caixa, cancelamentos, encomendas, viagens |
| `CONFERENTE` | Embarque, encomendas, viagens, mapa |

A proteção é em **três camadas** — ao criar algo novo, cubra as três:
1. `src/lib/permissoes.ts` — esconde menu e bloqueia a rota.
2. `exigirPapel(...)` dentro de cada Server Action.
3. **RLS / checagem de papel dentro da função SQL** no banco (a barreira real).

---

## 5. Como rodar

### Pré-requisitos
- Node 24, npm
- Acesso ao projeto Supabase e ao Vercel (pedir ao Gabriel)
- Supabase CLI (já vem como devDependency: `npx supabase`)

### Passo a passo
```bash
npm install
cp .env.local.example .env.local   # preencher com as chaves (pedir ao Gabriel)
npm run dev
```
- Site: http://localhost:3000
- Admin: http://localhost:3000/admin
- Portal das agências: http://localhost:3000/agencia

### Variáveis de ambiente (`.env.local`)
| Variável | Para quê |
|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | URL do projeto Supabase |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | Chave pública (navegador) |
| `SUPABASE_SECRET_KEY` | Chave secreta (servidor, ignora RLS) — **nunca** expor nem commitar |
| `PAGAMENTO_SIMULADO` | `true` mostra o botão "Simular pagamento aprovado" (só dev) |
| `AGENCIA_SESSAO_SECRET` | Assina a sessão do portal das agências parceiras |

### Banco local (recomendado para testar mudanças de esquema)
```bash
npm run db:start     # sobe Supabase local (Docker)
npm run db:reset     # aplica migrations + seed de desenvolvimento
npm run db:types     # regenera src/lib/supabase/database.types.ts
npm run db:test      # roda os testes pgTAP
```

> ⚠️ **O `.env.local` padrão e o MCP do Supabase (`.mcp.json`) apontam para PRODUÇÃO.** Qualquer SQL ou teste de
> venda feito ali afeta dados reais. Para experimentar, use o banco local.

---

## 6. Regras para alterar sem errar

### Antes de commitar — sempre
```bash
npx tsc --noEmit
npm run lint
npm run build
```
Não há testes automatizados de front; teste o fluxo afetado na mão no navegador (venda, cancelamento, caixa…).

### Banco de dados
- **Toda** mudança de esquema vira um arquivo em `supabase/migrations/` com nome `AAAAMMDDHHMMSS_descricao.sql`.
  Nunca altere tabela direto pelo painel do Supabase sem migration.
- **Nunca edite uma migration já aplicada** — crie uma nova.
- Tabela nova → coluna `empresa_id`, **RLS habilitada e policies por empresa** na mesma migration.
- Função `SECURITY DEFINER` → **checar o papel do usuário dentro da função** e definir `search_path`.
- Depois de mudar o esquema: `npm run db:types`.
- Rodar `get_advisors` (segurança) do Supabase após mudanças.

### Código
- Leitura/gravação no banco **só** em `src/lib/data/` (código `import "server-only"`).
- Use `supabase/server.ts` (respeita RLS). `admin.ts` só com justificativa.
- Converter dados do banco em `data/map.ts`; o resto do app usa os tipos de `types.ts` (camelCase).
- Valores de dinheiro: arredondar com 2 casas; datas sempre no **fuso de Manaus** (`lib/format.ts`).
- Relatório novo: adicionar em `relatorios-lista.ts` e um gerador em `GERADORES` (`relatorios.ts`).
- Rota nova no admin: adicionar em `permissoes.ts` e em `setores.ts`.
- Consulta com `admin.ts` **sempre** filtra por empresa: essa chave ignora a RLS e enxerga todos os clientes.
- Textos da interface em **português**.

### Git
- `main` é o que está em produção (deploy automático na Vercel).
- Trabalhe em branch (`feat/...`, `fix/...`) e abra PR para o Gabriel revisar.
- Commits no padrão: `feat(area): descrição`, `fix(area): ...` (ver `git log`).
- Nunca commitar `.env.local` nem chaves.

---

## 7. Pontos de atenção conhecidos

- **Bilhetes `TRANSFERIDO`** das agências parceiras: confirmar se a transferência cria novo pedido (risco de contar
  venda em dobro nos relatórios).
- **Proteção contra senhas vazadas** está desligada no Supabase Auth.
- **Sem testes automatizados** para os fluxos críticos (venda, cancelamento, caixa) — boa primeira contribuição.
- Arquivos `*-plan.md`, `plano-melhorias.md`, `gemini-continuacao.md`, `chatgpt-supabase.md` na raiz são notas de
  planejamento antigas; podem estar desatualizados. A fonte da verdade é o código e as migrations.

---

## 8. Onde começar

1. Rodar o projeto local e navegar: site → comprar uma passagem (com `PAGAMENTO_SIMULADO=true`) → ver o pedido no admin.
2. Ler `src/lib/types.ts`, `src/lib/data/pedidos.ts` e `src/components/balcao-flow.tsx` — é o coração da venda.
3. Ler `docs/banco-de-dados.md` e as migrations mais recentes.
4. Pegar uma tarefa pequena, em branch, e abrir PR.
