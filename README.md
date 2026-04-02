<p align="center">
  <img src="https://befly.com.br/wp-content/uploads/2023/02/LOGO-BEFLY-2-copy-2048x421.webp" alt="Befly" width="280">
</p>

<h1 align="center">befly-eng-toolkit</h1>

<p align="center">
  <strong>Workflow de IAs — Do MVP para Produção</strong><br>
  Lovable → Monorepo → Transpilação → Azure
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Lovable-E8186D?style=flat-square&logo=heart&logoColor=white" alt="Lovable">
  <img src="https://img.shields.io/badge/React-61DAFB?style=flat-square&logo=react&logoColor=black" alt="React">
  <img src="https://img.shields.io/badge/NestJS-E0234E?style=flat-square&logo=nestjs&logoColor=white" alt="NestJS">
  <img src="https://img.shields.io/badge/Prisma-2D3748?style=flat-square&logo=prisma&logoColor=white" alt="Prisma">
  <img src="https://img.shields.io/badge/SQL%20Server-CC2927?style=flat-square&logo=microsoftsqlserver&logoColor=white" alt="SQL Server">
  <img src="https://img.shields.io/badge/Azure-0078D4?style=flat-square&logo=microsoftazure&logoColor=white" alt="Azure">
  <img src="https://img.shields.io/badge/Claude%20Code-D97706?style=flat-square&logo=anthropic&logoColor=white" alt="Claude Code">
</p>

---

## O que é

Toolkit completo de engenharia da Befly para prototipar com IA (Lovable) e levar para produção com qualidade. Inclui:

- **bootstrap.sh** — Setup automático de projeto em um comando (zero interação manual)
- **3 Agent Skills** para Claude Code (transpilação, security review, frontend cleanup)
- **Prompt para o Lovable** — Regras que condicionam a geração para código mais limpo
- **Scripts de automação** — sync, transpile, validate, security scan
- **Documentação** — Workflow completo, apresentação de slides, diagramas

---

## Estrutura do repositório

```
befly-eng-toolkit/
│
├── scripts/
│   ├── bootstrap.sh              ← Setup completo do projeto (6 fases)
│   ├── sync-lovable.sh           ← git subtree pull do Lovable
│   ├── transpile.sh              ← Executa Agent Skill de transpilação
│   ├── validate.sh               ← Build + test + lint do backend
│   └── verify-setup.sh           ← Health check pós-bootstrap (13 checks)
│
├── skills/
│   ├── supabase-transpile/       ← Supabase → NestJS/Prisma/SQL Server
│   │   ├── SKILL.md
│   │   ├── references/
│   │   │   ├── nestjs-templates.md
│   │   │   └── jsonb-handling.md
│   │   └── scripts/
│   │       └── scan-supabase.sh
│   │
│   ├── security-review/          ← Scan de segurança + auto-fix
│   │   ├── SKILL.md
│   │   ├── references/
│   │   │   ├── nestjs-security-fixes.md
│   │   │   └── gitignore-security.txt
│   │   └── scripts/
│   │       └── security-scan.sh
│   │
│   └── lovable-frontend-cleanup/ ← Refatoração React para produção
│       ├── SKILL.md
│       └── references/
│           ├── api-client-template.ts
│           ├── hook-extraction-example.ts
│           ├── numeric-input-fix.tsx
│           ├── analysis-example.md
│           └── lovable-project-prompt.md
│
├── docs/
│   ├── workflow-ia-befly.docx    ← Documentação Word completa
│   ├── workflow-ia-befly-diagram.png  ← Diagrama do workflow (PNG 2x)
│   └── befly-workflow-ia-slides-final.html  ← Apresentação interativa (24 slides)
│
├── templates/
│   └── lovable-project-prompt.md ← Prompt para colar no Lovable
│
└── README.md
```

---

## Quick Start

### 1. Criar um projeto novo a partir de um protótipo Lovable

```bash
./scripts/bootstrap.sh \
  --project meu-projeto \
  --lovable-repo https://github.com/befly/lovable-meu-projeto.git \
  --azure-repo https://dev.azure.com/befly/project/_git/meu-projeto
```

O bootstrap cria toda a estrutura em 6 fases automáticas:

| Fase | O que faz |
|------|-----------|
| 1 | Cria monorepo (apps/, packages/, scripts/) |
| 2 | Importa frontend do Lovable via git subtree |
| 3 | Scaffolda backend NestJS + Prisma + SQL Server |
| 4 | Gera .env para development, staging e production |
| 5 | Cria scripts de automação (sync, transpile, validate) |
| 6 | Configura Azure Pipeline + Agent Skill + git remotes |

### 2. Instalar os Agent Skills no Claude Code

```bash
# No projeto gerado pelo bootstrap
cp -r skills/supabase-transpile/       .skills/user/supabase-transpile/
cp -r skills/security-review/          .skills/user/security-review/
cp -r skills/lovable-frontend-cleanup/ .skills/user/lovable-frontend-cleanup/
```

Ou para instalar globalmente:

```bash
cp -r skills/* /mnt/skills/user/
```

### 3. Colar o prompt no Lovable

Abra o projeto no Lovable → Settings → **Knowledge / Project Instructions** → cole o conteúdo de `templates/lovable-project-prompt.md`.

Isso condiciona o Lovable a gerar código mais limpo: componentes menores que 200 linhas, apiClient ao invés de Supabase direto, sem violações de hooks.

### 4. Iterar

Toda vez que o PO fizer ajustes no Lovable:

```bash
npm run lovable:update
```

Esse comando encadeia:

1. `lovable:sync` — git subtree pull
2. `lovable:transpile` — Claude Code converte Supabase → NestJS
3. `lovable:validate` — build + test + lint

Se qualquer etapa falhar, para imediatamente.

---

## As 5 fases do workflow

```
 ┌──────────────┐     ┌──────────────┐     ┌──────────────┐     ┌──────────────┐     ┌──────────────┐
 │ 01            │     │ 02            │     │ 03            │     │ 04            │     │ 05            │
 │ PROTOTIPAÇÃO  │────▶│SINCRONIZAÇÃO  │────▶│ TRANSPILAÇÃO  │────▶│  INTEGRAÇÃO   │────▶│    DEPLOY     │
 │               │     │               │     │               │     │               │     │               │
 │ PO cria no    │     │ git subtree   │     │ Supabase →    │     │ Frontend →    │     │ Push →        │
 │ Lovable       │     │ pull          │     │ NestJS/Prisma │     │ API real      │     │ Pipeline →    │
 │               │     │               │     │               │     │               │     │ Prod          │
 │ ♥ Lovable     │     │  GitHub       │     │ 🤖 Claude     │     │ ⚡ Vite+Nest  │     │ ☁ Azure      │
 └──────────────┘     └──────────────┘     └──────────────┘     └──────────────┘     └──────────────┘
                                                    ▲
                                                    │
                                          ╭─────────┴─────────╮
                                          │ npm run            │
                                          │ lovable:update     │
                                          │ (faz 02 + 03 + 04)│
                                          ╰───────────────────╯
```

---

## Agent Skills

### supabase-transpile

Converte código Supabase (gerado pelo Lovable) para NestJS + Prisma + SQL Server.

```bash
# Escanear o frontend antes de transpilar
./skills/supabase-transpile/scripts/scan-supabase.sh apps/frontend/src

# O Claude Code usa o skill automaticamente quando você pede:
# "transpile o código Supabase para NestJS"
```

**O que gera por tabela encontrada:**

- `entity.module.ts` — Module com imports e providers
- `entity.controller.ts` — REST endpoints com Guards e Swagger
- `entity.service.ts` — Lógica com Prisma Client e paginação
- `dto/create-entity.dto.ts` — Validação com class-validator
- `dto/update-entity.dto.ts` — PartialType para updates
- `prisma/schema.prisma` — Modelos mapeados para SQL Server

**Pontos de atenção:**

| Edge case | O que acontece |
|-----------|---------------|
| JSONB | Vira NVARCHAR(MAX) + JSON.parse/stringify no Service |
| Arrays (text[], int[]) | Vira tabela auxiliar com relação N:N |
| RLS policies | Vira NestJS Guard com lógica equivalente |

### security-review

Revisa segurança e aplica correções automáticas.

```bash
# Apenas relatório
./skills/security-review/scripts/security-scan.sh --path ./apps/backend

# Com auto-fix
./skills/security-review/scripts/security-scan.sh --fix --path ./apps/backend
```

**5 fases de scan:**

| Fase | Verifica | Auto-fix |
|------|----------|----------|
| 1. Secrets & envs | Hardcoded secrets, .env commitados | Move para env var, gera .env.example |
| 2. Código inseguro | SQL injection, XSS, SSRF, JWT | Parametriza queries, adiciona Guards |
| 3. Dependências | npm audit, CVEs, lockfile | `npm audit fix` (safe mode) |
| 4. Infraestrutura | Docker root, CORS, helmet | Adiciona USER node, instala helmet |
| 5. Relatório | — | Gera SECURITY-REPORT.md |

**Exit codes para CI/CD:**

- `0` — Passed
- `1` — Warning (high severity)
- `2` — Failed (critical — bloquear deploy)

### lovable-frontend-cleanup

Refatora código React do Lovable para padrões de produção.

| Problema | Severidade | Fix |
|----------|-----------|-----|
| useState em render callback | CRITICAL | Extrai para componente separado |
| IIFE no JSX | CRITICAL | Extrai para componente filho |
| Supabase direto no componente | HIGH | Adapter pattern (api-client.ts) |
| Componente >200 linhas | HIGH | Decomposição em subcomponentes + hooks |
| Sem error handling | MEDIUM | Loading/error states em todos os fetches |
| Constantes hardcoded | MEDIUM | Move para constants/ |

**Impacto do prompt no Lovable:**

| Métrica | Sem prompt | Com prompt |
|---------|-----------|-----------|
| Linhas por componente | 400–600 | <200 |
| Supabase direto | Sempre | Nunca (apiClient) |
| Hook violations | Frequente | Eliminado |
| Tempo de cleanup | 2–4h | 30–60min |

---

## Estratégia de branches

```
  lovable/*  ──PR──▶  feature/*  ──PR──▶  develop  ──PR──▶  main
  (Lovable)           (Dev ativo)         (Staging)         (Produção)
```

| Branch | Deploy | Proteção |
|--------|--------|----------|
| `main` | Production | PR obrigatório + 1 approval |
| `develop` | Staging | PR obrigatório |
| `feature/*` | Preview (opcional) | Nenhuma |
| `lovable/*` | Nenhum | Merge via PR |

---

## Stack tecnológica

| Camada | Prototipação | Produção |
|--------|-------------|----------|
| Frontend | Lovable (React + Tailwind + shadcn/ui) | React + Vite + Tailwind |
| Backend | Supabase (PostgreSQL + Auth) | NestJS + Prisma + SQL Server |
| Infra | GitHub (sync automático) | Azure Pipelines + App Service |
| IA | Lovable (geração) | Claude Code (transpilação + review) |

> **O Supabase nunca chega em produção.** Existe exclusivamente para o Lovable funcionar durante a prototipação.

---

## Documentação adicional

| Arquivo | Descrição | Como abrir |
|---------|-----------|-----------|
| `docs/workflow-ia-befly.docx` | Documento Word com 10 seções, checklist de code review, troubleshooting | Microsoft Word / Google Docs |
| `docs/workflow-ia-befly-diagram.png` | Diagrama visual do pipeline (2x retina, 2200×2764px) | Qualquer visualizador de imagem |
| `docs/befly-workflow-ia-slides-final.html` | Apresentação interativa com 24 slides, logos, cor Befly | Abrir no navegador (setas para navegar) |

---

## Argumentos do bootstrap.sh

| Argumento | Obrigatório | Descrição | Default |
|-----------|-------------|-----------|---------|
| `--project` | Sim | Nome do projeto/diretório raiz | — |
| `--lovable-repo` | Sim | URL do repo GitHub do Lovable | — |
| `--azure-repo` | Não | URL do repo Azure DevOps | — |
| `--node` | Não | Versão do Node.js | 20 |
| `--db` | Não | Provider do Prisma | sqlserver |

---

## Troubleshooting

| Problema | Causa | Solução |
|----------|-------|---------|
| Conflito no git subtree pull | PO e DEV editaram o mesmo arquivo | Resolver manualmente; preferir mudanças do Lovable |
| Transpilação gera código incorreto | Schema usa JSONB ou arrays | Editar manualmente; consultar references/ do skill |
| Frontend não conecta na API | `VITE_API_MODE` ainda como `supabase` | Alterar .env para `api` e reiniciar dev server |
| Prisma migrate falha | Tipo incompatível com SQL Server | Verificar tabela de mapeamento no skill |
| Pipeline falha no Azure | Variáveis de ambiente ausentes | Verificar variable group no Azure DevOps |
| Security scan bloqueia deploy | CVE critical encontrada | Rodar `--fix` ou resolver manualmente |

---

## Roadmap

| Prioridade | Melhoria | Status |
|-----------|----------|--------|
| P0 | Testes E2E pós-transpilação | Planejado |
| P0 | Preview environments por PR (Azure Static Web Apps) | Planejado |
| P1 | Shared types package (packages/shared) | Planejado |
| P1 | OpenAPI spec automática do NestJS | Planejado |
| P2 | Storybook para componentes do Lovable | Backlog |
| P2 | Migração para Turborepo/Nx para build caching | Backlog |

---

## Licença

Uso interno — Befly Engineering. Não distribuir externamente.

---

<p align="center">
  <strong>Befly Engineering</strong> · Software Engineering · 2026
</p>