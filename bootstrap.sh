#!/bin/bash
set -euo pipefail

# ─────────────────────────────────────────────────────────
# BEFLY PROJECT BOOTSTRAP
# Cria monorepo completo a partir de um repo Lovable
# ─────────────────────────────────────────────────────────


# ── Parse de argumentos ──
PROJECT_NAME=""
LOVABLE_REPO=""
AZURE_REPO=""
NODE_VERSION="20"
DB_PROVIDER="sqlserver"


while [[ $# -gt 0 ]]; do
  case $1 in
    --project)      PROJECT_NAME="$2";  shift 2 ;;
    --lovable-repo) LOVABLE_REPO="$2";   shift 2 ;;
    --azure-repo)   AZURE_REPO="$2";     shift 2 ;;
    --node)         NODE_VERSION="$2";    shift 2 ;;
    --db)           DB_PROVIDER="$2";     shift 2 ;;
    *) echo "❌ Argumento desconhecido: $1"; exit 1 ;;
  esac
done


# ── Validação ──
if [[ -z "$PROJECT_NAME" || -z "$LOVABLE_REPO" ]]; then
  echo "❌ Uso: bootstrap.sh --project <nome> --lovable-repo <url> [--azure-repo <url>]"
  exit 1
fi


echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║       BEFLY PROJECT BOOTSTRAP v1.0              ║"
echo "╚══════════════════════════════════════════════════╝"
echo ""
echo "📦 Projeto:      $PROJECT_NAME"
echo "🔗 Lovable:      $LOVABLE_REPO"
echo "☁️  Azure DevOps: ${AZURE_REPO:-não configurado}"
echo "⚙️  Node:         $NODE_VERSION"
echo "🗄️  Database:     $DB_PROVIDER"
echo ""


# ══════════════════════════════════════════════════════
# FASE 1: Estrutura do Monorepo
# ══════════════════════════════════════════════════════
echo "━━━ FASE 1/6: Criando estrutura do monorepo ━━━"


if [ -d "$PROJECT_NAME" ]; then
  echo "⚠️  Diretório '$PROJECT_NAME' já existe. Removendo..."
  rm -rf "$PROJECT_NAME"
fi

mkdir -p "$PROJECT_NAME"
cd "$PROJECT_NAME"
git init


# Criar diretórios
mkdir -p apps/backend packages/shared scripts \
  .claude/skills/supabase-transpile/scripts \
  .claude/skills/supabase-transpile/references \
  .claude/skills/frontend-cleanup/references \
  .claude/skills/security-review/scripts \
  .claude/skills/security-review/references


# Package.json raiz
cat > package.json << 'ROOTPKG'
{
  "name": "PLACEHOLDER_PROJECT",
  "private": true,
  "scripts": {
    "lovable:sync": "./scripts/sync-lovable.sh",
    "lovable:transpile": "./scripts/transpile.sh",
    "lovable:validate": "./scripts/validate.sh",
    "lovable:update": "npm run lovable:sync && npm run lovable:transpile && npm run lovable:validate",
    "bootstrap:verify": "./scripts/verify-setup.sh"
  }
}
ROOTPKG
sed -i '' "s/PLACEHOLDER_PROJECT/$PROJECT_NAME/" package.json


# Commit inicial necessário para git subtree funcionar
git add -A
git commit -m "chore: initial monorepo structure"


echo "  ✅ Estrutura de diretórios criada"


# ══════════════════════════════════════════════════════
# FASE 2: Importar Frontend do Lovable
# ══════════════════════════════════════════════════════
echo "━━━ FASE 2/6: Importando frontend do Lovable ━━━"


git remote add lovable "$LOVABLE_REPO"
git subtree add --prefix=apps/frontend lovable main --squash \
  -m "feat: import lovable prototype"


echo "  ✅ Frontend do Lovable importado em apps/frontend/"


# ══════════════════════════════════════════════════════
# FASE 3: Scaffold do Backend NestJS
# ══════════════════════════════════════════════════════
echo "━━━ FASE 3/6: Scaffoldando backend NestJS ━━━"


cd apps/backend
npx -y @nestjs/cli new . --package-manager npm --skip-git --strict 2>/dev/null


# Dependências de produção
npm install @prisma/client class-validator class-transformer \
  @nestjs/config @nestjs/swagger helmet


# Dependências de dev
npm install -D prisma @types/node


# Inicializar Prisma
npx prisma init --datasource-provider $DB_PROVIDER


# Configurar schema.prisma base (Prisma 7: url vai no prisma.config.ts)
cat > prisma/schema.prisma << 'SCHEMA'
generator client {
  provider = "prisma-client-js"
}


datasource db {
  provider = "sqlserver"
}


// Modelos serão gerados pelo transpilador
// Execute: npm run lovable:transpile
SCHEMA


cd ../..
echo "  ✅ Backend NestJS + Prisma configurado"


# ══════════════════════════════════════════════════════
# FASE 4: Configurar Ambientes (.env files)
# ══════════════════════════════════════════════════════
echo "━━━ FASE 4/6: Criando arquivos de ambiente ━━━"


# Frontend envs
cat > apps/frontend/.env.development << 'ENV'
VITE_API_MODE=supabase
VITE_SUPABASE_URL=https://CHANGE_ME.supabase.co
VITE_SUPABASE_ANON_KEY=CHANGE_ME
ENV


cat > apps/frontend/.env.staging << 'ENV'
VITE_API_MODE=api
VITE_API_BASE_URL=https://api-staging.befly.com.br
VITE_AUTH_PROVIDER=azure-ad
ENV


cat > apps/frontend/.env.production << 'ENV'
VITE_API_MODE=api
VITE_API_BASE_URL=https://api.befly.com.br
VITE_AUTH_PROVIDER=azure-ad
ENV


# Backend env
cat > apps/backend/.env << 'ENV'
DATABASE_URL="sqlserver://localhost:1433;database=CHANGE_ME;user=sa;password=CHANGE_ME;encrypt=true;trustServerCertificate=true"
JWT_SECRET=CHANGE_ME
PORT=3000
ENV


# .env.example para documentação
cp apps/backend/.env apps/backend/.env.example


# Gitignore
cat > .gitignore << 'GI'
node_modules/
dist/
.env
.env.local
.env.*.local
*.log
apps/backend/prisma/*.db
GI


echo "  ✅ Arquivos de ambiente criados"


# ══════════════════════════════════════════════════════
# FASE 5: Gerar Scripts de Automação
# ══════════════════════════════════════════════════════
echo "━━━ FASE 5/6: Gerando scripts de automação ━━━"


# ── sync-lovable.sh ──
cat > scripts/sync-lovable.sh << 'SYNC'
#!/bin/bash
set -euo pipefail
echo "🔄 Sincronizando frontend do Lovable..."
git subtree pull --prefix=apps/frontend lovable main --squash \
  -m "chore: sync lovable prototype $(date +%Y-%m-%d)"
echo "✅ Frontend atualizado."
SYNC


# ── transpile.sh ──
cat > scripts/transpile.sh << 'TRANSPILE'
#!/bin/bash
set -euo pipefail
FRONTEND_DIR="apps/frontend/src"
BACKEND_DIR="apps/backend"
SKILL_PATH=".claude/skills/supabase-transpile/SKILL.md"
echo "🔍 Analisando chamadas Supabase..."
SUPABASE_FILES=$(grep -rl "supabase\." $FRONTEND_DIR --include="*.ts" --include="*.tsx" || true)
if [ -z "$SUPABASE_FILES" ]; then
  echo "ℹ️  Nenhuma chamada Supabase encontrada."
  exit 0
fi
FILE_COUNT=$(echo "$SUPABASE_FILES" | wc -w | tr -d ' ')
echo "📂 Arquivos: $FILE_COUNT"

SKILL_CONTENT=$(cat "$SKILL_PATH")
FILE_CONTENTS=""
for f in $SUPABASE_FILES; do
  FILE_CONTENTS+="
--- FILE: $f ---
$(cat "$f")
"
done

cd "$BACKEND_DIR"

claude -p \
  --allowedTools "Edit Write Bash(npx prisma*)" \
  --append-system-prompt "$SKILL_CONTENT" \
  "Analise os seguintes arquivos frontend com chamadas Supabase e gere o código equivalente para NestJS + Prisma + SQL Server.

Você está no diretório do backend (apps/backend). Crie todos os arquivos necessários:
- Modules, Controllers, Services no diretório src/
- DTOs com class-validator
- Atualize o schema.prisma (NÃO inclua 'url' no datasource, pois estamos usando Prisma 7 com prisma.config.ts)
- Atualize o app.module.ts para importar os novos módulos

$FILE_CONTENTS"

npx prisma format 2>/dev/null || true
echo "✅ Transpilação concluída."
TRANSPILE


# ── validate.sh ──
cat > scripts/validate.sh << 'VALIDATE'
#!/bin/bash
set -euo pipefail
cd apps/backend
echo "🔨 Compilando..." && npm run build
echo "🧪 Testando..."   && npm run test
echo "📐 Lint..."       && npm run lint
echo "✅ Backend validado."
VALIDATE


# ── verify-setup.sh (health check do bootstrap) ──
cat > scripts/verify-setup.sh << 'VERIFY'
#!/bin/bash
set -euo pipefail
PASS=0; FAIL=0
check() { if $2; then echo "  ✅ $1"; ((PASS++)); else echo "  ❌ $1"; ((FAIL++)); fi; }
echo "🔍 Verificando setup do projeto..."
echo ""
check "Monorepo estrutura" "[ -d apps/frontend ] && [ -d apps/backend ]"
check "Frontend package.json" "[ -f apps/frontend/package.json ]"
check "Backend package.json" "[ -f apps/backend/package.json ]"
check "Prisma schema" "[ -f apps/backend/prisma/schema.prisma ]"
check "Env development" "[ -f apps/frontend/.env.development ]"
check "Env staging" "[ -f apps/frontend/.env.staging ]"
check "Env production" "[ -f apps/frontend/.env.production ]"
check "Script sync" "[ -x scripts/sync-lovable.sh ]"
check "Script transpile" "[ -x scripts/transpile.sh ]"
check "Script validate" "[ -x scripts/validate.sh ]"
check "Git remote lovable" "git remote get-url lovable >/dev/null 2>&1"
check "Azure pipeline" "[ -f azure-pipelines.yml ]"
check "Skill transpile" "[ -f .claude/skills/supabase-transpile/SKILL.md ]"
check "Skill frontend-cleanup" "[ -f .claude/skills/frontend-cleanup/SKILL.md ]"
check "Skill security-review" "[ -f .claude/skills/security-review/SKILL.md ]"
echo ""
echo "━━━ Resultado: $PASS passed, $FAIL failed ━━━"
[ $FAIL -eq 0 ] && echo "🎉 Setup completo!" || echo "⚠️  Corrija os itens acima."
VERIFY


# Tornar todos executáveis
chmod +x scripts/*.sh


echo "  ✅ Scripts de automação criados"


# ══════════════════════════════════════════════════════
# FASE 6: Azure Pipeline + Agent Skill + Git Remotes
# ══════════════════════════════════════════════════════
echo "━━━ FASE 6/6: Configurando CI/CD e ferramentas ━━━"


# Azure Pipelines
cat > azure-pipelines.yml << 'PIPELINE'
trigger:
  branches:
    include: [main, develop, 'feature/*']
  paths:
    include: ['apps/**', 'packages/**']
pool:
  vmImage: 'ubuntu-latest'
stages:
  - stage: Build
    jobs:
      - job: Frontend
        steps:
          - task: NodeTool@0
            inputs: { versionSpec: '20.x' }
          - script: cd apps/frontend && npm ci && npm run build
      - job: Backend
        steps:
          - task: NodeTool@0
            inputs: { versionSpec: '20.x' }
          - script: cd apps/backend && npm ci && npx prisma generate && npm run build && npm run test -- --ci
PIPELINE


# ── Agent Skill 1/3: supabase-transpile ──
generate_skill_transpile() {
cat > .claude/skills/supabase-transpile/SKILL.md << 'SKILL_TRANSPILE_HEREDOC'
---
name: supabase-transpile
description: "Transpila código Supabase (gerado pelo Lovable) para NestJS + Prisma + SQL Server. Lê o schema e queries do frontend e gera modules, controllers, services, DTOs e Prisma schema. Use este skill sempre que o usuário mencionar: transpilar, transpilação, converter Supabase, migrar Supabase, gerar backend, Supabase para NestJS, Supabase para Prisma, Supabase para SQL Server, gerar API a partir do Lovable, criar backend de produção, ou qualquer variação de 'converter o código do Lovable para backend'. Também usar quando o usuário colar código com supabase.from() e pedir para gerar o equivalente em NestJS."
---

# Supabase → NestJS/Prisma/SQL Server Transpiler

Converte chamadas Supabase do frontend (Lovable) em backend NestJS completo.

## Workflow

1. Escanear frontend em busca de chamadas `supabase.*` (usar `scripts/scan-supabase.sh`)
2. Extrair schema implícito (tabelas, colunas, relações)
3. Gerar Prisma schema mapeado para SQL Server
4. Gerar módulos NestJS (module, controller, service, DTOs)
5. Validar compilação

## Fase 1: Escanear

Rodar `scripts/scan-supabase.sh apps/frontend/src` para obter lista de tabelas, operações, auth e realtime.

## Fase 2: Mapeamento de Tipos

| Supabase (PostgreSQL) | Prisma | SQL Server |
|---|---|---|
| uuid | String @id @default(uuid()) | UNIQUEIDENTIFIER |
| text / varchar | String | NVARCHAR |
| int4 | Int | INT |
| int8 / bigint | BigInt | BIGINT |
| float8 | Float | FLOAT |
| numeric / decimal | Decimal @db.Decimal(18,2) | DECIMAL(18,2) |
| bool | Boolean | BIT |
| timestamp / timestamptz | DateTime | DATETIME2 |
| jsonb | String @db.NVarChar(Max) | NVARCHAR(MAX) — ver references/jsonb-handling.md |
| text[] | Tabela auxiliar N:N | Tabela auxiliar — SQL Server não suporta arrays |
| foreign key | @relation(...) | FK + @@index |

### Naming: snake_case → camelCase com @map

```prisma
model PreSale {
  id            String   @id @default(uuid()) @db.UniqueIdentifier
  groupName     String   @map("group_name") @db.NVarChar(255)
  adultsCount   Int      @map("adults_count")
  totalValueUsd Decimal  @map("total_value_usd") @db.Decimal(18, 2)
  createdAt     DateTime @default(now()) @map("created_at")
  package       Package  @relation(fields: [packageId], references: [id])
  packageId     String   @map("package_id") @db.UniqueIdentifier
  @@map("pre_sales")
  @@index([packageId])
}
```

## Fase 3: Mapeamento de Queries

| Supabase | Prisma | NestJS Service |
|---|---|---|
| .from("X").select("*") | prisma.x.findMany() | findAll() |
| .select("*").eq("id", x) | findUnique({ where: { id: x } }) | findById(id) |
| .select("*, rel(*)") | findMany({ include: { rel: true } }) | findAllWith() |
| .insert({...}) | create({ data: {...} }) | create(dto) |
| .update({...}).eq("id", 1) | update({ where: { id: 1 }, data: {...} }) | update(id, dto) |
| .delete().eq("id", 1) | delete({ where: { id: 1 } }) | remove(id) |
| .eq / .neq / .gt / .lt | where: { field: { equals/not/gt/lt } } | query param |
| .like("f", "%v%") | where: { f: { contains: v } } | query param |
| .order("col", { ascending: false }) | orderBy: { col: "desc" } | query param |
| .range(0, 9) | skip: 0, take: 10 | query param |

### Supabase Auth → NestJS

| Supabase Auth | NestJS |
|---|---|
| auth.signUp() | AuthService.register() + bcrypt |
| auth.signInWithPassword() | AuthService.login() → JWT |
| auth.getUser() | @UseGuards(JwtAuthGuard) + @CurrentUser() |
| RLS policy auth.uid() | JwtAuthGuard + ownership check no Service |

## Fase 4: Gerar Módulos

Para cada tabela, gerar em `apps/backend/src/modules/{entity}/`:
- `{entity}.module.ts`
- `{entity}.controller.ts`
- `{entity}.service.ts`
- `dto/create-{entity}.dto.ts`
- `dto/update-{entity}.dto.ts`

Consultar `references/nestjs-templates.md` para templates completos.

### Regras

1. DTOs com class-validator em TODOS os campos
2. Paginação em TODOS os endpoints de listagem (?page=1&limit=20)
3. Sorting em TODOS os findMany (?sortBy=field&order=asc)
4. Guards com JwtAuthGuard onde Supabase usa RLS
5. @@index no Prisma para toda FK e campo de filtro
6. Swagger decorators em todos os endpoints

## Fase 5: Validação

```bash
cd apps/backend
npx prisma generate && npx prisma format
npm run build
npm run test
npm run lint
```

## Pontos de Atenção

- **JSONB**: ver `references/jsonb-handling.md`
- **Arrays**: criar tabela auxiliar com relação N:N
- **RLS → Guards**: documentar cada conversão
- **Realtime → WebSocket**: criar Gateway NestJS quando necessário

## Referências

- `references/nestjs-templates.md` — templates de module/controller/service/dto
- `references/jsonb-handling.md` — como lidar com JSONB no SQL Server

SKILL_TRANSPILE_HEREDOC

cat > .claude/skills/supabase-transpile/scripts/scan-supabase.sh << 'SCAN_SUPABASE_HEREDOC'
#!/bin/bash
set -euo pipefail
FRONTEND_DIR="${1:-apps/frontend/src}"
EXCLUDE="--exclude-dir=node_modules --exclude-dir=.git --exclude-dir=dist"

echo "╔══════════════════════════════════════════════════╗"
echo "║  SUPABASE SCANNER — Análise pré-transpilação    ║"
echo "╚══════════════════════════════════════════════════╝"
echo "📂 Scanning: $FRONTEND_DIR"
echo ""

echo "━━━ TABELAS ━━━"
TABLES=$(grep -roh $EXCLUDE --include="*.ts" --include="*.tsx" 'from("[^"]*")' "$FRONTEND_DIR" 2>/dev/null | sed 's/from("//;s/")//' | sort -u)
[ -n "$TABLES" ] && echo "$TABLES" | while read -r t; do
  COUNT=$(grep -rc "from(\"$t\")" "$FRONTEND_DIR" $EXCLUDE --include="*.ts" --include="*.tsx" 2>/dev/null | awk -F: '{s+=$2} END{print s}')
  echo "  📋 $t ($COUNT refs)"
done || echo "  ⚠️ Nenhuma tabela"

echo ""
echo "━━━ ARQUIVOS COM SUPABASE ━━━"
FILES=$(grep -rl $EXCLUDE --include="*.ts" --include="*.tsx" "supabase\." "$FRONTEND_DIR" 2>/dev/null || true)
[ -n "$FILES" ] && echo "$FILES" | while read -r f; do
  echo "  📄 $f ($(grep -c 'supabase\.' "$f" 2>/dev/null || echo 0) chamadas)"
done || echo "  ✅ Nenhum"

echo ""
echo "━━━ AUTH: $(grep -rq 'supabase\.auth\.' "$FRONTEND_DIR" $EXCLUDE 2>/dev/null && echo Sim || echo Não) ━━━"
echo "━━━ REALTIME: $(grep -rq '\.subscribe\(\|channel(' "$FRONTEND_DIR" $EXCLUDE 2>/dev/null && echo Sim || echo Não) ━━━"

SCAN_SUPABASE_HEREDOC

cat > .claude/skills/supabase-transpile/references/nestjs-templates.md << 'REF_NESTJS_HEREDOC'
# NestJS Module Templates

Substituir `{Entity}` por PascalCase e `{entity}` por camelCase.

## Module
```typescript
import { Module } from '@nestjs/common';
import { {Entity}Controller } from './{entity}.controller';
import { {Entity}Service } from './{entity}.service';
import { PrismaModule } from '@/prisma/prisma.module';

@Module({
  imports: [PrismaModule],
  controllers: [{Entity}Controller],
  providers: [{Entity}Service],
  exports: [{Entity}Service],
})
export class {Entity}Module {}
```

## Controller
```typescript
import { Controller, Get, Post, Patch, Delete, Body, Param, Query, UseGuards, ParseUUIDPipe } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiBearerAuth } from '@nestjs/swagger';
import { JwtAuthGuard } from '@/auth/guards/jwt-auth.guard';
import { {Entity}Service } from './{entity}.service';
import { Create{Entity}Dto } from './dto/create-{entity}.dto';
import { Update{Entity}Dto } from './dto/update-{entity}.dto';
import { PaginationDto } from '@/common/dto/pagination.dto';

@ApiTags('{entity}')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('{entity}')
export class {Entity}Controller {
  constructor(private readonly service: {Entity}Service) {}

  @Post()
  create(@Body() dto: Create{Entity}Dto) { return this.service.create(dto); }

  @Get()
  findAll(@Query() pagination: PaginationDto) { return this.service.findAll(pagination); }

  @Get(':id')
  findOne(@Param('id', ParseUUIDPipe) id: string) { return this.service.findOne(id); }

  @Patch(':id')
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: Update{Entity}Dto) { return this.service.update(id, dto); }

  @Delete(':id')
  remove(@Param('id', ParseUUIDPipe) id: string) { return this.service.remove(id); }
}
```

## Service
```typescript
import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '@/prisma/prisma.service';
import { Create{Entity}Dto } from './dto/create-{entity}.dto';
import { Update{Entity}Dto } from './dto/update-{entity}.dto';
import { PaginationDto } from '@/common/dto/pagination.dto';

@Injectable()
export class {Entity}Service {
  constructor(private readonly prisma: PrismaService) {}

  async create(dto: Create{Entity}Dto) {
    return this.prisma.{entity}.create({ data: dto });
  }

  async findAll({ page = 1, limit = 20, sortBy, order = 'asc' }: PaginationDto) {
    const [data, total] = await Promise.all([
      this.prisma.{entity}.findMany({
        skip: (page - 1) * limit,
        take: limit,
        orderBy: sortBy ? { [sortBy]: order } : { createdAt: 'desc' },
      }),
      this.prisma.{entity}.count(),
    ]);
    return { data, meta: { total, page, limit, totalPages: Math.ceil(total / limit) } };
  }

  async findOne(id: string) {
    const record = await this.prisma.{entity}.findUnique({ where: { id } });
    if (!record) throw new NotFoundException('{Entity} not found');
    return record;
  }

  async update(id: string, dto: Update{Entity}Dto) {
    await this.findOne(id);
    return this.prisma.{entity}.update({ where: { id }, data: dto });
  }

  async remove(id: string) {
    await this.findOne(id);
    return this.prisma.{entity}.delete({ where: { id } });
  }
}
```

## Create DTO
```typescript
import { IsString, IsNumber, IsOptional, Min } from 'class-validator';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class Create{Entity}Dto {
  @ApiProperty() @IsString() name: string;
  @ApiPropertyOptional() @IsOptional() @IsString() description?: string;
  @ApiProperty() @IsNumber() @Min(0) value: number;
}
```

## Update DTO
```typescript
import { PartialType } from '@nestjs/swagger';
import { Create{Entity}Dto } from './create-{entity}.dto';
export class Update{Entity}Dto extends PartialType(Create{Entity}Dto) {}
```

## Pagination DTO (compartilhado)
```typescript
import { IsOptional, IsPositive, IsString, IsIn } from 'class-validator';
import { Type } from 'class-transformer';

export class PaginationDto {
  @IsOptional() @Type(() => Number) @IsPositive() page?: number = 1;
  @IsOptional() @Type(() => Number) @IsPositive() limit?: number = 20;
  @IsOptional() @IsString() sortBy?: string;
  @IsOptional() @IsIn(['asc', 'desc']) order?: 'asc' | 'desc' = 'asc';
}
```

## Prisma Module
```typescript
// prisma/prisma.module.ts
import { Global, Module } from '@nestjs/common';
import { PrismaService } from './prisma.service';
@Global()
@Module({ providers: [PrismaService], exports: [PrismaService] })
export class PrismaModule {}

// prisma/prisma.service.ts
import { Injectable, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { PrismaClient } from '@prisma/client';
@Injectable()
export class PrismaService extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  async onModuleInit() { await this.$connect(); }
  async onModuleDestroy() { await this.$disconnect(); }
}
```

REF_NESTJS_HEREDOC

cat > .claude/skills/supabase-transpile/references/jsonb-handling.md << 'REF_JSONB_HEREDOC'
# JSONB: PostgreSQL → SQL Server

## Prisma Schema
```prisma
// ❌ Não funciona com SQL Server
metadata Json

// ✅ Correto
metadata String @db.NVarChar(Max) @map("metadata")
```

## Service — Read
```typescript
async findOne(id: string) {
  const record = await this.prisma.entity.findUnique({ where: { id } });
  return { ...record, metadata: record.metadata ? JSON.parse(record.metadata) : null };
}
```

## Service — Write
```typescript
async create(dto: CreateEntityDto) {
  return this.prisma.entity.create({
    data: { ...dto, metadata: dto.metadata ? JSON.stringify(dto.metadata) : null },
  });
}
```

## Quando migrar para colunas dedicadas
- Campo usado em WHERE frequentemente → coluna dedicada
- Estrutura fixa e conhecida → colunas dedicadas
- Estrutura variável (metadata) → manter NVARCHAR(MAX) + parse
- Grande (>1MB) → tabela auxiliar

REF_JSONB_HEREDOC
}

# ── Agent Skill 2/3: frontend-cleanup ──
generate_skill_cleanup() {
cat > .claude/skills/frontend-cleanup/SKILL.md << 'SKILL_CLEANUP_HEREDOC'
---
name: lovable-frontend-cleanup
description: "Refatora código React gerado pelo Lovable para padrões de produção Befly. Decompõe componentes monolíticos (>200 linhas), extrai lógica de negócio para custom hooks, substitui chamadas diretas ao Supabase pelo adapter pattern (api-client), move valores hardcoded para constantes/config, e aplica boas práticas de React (separação de concerns, memoização, error boundaries). Use este skill quando: o usuário mencionar código do Lovable, cleanup de frontend, refatorar componente React, extrair hooks, remover Supabase do frontend, componente muito grande, ou preparar frontend para produção. Também usar quando o usuário colar código React com imports de @supabase/supabase-js ou chamadas supabase.from()."
---

# Lovable → Production Frontend Cleanup

Refatora código React gerado pelo Lovable para padrões de produção.
O Lovable gera código funcional mas com padrões que não escalam: componentes monolíticos, lógica de negócio misturada com UI, chamadas diretas ao Supabase, e valores hardcoded.

## Workflow

Executar as 6 fases na ordem para cada componente.

---

## Fase 1: Análise e Decomposição de Componente

### Regra de ouro
- Componente com **>200 linhas** → deve ser decomposto
- Componente com **>3 useState** para lógica de negócio → extrair custom hook
- Componente com **>2 useMemo de cálculo** → extrair para hook ou util

### Padrão de decomposição

```
# ANTES (Lovable gera)
PreSaleForm.tsx                    ← 600+ linhas, tudo junto

# DEPOIS (produção)
components/
  pre-sale/
    PreSaleForm.tsx                ← orquestrador ~80 linhas
    PackageSelector.tsx            ← seleção de pacote
    DateRangePicker.tsx            ← seleção de datas
    ChildrenManager.tsx            ← gestão de crianças
    RoomAllocator.tsx              ← alocação de quartos
    PriceSummary.tsx               ← memória de cálculo
    CommissionBreakdown.tsx        ← comissão e repasse
hooks/
  usePreSaleForm.ts               ← estado + lógica do formulário
  usePackages.ts                  ← fetch e seleção de pacotes
  usePriceCalculation.ts          ← toda a lógica de cálculo
  useRoomAllocation.ts            ← lógica de quartos
constants/
  pricing.ts                      ← taxas, rates, percentuais
  dates.ts                        ← ranges de data permitidos
types/
  pre-sale.ts                     ← interfaces e schemas zod
services/
  api-client.ts                   ← adapter Supabase ↔ API
  pre-sale.service.ts             ← chamadas de API de pré-venda
```

### Critérios de split

| Sinal no código | Ação |
|---|---|
| IIFE dentro do JSX `{(() => { ... })()}` | Extrair para componente filho |
| `useState` + `useEffect` para fetch | Extrair para custom hook |
| `useMemo` com >10 linhas de lógica | Extrair para hook ou função utilitária |
| Objeto de constantes (rates, configs) | Mover para `constants/` |
| Interface/type/schema zod | Mover para `types/` |
| Chamadas `supabase.from()` | Mover para `services/` com adapter |

---

## Fase 2: Supabase → API Client (Adapter Pattern)

### O que buscar

```bash
# Encontrar todos os arquivos com chamadas Supabase
grep -rn --include="*.ts" --include="*.tsx" \
  -E "(supabase\.|from\(|\.select\(|\.insert\(|\.update\(|\.delete\(|\.eq\(|\.single\()" \
  src/ --exclude-dir=node_modules
```

### Padrão de conversão

```typescript
// ❌ ANTES — Lovable gera chamada direta
import { supabase } from "@/integrations/supabase/client";

useEffect(() => {
  supabase
    .from("packages")
    .select("*")
    .eq("is_active", true)
    .order("departure_date")
    .then(({ data }) => {
      if (data) setPackages(data);
    });
}, []);

// ✅ DEPOIS — Adapter pattern
import { apiClient } from "@/services/api-client";

useEffect(() => {
  apiClient.packages.listActive()
    .then(setPackages)
    .catch((err) => toast.error("Erro ao carregar pacotes"));
}, []);
```

### Estrutura do api-client.ts

```typescript
// services/api-client.ts
import { supabaseClient } from "@/integrations/supabase/client";
import { httpClient } from "./http-client";

const mode = import.meta.env.VITE_API_MODE; // "supabase" | "api"

// Helper para trocar implementação por ambiente
function createClient<T>(
  supabaseImpl: () => Promise<T>,
  apiImpl: () => Promise<T>
): () => Promise<T> {
  return mode === "supabase" ? supabaseImpl : apiImpl;
}

export const apiClient = {
  packages: {
    listActive: createClient(
      // Supabase (prototipação)
      async () => {
        const { data, error } = await supabaseClient
          .from("packages")
          .select("*")
          .eq("is_active", true)
          .order("departure_date");
        if (error) throw error;
        return data;
      },
      // API real (produção)
      async () => httpClient.get("/packages?active=true")
    ),
  },

  preSales: {
    create: createClient(
      async (payload: CreatePreSaleDto) => {
        const { data, error } = await supabaseClient
          .from("pre_sales")
          .insert(payload)
          .select("id")
          .single();
        if (error) throw error;
        return data;
      },
      async (payload: CreatePreSaleDto) =>
        httpClient.post("/pre-sales", payload)
    ),
  },
};
```

### Regras de conversão Supabase → apiClient

| Supabase | apiClient method |
|---|---|
| `.from("X").select("*")` | `apiClient.X.list()` |
| `.from("X").select("*").eq("field", val)` | `apiClient.X.listBy(field, val)` |
| `.from("X").select("*").single()` | `apiClient.X.getById(id)` |
| `.from("X").insert({...})` | `apiClient.X.create(dto)` |
| `.from("X").update({...}).eq("id", id)` | `apiClient.X.update(id, dto)` |
| `.from("X").delete().eq("id", id)` | `apiClient.X.delete(id)` |

---

## Fase 3: Extrair Lógica de Negócio para Hooks

### Regra
Toda lógica que NÃO é diretamente "como renderizar" deve sair do componente.

### Sinais de lógica de negócio no componente

1. **Cálculos financeiros** — preços, comissões, descontos
2. **Validações de regra de negócio** — idade de criança, capacidade de quartos
3. **Transformações de dados** — formatar datas, agrupar pacotes por nome
4. **Estado complexo** — múltiplos useState interdependentes
5. **Side effects de negócio** — recalcular quando X muda

### Padrão de extração

```typescript
// ❌ ANTES — 15 estados e 8 useMemo dentro do componente
export default function PreSaleForm() {
  const [packages, setPackages] = useState([]);
  const [checkinDate, setCheckinDate] = useState();
  const [checkoutDate, setCheckoutDate] = useState();
  // ... mais 12 estados
  
  const calculatedTotal = useMemo(() => {
    // 60 linhas de cálculo financeiro
  }, [deps]);
}

// ✅ DEPOIS — hook encapsula toda a lógica
export default function PreSaleForm() {
  const {
    form,
    packages,
    selectedPackage,
    dates: { checkinDate, checkoutDate, setCheckinDate, setCheckoutDate },
    rooms: { totalRooms, roomsInsufficient, suggestedRooms },
    children: { childrenBirthdays, addChild, removeChild },
    pricing: { calculatedTotal, formatUsd },
    submit: { onSubmit, submitting },
  } = usePreSaleForm({ onSuccess });

  // Componente só faz render — zero lógica
  return <Form>...</Form>;
}
```

### Estrutura típica de um custom hook extraído

```typescript
// hooks/usePriceCalculation.ts
import { useMemo } from "react";
import { EXTRA_NIGHT_RATES, DISCOUNT_RATES } from "@/constants/pricing";
import type { Package, RoomAllocation } from "@/types/pre-sale";

interface PriceCalculationInput {
  selectedPackage: Package | null;
  adultsCount: number;
  childrenCount: number;
  rooms: RoomAllocation;
  checkinDate?: Date;
  checkoutDate?: Date;
  earlyCheckin: boolean;
  lateCheckout: boolean;
}

export function usePriceCalculation(input: PriceCalculationInput) {
  const calculatedTotal = useMemo(() => {
    if (!input.selectedPackage) return null;
    // ... lógica de cálculo (extraída do componente)
  }, [/* deps explícitas */]);

  const formatUsd = (value: number) =>
    value.toLocaleString("pt-BR", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

  return { calculatedTotal, formatUsd };
}
```

---

## Fase 4: Mover Constantes e Tipos

### Constantes hardcoded → constants/

```typescript
// ❌ ANTES — hardcoded dentro do componente
const EXTRA_NIGHT_RATES: Record<number, { single: number; double: number }> = {
  4: { single: 700, double: 425 },
  5: { single: 950, double: 550 },
};
const DISCOUNT_RATES: Record<number, number> = { 4: 350, 5: 450 };

// ✅ DEPOIS — constants/pricing.ts
export const EXTRA_NIGHT_RATES = { ... } as const;
export const DISCOUNT_RATES = { ... } as const;
export const COMMISSION_RATE = 0.25;
export const TICKET_ADVANCE_PER_PAX = 600;
```

### Tipos e schemas → types/

```typescript
// ❌ ANTES — interface e schema dentro do componente
interface Package { ... }
const formSchema = z.object({ ... });

// ✅ DEPOIS — types/pre-sale.ts
export interface Package { ... }
export const preSaleFormSchema = z.object({ ... });
export type PreSaleFormData = z.infer<typeof preSaleFormSchema>;
export interface CreatePreSaleDto { ... } // payload da API
```

---

## Fase 5: Padrões React de Produção

### 5.1 Nunca useState dentro de render props

```typescript
// ❌ LOVABLE FAZ ISSO — useState dentro do render do FormField
<FormField
  render={({ field }) => {
    const [display, setDisplay] = useState(String(field.value));
    // ILEGAL: Hook dentro de callback condicional
  }}
/>

// ✅ CORRETO — extrair para componente separado
function NumericInput({ field }: { field: ControllerRenderProps }) {
  const [display, setDisplay] = useState(String(field.value ?? ""));
  useEffect(() => { setDisplay(String(field.value ?? "")); }, [field.value]);
  return (
    <Input
      type="text"
      inputMode="numeric"
      value={display}
      onChange={(e) => setDisplay(e.target.value.replace(/[^0-9]/g, ""))}
      onBlur={() => { const v = parseInt(display) || 0; field.onChange(v); setDisplay(String(v)); }}
    />
  );
}
```

### 5.2 Nunca IIFE no JSX

```typescript
// ❌ LOVABLE FAZ ISSO — IIFE {(() => { ... })()}
{(() => {
  const getDisplayName = (name: string) => ...;
  const nameSet = new Set<string>();
  // 50 linhas de lógica
  return <Select>...</Select>;
})()}

// ✅ CORRETO — componente separado
<PackageSelector
  packages={packages}
  selectedName={selectedPackageName}
  onNameChange={setSelectedPackageName}
  onPackageChange={(id) => form.setValue("package_id", id)}
/>
```

### 5.3 Error boundaries e loading states

```typescript
// ❌ LOVABLE NÃO GERA — sem tratamento de erro no fetch
useEffect(() => {
  supabase.from("packages").select("*").then(({ data }) => {
    if (data) setPackages(data);
  });
}, []);

// ✅ CORRETO — loading, error, retry
const { data: packages, isLoading, error, refetch } = usePackages();

if (isLoading) return <Skeleton />;
if (error) return <ErrorCard message={error.message} onRetry={refetch} />;
```

### 5.4 Cálculos financeiros nunca no frontend

```typescript
// ⚠️ ATENÇÃO: Lovable coloca toda a lógica de preço no componente React.
// Em produção, o cálculo de preço DEVE ser feito no backend.
// O frontend pode exibir um preview, mas o valor final vem da API.

// Frontend: preview (pode divergir)
const previewTotal = usePriceCalculation(inputs);

// Backend: valor oficial (source of truth)
const { data: confirmedTotal } = await apiClient.preSales.calculatePrice(inputs);
```

---

## Fase 6: Checklist de Qualidade

Após refatorar, verificar cada item:

### Estrutura
- [ ] Nenhum componente com >200 linhas
- [ ] Nenhum useState para lógica de negócio dentro do componente principal
- [ ] Nenhuma IIFE `{(() => {})()}` no JSX
- [ ] Nenhum useState/useEffect dentro de render props/callbacks
- [ ] Tipos e interfaces em `types/`
- [ ] Constantes em `constants/`

### Supabase
- [ ] Zero imports de `@supabase/supabase-js` em componentes
- [ ] Zero chamadas `supabase.from()` em componentes
- [ ] Todas as chamadas passam pelo `apiClient`
- [ ] `apiClient` usa adapter pattern (supabase vs api por env)

### Qualidade
- [ ] Loading states em todos os fetches
- [ ] Error handling em todas as chamadas assíncronas
- [ ] Toast de erro com mensagem útil (não genérica)
- [ ] Formulários validados com zod (já feito pelo Lovable)
- [ ] Memoização apenas onde necessário (useMemo para cálculos caros)

### Segurança
- [ ] Nenhuma API key/secret no código frontend
- [ ] Valores financeiros finais calculados no backend
- [ ] Inputs sanitizados antes de enviar para API
- [ ] Nenhum `dangerouslySetInnerHTML`

---

## Regras do Agent

1. **Preservar funcionalidade** — a refatoração não pode mudar o comportamento visível
2. **Manter o design** — o visual/CSS/Tailwind do Lovable é mantido intacto
3. **Incremental** — refatorar um componente por vez, testar, seguir para o próximo
4. **Comentar decisões** — quando mover lógica de negócio para hook, comentar a motivação
5. **Não reescrever do zero** — extrair e reorganizar, não recriar
6. **Compatível com Lovable** — se o PO precisa continuar iterando no Lovable, manter o adapter pattern funcionando com VITE_API_MODE=supabase

SKILL_CLEANUP_HEREDOC

cat > .claude/skills/frontend-cleanup/references/api-client-template.ts << 'REF_APICLIENT_HEREDOC'
// services/api-client.ts
// Adapter pattern: mesma interface, backend intercambiável via env
// VITE_API_MODE=supabase → Lovable/prototipação
// VITE_API_MODE=api      → NestJS produção

import { supabase } from "@/integrations/supabase/client";
import { httpClient } from "./http-client";
import type { Package, CreatePreSaleDto } from "@/types/pre-sale";

const mode = import.meta.env.VITE_API_MODE ?? "supabase";

function dual<TArgs extends unknown[], TResult>(
  supabaseImpl: (...args: TArgs) => Promise<TResult>,
  apiImpl: (...args: TArgs) => Promise<TResult>,
): (...args: TArgs) => Promise<TResult> {
  return mode === "supabase" ? supabaseImpl : apiImpl;
}

export const apiClient = {
  packages: {
    listActive: dual<[], Package[]>(
      // Supabase (prototipação Lovable)
      async () => {
        const { data, error } = await supabase
          .from("packages")
          .select("*")
          .eq("is_active", true)
          .order("departure_date");
        if (error) throw new Error(error.message);
        return (data ?? []) as Package[];
      },
      // API NestJS (produção)
      async () => httpClient.get<Package[]>("/packages?active=true"),
    ),
  },

  preSales: {
    create: dual<[CreatePreSaleDto], { id: string }>(
      async (payload) => {
        const { data, error } = await supabase
          .from("pre_sales")
          .insert(payload)
          .select("id")
          .single();
        if (error) throw new Error(error.message);
        return data as { id: string };
      },
      async (payload) => httpClient.post<{ id: string }>("/pre-sales", payload),
    ),
  },
};

REF_APICLIENT_HEREDOC

cat > .claude/skills/frontend-cleanup/references/hook-extraction-example.ts << 'REF_HOOK_HEREDOC'
// hooks/usePriceCalculation.ts
// Extraído: toda a lógica de cálculo de preço que estava inline no PreSaleForm
// ~120 linhas de useMemo movidas para hook dedicado

import { useMemo } from "react";
import { EXTRA_NIGHT_RATES, DISCOUNT_RATES } from "@/constants/pricing";
import type { Package, PriceBreakdown } from "@/types/pre-sale";

interface PriceCalculationInput {
  selectedPackage: Package | null;
  adultsCount: number;
  childrenCount: number;
  roomsDoubleCouple: number;
  roomsDoubleSingle: number;
  roomsSingle: number;
  checkinDate?: Date;
  checkoutDate?: Date;
  earlyCheckin: boolean;
  lateCheckout: boolean;
}

/** Parse "YYYY-MM-DD" sem timezone offset */
function parseDateSafe(d: string): Date {
  const [y, m, day] = d.split("-").map(Number);
  return new Date(y, m - 1, day);
}

function daysBetween(a: Date, b: Date): number {
  return Math.round((b.getTime() - a.getTime()) / (1000 * 60 * 60 * 24));
}

export function usePriceCalculation(input: PriceCalculationInput): PriceBreakdown | null {
  return useMemo(() => {
    const { selectedPackage: pkg } = input;
    if (!pkg) return null;

    // Distribuição de pax em quartos
    const doubleSpots = (input.roomsDoubleCouple + input.roomsDoubleSingle) * 2;
    const childrenInDouble = Math.min(input.childrenCount, doubleSpots);
    const adultsInDoubleActual = Math.min(input.adultsCount, doubleSpots - childrenInDouble);
    const adultsInSingleActual = input.roomsSingle;

    // Preço base por tipo de acomodação
    const adultDoubleCost = adultsInDoubleActual * pkg.price_double_adult;
    const childDoubleCost = childrenInDouble * pkg.price_double_child;
    const singleCost = adultsInSingleActual * pkg.price_single;
    const basePrice = adultDoubleCost + childDoubleCost + singleCost;

    // Diárias extras / desconto
    let extraNightsCost = 0;
    let discountAmount = 0;
    let extraNightsCount = 0;
    let discountNightsCount = 0;
    let extraDoubleRate = 0;
    let extraSingleRate = 0;
    let discountPerPax = 0;

    if (
      input.checkinDate &&
      input.checkoutDate &&
      pkg.default_checkin_date &&
      pkg.default_checkout_date
    ) {
      const defaultCheckin = parseDateSafe(pkg.default_checkin_date);
      const defaultCheckout = parseDateSafe(pkg.default_checkout_date);
      const defaultNights = daysBetween(defaultCheckin, defaultCheckout);
      const selectedNights = daysBetween(input.checkinDate, input.checkoutDate);
      const diff = selectedNights - defaultNights;

      const rates = EXTRA_NIGHT_RATES[pkg.stars];

      if (diff > 0 && rates) {
        extraNightsCount = diff;
        extraDoubleRate = rates.double;
        extraSingleRate = rates.single;
        const paxInDouble = adultsInDoubleActual + childrenInDouble;
        extraNightsCost =
          extraNightsCount * (paxInDouble * rates.double + adultsInSingleActual * rates.single);
      } else if (diff < 0) {
        const isFinais = pkg.name.toLowerCase().includes("finais");
        if (!isFinais) {
          discountNightsCount = Math.min(1, Math.abs(diff));
          discountPerPax = DISCOUNT_RATES[pkg.stars] ?? 0;
          const totalPaxForDiscount = adultsInDoubleActual + childrenInDouble + adultsInSingleActual;
          discountAmount = discountNightsCount * discountPerPax * totalPaxForDiscount;
        }
      }
    }

    // Early check-in / Late checkout (cada = 1 diária extra)
    let earlyCheckinCost = 0;
    let lateCheckoutCost = 0;
    const rates = EXTRA_NIGHT_RATES[pkg.stars];
    if (rates) {
      const paxInDouble = adultsInDoubleActual + childrenInDouble;
      const oneNightCost = paxInDouble * rates.double + adultsInSingleActual * rates.single;
      if (input.earlyCheckin) earlyCheckinCost = oneNightCost;
      if (input.lateCheckout) lateCheckoutCost = oneNightCost;
    }

    const total = Math.max(
      0,
      basePrice + extraNightsCost - discountAmount + earlyCheckinCost + lateCheckoutCost,
    );

    return {
      basePrice,
      extraNightsCost,
      discountAmount,
      earlyCheckinCost,
      lateCheckoutCost,
      total,
      adultsInDoubleActual,
      childrenInDouble,
      adultsInSingleActual,
      adultDoubleCost,
      childDoubleCost,
      singleCost,
      extraNightsCount,
      discountNightsCount,
      extraDoubleRate,
      extraSingleRate,
      discountPerPax,
      pkg,
    };
  }, [
    input.selectedPackage,
    input.adultsCount,
    input.childrenCount,
    input.roomsDoubleCouple,
    input.roomsDoubleSingle,
    input.roomsSingle,
    input.checkinDate,
    input.checkoutDate,
    input.earlyCheckin,
    input.lateCheckout,
  ]);
}

/** Formata valor em USD com separador brasileiro */
export function formatUsd(value: number): string {
  return value.toLocaleString("pt-BR", {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}

REF_HOOK_HEREDOC

cat > .claude/skills/frontend-cleanup/references/numeric-input-fix.tsx << 'REF_NUMERIC_HEREDOC'
// components/ui/NumericInput.tsx
// FIX: Lovable coloca useState dentro do render callback do FormField.
// Isso viola a regra de hooks do React (hooks não podem ser condicionais).
// Este componente encapsula o padrão "display string ↔ numeric value"
// de forma segura como componente separado.

import { useState, useEffect } from "react";
import { Input } from "@/components/ui/input";

interface NumericInputProps {
  value: number;
  onChange: (value: number) => void;
  min?: number;
  placeholder?: string;
  className?: string;
}

export function NumericInput({
  value,
  onChange,
  min = 0,
  placeholder,
  className,
}: NumericInputProps) {
  const [display, setDisplay] = useState(String(value ?? ""));

  // Sync quando o valor externo muda (ex: form.setValue)
  useEffect(() => {
    if (String(value) !== display) {
      setDisplay(String(value));
    }
  }, [value]);

  return (
    <Input
      type="text"
      inputMode="numeric"
      value={display}
      placeholder={placeholder}
      className={className}
      onChange={(e) => setDisplay(e.target.value.replace(/[^0-9]/g, ""))}
      onBlur={() => {
        const parsed = parseInt(display) || min;
        const clamped = Math.max(min, parsed);
        onChange(clamped);
        setDisplay(String(clamped));
      }}
    />
  );
}

REF_NUMERIC_HEREDOC

cat > .claude/skills/frontend-cleanup/references/lovable-project-prompt.md << 'REF_PROMPT_HEREDOC'
# Lovable Project Rules — Befly Engineering

Você está gerando código para um projeto profissional de produção. Siga estas regras rigorosamente em todo código que gerar.

---

## 1. Arquitetura de Componentes

- **Máximo 200 linhas por componente.** Se passar, decomponha em componentes filhos.
- **Nunca** use IIFE no JSX (`{(() => { ... })()}`). Se precisa de lógica condicional, crie um componente filho separado.
- **Nunca** use `useState` ou `useEffect` dentro de `render` callbacks de FormField, ou qualquer callback. Hooks só podem ser usados no top-level do componente.
- Para inputs numéricos com display formatado, crie um componente `NumericInput` separado com o estado interno.

### Estrutura de pastas

```
src/
  components/
    feature-name/
      FeatureName.tsx          ← componente principal (orquestrador)
      SubComponentA.tsx        ← pedaço do form/UI
      SubComponentB.tsx
  hooks/
    useFeatureName.ts          ← lógica de negócio + estado
  services/
    api-client.ts              ← chamadas de API
  types/
    feature-name.ts            ← interfaces, types, schemas zod
  constants/
    feature-name.ts            ← valores fixos, rates, configs
```

---

## 2. Acesso a Dados (API Client)

**Nunca** importe `supabase` diretamente nos componentes. Todas as chamadas devem passar por um service layer.

### Padrão obrigatório

```typescript
// ✅ CORRETO — sempre usar service
// services/api-client.ts
import { supabase } from "@/integrations/supabase/client";

export const apiClient = {
  packages: {
    listActive: async () => {
      const { data, error } = await supabase
        .from("packages")
        .select("*")
        .eq("is_active", true)
        .order("departure_date");
      if (error) throw new Error(error.message);
      return data ?? [];
    },
  },
  // ... demais entidades
};
```

```typescript
// ✅ CORRETO — componente usa service, nunca supabase direto
import { apiClient } from "@/services/api-client";

function MyComponent() {
  useEffect(() => {
    apiClient.packages.listActive()
      .then(setPackages)
      .catch((err) => toast.error("Erro ao carregar pacotes"));
  }, []);
}
```

```typescript
// ❌ PROIBIDO — import direto do supabase em componente
import { supabase } from "@/integrations/supabase/client";
supabase.from("packages").select("*").then(...);
```

---

## 3. Lógica de Negócio

**Toda lógica que não é "como renderizar" deve ficar em custom hooks.**

### O que vai em hooks

- Cálculos financeiros (preços, comissões, descontos)
- Validações de regra de negócio (idade, capacidade, limites)
- Transformações de dados (agrupar, filtrar, formatar)
- Estado complexo (múltiplos useState que dependem um do outro)
- Fetch de dados + loading/error states

### Padrão

```typescript
// hooks/useFeatureName.ts
export function useFeatureName() {
  const [data, setData] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  // ... lógica

  return { data, isLoading, error, /* métodos */ };
}

// components/FeatureName.tsx
export default function FeatureName() {
  const { data, isLoading, error } = useFeatureName();
  
  if (isLoading) return <Skeleton />;
  if (error) return <p>Erro: {error}</p>;
  
  return <div>{/* apenas render */}</div>;
}
```

---

## 4. Constantes e Tipos

**Nunca** defina constantes numéricas, taxas, percentuais ou configurações dentro de componentes.

```typescript
// ✅ constants/pricing.ts
export const COMMISSION_RATE = 0.25;
export const TICKET_ADVANCE_PER_PAX = 600;
export const EXTRA_NIGHT_RATES = { 4: { single: 700, double: 425 } } as const;
```

**Nunca** defina interfaces ou schemas zod dentro de componentes. 

```typescript
// ✅ types/pre-sale.ts
export interface Package { id: string; name: string; /* ... */ }
export const formSchema = z.object({ /* ... */ });
export type FormData = z.infer<typeof formSchema>;
```

---

## 5. Error Handling e Loading States

**Todo fetch deve ter:**
1. Estado de loading (mostrar skeleton ou spinner)
2. Tratamento de erro (toast com mensagem útil)
3. Estado vazio (mensagem quando não há dados)

```typescript
// ✅ Padrão mínimo para todo fetch
const [data, setData] = useState([]);
const [isLoading, setIsLoading] = useState(true);
const [error, setError] = useState<string | null>(null);

useEffect(() => {
  setIsLoading(true);
  apiClient.entity.list()
    .then(setData)
    .catch((err) => {
      setError(err.message);
      toast.error("Erro ao carregar dados");
    })
    .finally(() => setIsLoading(false));
}, []);
```

---

## 6. Formulários

- Usar `react-hook-form` + `zod` (você já faz isso, continue).
- Schema zod sempre em arquivo `types/` separado.
- Para campos numéricos que precisam de display string: criar componente `NumericInput` e usá-lo, **nunca** colocar useState dentro do render callback do FormField.
- Validações de negócio (ex: idade de criança) ficam em hook, não no componente.

---

## 7. Nomenclatura

| Tipo | Padrão | Exemplo |
|------|--------|---------|
| Componente | PascalCase | `PreSaleForm.tsx` |
| Hook | camelCase com "use" | `usePackages.ts` |
| Service | kebab-case | `api-client.ts` |
| Tipo/Interface | PascalCase | `Package`, `FormData` |
| Constante | UPPER_SNAKE_CASE | `COMMISSION_RATE` |
| Schema zod | camelCase + "Schema" | `preSaleFormSchema` |

---

## 8. O que NUNCA fazer

1. ❌ `{(() => { ... })()}` — IIFE no JSX
2. ❌ `useState` dentro de render callback / map / condicional
3. ❌ `import { supabase }` em componentes — usar `apiClient`
4. ❌ Constantes numéricas hardcoded (magic numbers)
5. ❌ Componente com mais de 200 linhas
6. ❌ Fetch sem error handling
7. ❌ Interface/type definido dentro do componente
8. ❌ `console.log` em código de produção
9. ❌ `any` como tipo — sempre tipar explicitamente
10. ❌ Lógica de cálculo financeiro diretamente no componente

REF_PROMPT_HEREDOC

cat > .claude/skills/frontend-cleanup/references/analysis-example.md << 'REF_ANALYSIS_HEREDOC'
# Análise: PreSaleForm.tsx (Lovable → Produção)

## Resumo

| Métrica | Antes (Lovable) | Depois (Produção) |
|---|---|---|
| Linhas no componente principal | ~600 | ~120 |
| Arquivos | 1 | 12 |
| useState no componente | 8 | 0 (delegado a hooks) |
| useMemo no componente | 4 | 0 (delegado a hooks) |
| Imports de supabase | 1 direto | 0 (via apiClient) |
| Constantes hardcoded | 5 | 0 (em constants/) |
| Violações de hooks React | 3 | 0 |
| Error handling em fetches | 0 | 3 |
| Loading states | 0 | 2 |

---

## Problemas Encontrados e Correções

### CRITICAL: useState dentro de render callback (3 ocorrências)

**Linhas:** ~380, ~430, ~460 (cada FormField de quarto)

```tsx
// ❌ Lovable gera isso — VIOLA regra de hooks React
<FormField
  render={({ field }) => {
    const [display, setDisplay] = useState(String(field.value));
    //     ^^^^^^^^ Hook condicional! React pode crashar.
```

**Fix:** Extraído para `<NumericInput>` — componente que encapsula o padrão.

---

### CRITICAL: IIFE no JSX (2 ocorrências)

**Linhas:** ~270-330 (PackageSelector), ~340-400 (DateRangePicker)

```tsx
// ❌ Lovable gera blocos {(() => { ... })()} com 60+ linhas
{(() => {
  const getDisplayName = (name: string) => ...;
  const nameSet = new Set<string>();
  packages.forEach((p) => nameSet.add(...));
  const uniqueNames = [...nameSet].sort();
  const filteredByName = selectedPackageName ? ... : [];
  return (
    <>
      <Select>...</Select>
      {selectedPackageName && <Select>...</Select>}
    </>
  );
})()}
```

**Fix:** Lógica movida para `usePackages()` hook, JSX para `<PackageSelector>`.

---

### HIGH: Supabase direto no componente

**Linha:** ~135

```tsx
// ❌ Import direto e chamada inline
import { supabase } from "@/integrations/supabase/client";

useEffect(() => {
  supabase
    .from("packages")
    .select("*")
    .eq("is_active", true)
    .then(({ data }) => { if (data) setPackages(data); });
}, []);
```

**Fix:** Chamadas movidas para `apiClient.packages.listActive()` com adapter pattern.

---

### HIGH: Cálculo financeiro no frontend (~120 linhas)

**Linhas:** ~170-290

Toda a lógica de pricing (base, extras, desconto, early/late) está em um `useMemo` dentro do componente. Isso é:
1. Duplicação — o backend também precisa calcular (source of truth)
2. Risco — usuário pode manipular via DevTools
3. Manutenção — mudança de regra exige deploy de frontend E backend

**Fix:** Extraído para `usePriceCalculation()` hook. Em produção, o cálculo final deve vir do backend via `apiClient.preSales.calculatePrice()`.

---

### HIGH: Zero error handling nos fetches

**Linha:** ~135

```tsx
// ❌ Se o fetch falhar, nada acontece — usuário vê lista vazia
.then(({ data }) => { if (data) setPackages(data); });
```

**Fix:** `usePackages()` retorna `{ isLoading, error, refetch }` para tratamento adequado.

---

### MEDIUM: Constantes hardcoded no componente

**Linhas:** ~155-165

```tsx
// ❌ Magic numbers espalhados
const EXTRA_NIGHT_RATES = { 4: { single: 700, double: 425 }, ... };
const DISCOUNT_RATES = { 4: 350, 5: 450 };
// ... e 0.25 (comissão), 600 (ticket advance), 141 (idade max)
```

**Fix:** Movido para `constants/pricing.ts` com nomes semânticos e comentários.

---

### MEDIUM: Interfaces e schemas Zod inline

**Linhas:** ~30-65

```tsx
// ❌ Interface Package + formSchema dentro do componente
interface Package { ... }
const formSchema = z.object({ ... });
```

**Fix:** Movido para `types/pre-sale.ts`, exportado para reuso em hooks e services.

---

### LOW: Componente monolítico de 600 linhas

O componente faz tudo: fetch, cálculo, validação, render de 8 seções diferentes.

**Fix:** Decomposto em:

```
components/pre-sale/
  PreSaleForm.tsx          ← orquestrador (~120 linhas)
  PackageSelector.tsx      ← 2 dropdowns (nome + estrelas)
  DateRangePicker.tsx      ← calendário com range
  ChildrenManager.tsx      ← adicionar/remover crianças
  RoomAllocator.tsx        ← 3 inputs de quarto + validações
  PriceSummary.tsx         ← memória de cálculo
  CommissionBreakdown.tsx  ← comissão + repasse

hooks/
  usePackages.ts           ← fetch + seleção
  usePriceCalculation.ts   ← toda a lógica de preço
```

---

## Estrutura Final

```
src/
├── components/
│   ├── pre-sale/
│   │   ├── PreSaleForm.tsx           ← ~120 linhas
│   │   ├── PackageSelector.tsx
│   │   ├── DateRangePicker.tsx
│   │   ├── ChildrenManager.tsx
│   │   ├── RoomAllocator.tsx
│   │   ├── PriceSummary.tsx
│   │   └── CommissionBreakdown.tsx
│   └── ui/
│       └── NumericInput.tsx          ← fix do hook violation
├── hooks/
│   ├── usePackages.ts
│   └── usePriceCalculation.ts
├── services/
│   ├── api-client.ts                 ← adapter Supabase ↔ API
│   └── http-client.ts
├── constants/
│   └── pricing.ts
└── types/
    └── pre-sale.ts
```

---

## Compatibilidade com Lovable

O PO pode continuar iterando no Lovable normalmente. Quando o DEV roda `npm run lovable:sync`, o diff é aplicado sobre `apps/frontend/`. O adapter pattern garante que:

- Com `VITE_API_MODE=supabase` → tudo funciona com o backend do Lovable
- Com `VITE_API_MODE=api` → tudo aponta para NestJS de produção
- O PO nunca precisa saber que o backend mudou

REF_ANALYSIS_HEREDOC
}

# ── Agent Skill 3/3: security-review ──
generate_skill_security() {
cat > .claude/skills/security-review/SKILL.md << 'SKILL_SECURITY_HEREDOC'
---
name: security-review
description: "Revisa e corrige problemas de segurança em projetos Node.js/TypeScript (NestJS, React, Next.js). Detecta e faz fix automático de: secrets vazados em código e envs, código inseguro (SQL injection, XSS, SSRF, path traversal, insecure auth), pacotes desatualizados com CVEs, configurações inseguras de CORS/headers/cookies, e permissões excessivas. Use este skill sempre que o usuário mencionar: segurança, security review, audit, vulnerabilidade, CVE, secret leak, env exposto, código inseguro, npm audit, dependências desatualizadas, pentest, OWASP, hardening, ou qualquer variação de 'revisar segurança do projeto'. Também usar quando o usuário pedir para preparar um projeto para produção ou fazer um checklist pré-deploy."
---

# Security Review & Auto-Fix Agent

Revisa projetos Node.js/TypeScript em busca de vulnerabilidades de segurança e aplica correções automaticamente quando seguro, ou gera relatório com recomendações quando a correção exige decisão humana.

## Workflow

Executar as 5 fases na ordem. Cada fase gera achados categorizados por severidade:
- **CRITICAL** → Fix automático obrigatório (secrets expostos, injeções confirmadas)
- **HIGH** → Fix automático quando possível, senão recomendação com código
- **MEDIUM** → Recomendação com código de exemplo
- **LOW** → Informativo no relatório

---

## Fase 1: Secrets & Environment Variables

### O que buscar

1. **Secrets hardcoded no código-fonte**
   - Strings que parecem API keys, tokens, passwords, connection strings
   - Patterns: `/[A-Za-z0-9_-]{20,}/` em assignments suspeitos
   - Palavras-chave: `password`, `secret`, `token`, `key`, `apiKey`, `api_key`, `connectionString`, `DATABASE_URL`, `JWT_SECRET`, `PRIVATE_KEY`, `AWS_`, `AZURE_`, `SUPABASE_`, `OPENAI_`
   
2. **Arquivos .env commitados no repositório**
   - Verificar se `.env`, `.env.local`, `.env.production` estão no `.gitignore`
   - Verificar histórico git: `git log --all --full-history -- "*.env*"`
   
3. **Secrets em arquivos de configuração**
   - `docker-compose.yml` com passwords inline
   - `azure-pipelines.yml` com secrets não mascarados
   - `package.json` scripts com tokens

4. **.env.example desatualizado ou ausente**
   - Comparar variáveis do .env real com .env.example
   - Garantir que .env.example existe com placeholders

### Comandos de detecção

```bash
# Buscar secrets hardcoded
grep -rn --include="*.ts" --include="*.tsx" --include="*.js" --include="*.json" --include="*.yml" --include="*.yaml" \
  -E "(password|secret|token|apiKey|api_key|private_key|DATABASE_URL|JWT_SECRET)\s*[:=]\s*['\"][^'\"]{8,}" \
  . --exclude-dir=node_modules --exclude-dir=.git

# Verificar .env no gitignore
grep -q "\.env" .gitignore && echo "OK" || echo "CRITICAL: .env not in .gitignore"

# Verificar .env commitados
git ls-files | grep -i "\.env" | grep -v "\.example"

# Verificar histórico de .env
git log --all --diff-filter=A --name-only --pretty=format: -- "*.env" "*.env.*" | sort -u
```

### Auto-fix rules

- **CRITICAL**: Se encontrar secret hardcoded → mover para variável de ambiente, criar/atualizar .env.example com placeholder `CHANGE_ME`, adicionar .env ao .gitignore
- **CRITICAL**: Se .env está sendo rastreado pelo git → `git rm --cached .env`, adicionar ao .gitignore
- **HIGH**: Se .env.example não existe → gerar a partir das variáveis usadas em `process.env.*` e `import.meta.env.*`

---

## Fase 2: Código Inseguro (OWASP Top 10)

### 2.1 Injection (SQL, NoSQL, Command)

```bash
# SQL injection — queries raw sem parametrização
grep -rn --include="*.ts" --include="*.js" \
  -E "(\$\{.*\}.*query|\.query\(.*\+|\.raw\(.*\+|execute.*\`)" \
  . --exclude-dir=node_modules

# Command injection — exec/spawn com input do usuário
grep -rn --include="*.ts" --include="*.js" \
  -E "(exec\(|execSync\(|spawn\(|spawnSync\()" \
  . --exclude-dir=node_modules
```

**Auto-fix**: 
- SQL raw com concatenação → converter para Prisma parameterized query ou prepared statement
- `exec()` com variável → substituir por `execFile()` com array de argumentos

### 2.2 Cross-Site Scripting (XSS)

```bash
# dangerouslySetInnerHTML no React
grep -rn --include="*.tsx" --include="*.jsx" \
  "dangerouslySetInnerHTML" \
  . --exclude-dir=node_modules

# Respostas sem sanitização no backend
grep -rn --include="*.ts" \
  -E "(res\.send\(.*req\.|res\.json\(.*req\.)" \
  . --exclude-dir=node_modules
```

**Auto-fix**:
- `dangerouslySetInnerHTML` → adicionar comentário WARNING e sugerir DOMPurify se necessário
- Input do request direto no response → adicionar sanitização com escape

### 2.3 Broken Authentication & Session

```bash
# JWT sem expiração
grep -rn --include="*.ts" \
  -E "sign\(.*\{" \
  . --exclude-dir=node_modules | grep -v "expiresIn"

# Cookies sem flags de segurança
grep -rn --include="*.ts" \
  -E "cookie\(|setCookie|set-cookie" \
  . --exclude-dir=node_modules
```

**Auto-fix**:
- JWT sign sem `expiresIn` → adicionar `{ expiresIn: '1h' }` (ou valor configurável via env)
- Cookie sem flags → adicionar `httpOnly: true, secure: true, sameSite: 'strict'`

### 2.4 SSRF (Server-Side Request Forgery)

```bash
# Fetch/axios com URL do usuário
grep -rn --include="*.ts" \
  -E "(fetch\(.*req\.|axios\.(get|post)\(.*req\.|http\.request\(.*req\.)" \
  . --exclude-dir=node_modules
```

**Auto-fix**: Adicionar validação de URL com allowlist de domínios

### 2.5 Path Traversal

```bash
# Acesso a arquivos com input do usuário
grep -rn --include="*.ts" \
  -E "(readFile|writeFile|createReadStream|readdir|access|stat)\(.*req\." \
  . --exclude-dir=node_modules
```

**Auto-fix**: Adicionar `path.resolve()` + validação de que o path está dentro do diretório permitido

### 2.6 Insecure Direct Object Reference (IDOR)

```bash
# Endpoints que usam ID do request sem verificar ownership
grep -rn --include="*.ts" \
  -E "params\.(id|userId|orderId)" \
  . --exclude-dir=node_modules
```

**Recomendação**: Adicionar verificação de ownership no service (não auto-fix — requer lógica de negócio)

### 2.7 Security Misconfiguration

```bash
# CORS aberto
grep -rn --include="*.ts" \
  -E "origin:\s*['\"]?\*['\"]?|origin:\s*true" \
  . --exclude-dir=node_modules

# Helmet ausente no NestJS
grep -rn --include="*.ts" \
  "helmet" \
  . --exclude-dir=node_modules | head -1

# Rate limiting ausente
grep -rn --include="*.ts" \
  -E "(ThrottlerModule|rateLimit|rate-limit)" \
  . --exclude-dir=node_modules | head -1

# Debug/verbose error em produção
grep -rn --include="*.ts" \
  -E "(stack.*error|console\.(log|error).*password|console\.(log|error).*token)" \
  . --exclude-dir=node_modules
```

**Auto-fix**:
- CORS `*` → gerar allowlist com variável de ambiente `ALLOWED_ORIGINS`
- Sem helmet → `npm install helmet` + adicionar `app.use(helmet())` no bootstrap
- Sem rate limit → `npm install @nestjs/throttler` + configurar ThrottlerModule no app.module
- Stack trace em error response → wrapping com HttpException que esconde detalhes internos

---

## Fase 3: Dependências & Pacotes

### Comandos de detecção

```bash
# Audit de vulnerabilidades npm
npm audit --json 2>/dev/null | head -200

# Listar pacotes desatualizados
npm outdated --json 2>/dev/null | head -100

# Verificar se há lockfile
[ -f package-lock.json ] && echo "OK" || echo "HIGH: No lockfile found"

# Verificar versões fixas vs ranges
grep -c '"\^' package.json && echo "WARNING: Using caret ranges"
```

### Auto-fix rules

- **CRITICAL**: CVE com severity critical/high e fix disponível → `npm audit fix`
- **HIGH**: Pacotes com major version desatualizada (>2 majors atrás) → listar no relatório com comando de upgrade
- **MEDIUM**: `npm audit fix` resolve sem breaking changes → aplicar
- **LOW**: Pacotes com minor/patch disponíveis → listar no relatório

### Regra importante
Nunca rodar `npm audit fix --force` automaticamente — pode quebrar o projeto. Apenas `npm audit fix` (sem force) é seguro para auto-fix.

---

## Fase 4: Configurações de Infraestrutura

### 4.1 Docker

```bash
# Rodando como root
grep -rn "USER" Dockerfile 2>/dev/null || echo "HIGH: Container runs as root"

# Secrets em build args
grep -rn --include="Dockerfile*" \
  -E "(ARG|ENV).*(PASSWORD|SECRET|TOKEN|KEY)" \
  .
```

**Auto-fix**:
- Sem USER → adicionar `USER node` antes do CMD
- Secret em ARG → mover para runtime env variable

### 4.2 Azure / CI-CD Pipeline

```bash
# Secrets inline no pipeline
grep -rn --include="*.yml" --include="*.yaml" \
  -E "(password|secret|token):\s*['\"][^$]" \
  .

# HTTPS não forçado
grep -rn --include="*.ts" \
  "http://" \
  . --exclude-dir=node_modules | grep -v "localhost\|127.0.0.1\|0.0.0.0"
```

### 4.3 Headers de Segurança

Verificar se o backend configura:
- `Strict-Transport-Security` (HSTS)
- `X-Content-Type-Options: nosniff`
- `X-Frame-Options: DENY`
- `Content-Security-Policy`

Se estiver usando helmet, estes já estão cobertos. Se não, gerar configuração manual.

---

## Fase 5: Relatório & Output

### Estrutura do relatório

Gerar arquivo `SECURITY-REPORT.md` na raiz do projeto com:

```markdown
# Security Review Report
**Projeto**: {nome}
**Data**: {data}
**Revisado por**: Claude Security Agent v1.0

## Sumário
| Severidade | Encontrados | Auto-fixados | Pendentes |
|------------|-------------|--------------|-----------|
| CRITICAL   | X           | Y            | Z         |
| HIGH       | X           | Y            | Z         |
| MEDIUM     | X           | Y            | Z         |
| LOW        | X           | Y            | Z         |

## Correções Aplicadas Automaticamente
(lista de cada fix com arquivo, linha, antes/depois)

## Ações Pendentes (requerem decisão humana)
(lista com descrição, severidade, arquivo, recomendação)

## Dependências com Vulnerabilidades
(tabela de CVEs encontradas)

## Recomendações Adicionais
(melhorias de segurança sugeridas)
```

### Arquivos gerados/modificados

1. `SECURITY-REPORT.md` — Relatório completo
2. `.env.example` — Atualizado com todas as variáveis necessárias
3. `.gitignore` — Atualizado com padrões de segurança
4. Código-fonte — Fixes aplicados inline (com comentário `// SECURITY-FIX: {descrição}`)
5. `package.json` — Dependências de segurança adicionadas (helmet, throttler, etc.)

---

## Regras de Segurança do Agent

1. **Nunca logar, exibir ou copiar secrets reais** — ao encontrar um secret no código, substituir por placeholder antes de mostrar no relatório
2. **Nunca rodar `npm audit fix --force`** — pode causar breaking changes
3. **Nunca deletar código sem backup** — sempre manter o código original como comentário ou em git
4. **Sempre explicar cada fix** — comentário inline no código + entrada no relatório
5. **Na dúvida, recomendar ao invés de fixar** — se um fix pode mudar comportamento de negócio, listar como pendente
6. **Priorizar OWASP Top 10** — focar nas vulnerabilidades mais exploradas
7. **Considerar o contexto** — um `console.log` em um script de desenvolvimento é LOW, em um controller de produção é MEDIUM

SKILL_SECURITY_HEREDOC

cat > .claude/skills/security-review/scripts/security-scan.sh << 'SCAN_SECURITY_HEREDOC'
#!/bin/bash
set -euo pipefail

# ─────────────────────────────────────────────────────────
# BEFLY SECURITY SCANNER
# Executa as 5 fases de revisão de segurança
# Uso: ./security-scan.sh [--fix] [--path ./apps/backend]
# ─────────────────────────────────────────────────────────

AUTO_FIX=false
SCAN_PATH="."
REPORT_FILE="SECURITY-REPORT.md"
CRITICAL=0; HIGH=0; MEDIUM=0; LOW=0
FIXED=0
FINDINGS=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --fix)      AUTO_FIX=true;    shift ;;
    --path)     SCAN_PATH="$2";   shift 2 ;;
    --report)   REPORT_FILE="$2"; shift 2 ;;
    *) echo "❌ Argumento desconhecido: $1"; exit 1 ;;
  esac
done

cd "$SCAN_PATH"

echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║       BEFLY SECURITY SCANNER v1.0               ║"
echo "╚══════════════════════════════════════════════════╝"
echo ""
echo "📂 Scanning: $(pwd)"
echo "🔧 Auto-fix: $AUTO_FIX"
echo ""

add_finding() {
  local severity="$1"
  local category="$2"
  local file="$3"
  local description="$4"
  FINDINGS="${FINDINGS}\n| ${severity} | ${category} | ${file} | ${description} |"
  case $severity in
    CRITICAL) ((CRITICAL++)) ;;
    HIGH)     ((HIGH++)) ;;
    MEDIUM)   ((MEDIUM++)) ;;
    LOW)      ((LOW++)) ;;
  esac
}

# ══════════════════════════════════════════════════════
# FASE 1: Secrets & Environment Variables
# ══════════════════════════════════════════════════════
echo "━━━ FASE 1/5: Secrets & Environment Variables ━━━"

# Check .env in gitignore
if [ -f .gitignore ]; then
  if ! grep -q "^\.env$\|^\.env\.\|\.env\.local" .gitignore 2>/dev/null; then
    add_finding "CRITICAL" "Secrets" ".gitignore" ".env files not in .gitignore"
    if $AUTO_FIX; then
      echo -e "\n# Security\n.env\n.env.*\n!.env.example" >> .gitignore
      echo "  🔧 FIX: Added .env patterns to .gitignore"
      ((FIXED++))
    fi
  else
    echo "  ✅ .env in .gitignore"
  fi
else
  add_finding "HIGH" "Secrets" ".gitignore" "No .gitignore file found"
fi

# Check for committed .env files
if command -v git &>/dev/null && git rev-parse --git-dir &>/dev/null; then
  TRACKED_ENVS=$(git ls-files 2>/dev/null | grep -E "\.env$|\.env\.(local|development|staging|production)$" | grep -v "\.example" || true)
  if [ -n "$TRACKED_ENVS" ]; then
    while IFS= read -r envfile; do
      add_finding "CRITICAL" "Secrets" "$envfile" "Environment file tracked by git"
      if $AUTO_FIX; then
        git rm --cached "$envfile" 2>/dev/null || true
        echo "  🔧 FIX: Untracked $envfile from git"
        ((FIXED++))
      fi
    done <<< "$TRACKED_ENVS"
  else
    echo "  ✅ No .env files tracked by git"
  fi
fi

# Check for hardcoded secrets
HARDCODED=$(grep -rn \
  --include="*.ts" --include="*.tsx" --include="*.js" --include="*.jsx" \
  --exclude-dir=node_modules --exclude-dir=.git --exclude-dir=dist \
  -E "(password|secret|token|apiKey|api_key|private_key|DATABASE_URL|JWT_SECRET|SUPABASE_KEY|OPENAI_API)\s*[:=]\s*['\"][A-Za-z0-9_/+=-]{12,}" \
  . 2>/dev/null || true)

if [ -n "$HARDCODED" ]; then
  COUNT=$(echo "$HARDCODED" | wc -l)
  add_finding "CRITICAL" "Secrets" "multiple" "${COUNT} hardcoded secret(s) found in source code"
  echo "  ⚠️  Found $COUNT potential hardcoded secrets"
  echo "$HARDCODED" | head -5 | while IFS= read -r line; do
    FILE=$(echo "$line" | cut -d: -f1)
    LINE_NUM=$(echo "$line" | cut -d: -f2)
    echo "    → $FILE:$LINE_NUM"
  done
else
  echo "  ✅ No hardcoded secrets detected"
fi

# Check .env.example exists
if [ -f .env ] && [ ! -f .env.example ]; then
  add_finding "HIGH" "Secrets" ".env.example" "Missing .env.example file"
  if $AUTO_FIX; then
    grep -oE "^[A-Z_]+=" .env | sed 's/=$/=CHANGE_ME/' > .env.example
    echo "  🔧 FIX: Generated .env.example from .env"
    ((FIXED++))
  fi
else
  echo "  ✅ .env.example present"
fi

echo ""

# ══════════════════════════════════════════════════════
# FASE 2: Código Inseguro
# ══════════════════════════════════════════════════════
echo "━━━ FASE 2/5: Código Inseguro (OWASP Top 10) ━━━"

EXCLUDE="--exclude-dir=node_modules --exclude-dir=.git --exclude-dir=dist --exclude-dir=coverage"

# SQL Injection
SQL_INJECT=$(grep -rn $EXCLUDE --include="*.ts" --include="*.js" \
  -E "(\\\$\{.*\}.*query|\.query\s*\(.*\+|\.raw\s*\(.*\+|execute.*\`)" \
  . 2>/dev/null || true)
if [ -n "$SQL_INJECT" ]; then
  COUNT=$(echo "$SQL_INJECT" | wc -l)
  add_finding "CRITICAL" "Injection" "multiple" "${COUNT} potential SQL injection(s)"
  echo "  ⚠️  SQL Injection: $COUNT occurrence(s)"
else
  echo "  ✅ No SQL injection patterns"
fi

# Command Injection
CMD_INJECT=$(grep -rn $EXCLUDE --include="*.ts" --include="*.js" \
  -E "exec\(|execSync\(|spawn\(" \
  . 2>/dev/null | grep -v "node_modules\|\.test\.\|\.spec\." || true)
if [ -n "$CMD_INJECT" ]; then
  COUNT=$(echo "$CMD_INJECT" | wc -l)
  add_finding "HIGH" "Injection" "multiple" "${COUNT} exec/spawn call(s) — verify input sanitization"
  echo "  ⚠️  Command execution: $COUNT call(s) to review"
else
  echo "  ✅ No command injection patterns"
fi

# XSS
XSS=$(grep -rn $EXCLUDE --include="*.tsx" --include="*.jsx" \
  "dangerouslySetInnerHTML" \
  . 2>/dev/null || true)
if [ -n "$XSS" ]; then
  COUNT=$(echo "$XSS" | wc -l)
  add_finding "HIGH" "XSS" "multiple" "${COUNT} dangerouslySetInnerHTML usage(s)"
  echo "  ⚠️  XSS risk: $COUNT dangerouslySetInnerHTML"
else
  echo "  ✅ No XSS patterns"
fi

# JWT without expiry
JWT_NO_EXP=$(grep -rn $EXCLUDE --include="*.ts" \
  -E "\.sign\s*\(" . 2>/dev/null | grep -v "expiresIn\|exp:" || true)
if [ -n "$JWT_NO_EXP" ]; then
  COUNT=$(echo "$JWT_NO_EXP" | wc -l)
  add_finding "HIGH" "Auth" "multiple" "${COUNT} JWT sign() without expiresIn"
  echo "  ⚠️  Auth: $COUNT JWT without expiry"
else
  echo "  ✅ JWT expiry OK (or no JWT found)"
fi

# CORS wildcard
CORS_WILD=$(grep -rn $EXCLUDE --include="*.ts" \
  -E "origin:\s*['\"]?\*['\"]?|origin:\s*true" \
  . 2>/dev/null || true)
if [ -n "$CORS_WILD" ]; then
  add_finding "MEDIUM" "Config" "CORS" "CORS allows all origins (*)"
  echo "  ⚠️  CORS: wildcard origin detected"
else
  echo "  ✅ CORS configuration OK"
fi

# Helmet check (NestJS)
if find . -name "*.ts" -path "*/src/*" $EXCLUDE -print -quit 2>/dev/null | grep -q .; then
  HAS_HELMET=$(grep -rl $EXCLUDE --include="*.ts" "helmet" . 2>/dev/null || true)
  if [ -z "$HAS_HELMET" ]; then
    add_finding "MEDIUM" "Config" "main.ts" "Helmet not configured — missing security headers"
    if $AUTO_FIX && [ -f "src/main.ts" ] || [ -f "apps/backend/src/main.ts" ]; then
      echo "  🔧 Helmet needs manual installation: npm install helmet"
      echo "     Then add: app.use(helmet()) in bootstrap"
    fi
  else
    echo "  ✅ Helmet configured"
  fi
fi

# Rate limiting
HAS_THROTTLE=$(grep -rl $EXCLUDE --include="*.ts" \
  -E "(ThrottlerModule|rateLimit|rate-limit)" \
  . 2>/dev/null || true)
if [ -z "$HAS_THROTTLE" ]; then
  add_finding "MEDIUM" "Config" "app.module" "No rate limiting configured"
  echo "  ⚠️  No rate limiting detected"
else
  echo "  ✅ Rate limiting configured"
fi

echo ""

# ══════════════════════════════════════════════════════
# FASE 3: Dependências
# ══════════════════════════════════════════════════════
echo "━━━ FASE 3/5: Dependências & Pacotes ━━━"

# Lockfile
if [ ! -f "package-lock.json" ] && [ ! -f "yarn.lock" ] && [ ! -f "pnpm-lock.yaml" ]; then
  add_finding "HIGH" "Dependencies" "lockfile" "No lockfile found — dependency versions not pinned"
  echo "  ⚠️  No lockfile found"
else
  echo "  ✅ Lockfile present"
fi

# npm audit
if [ -f "package.json" ] && command -v npm &>/dev/null; then
  AUDIT_RESULT=$(npm audit --json 2>/dev/null || true)
  if [ -n "$AUDIT_RESULT" ]; then
    AUDIT_CRITICAL=$(echo "$AUDIT_RESULT" | grep -o '"critical":[0-9]*' | head -1 | cut -d: -f2 || echo "0")
    AUDIT_HIGH=$(echo "$AUDIT_RESULT" | grep -o '"high":[0-9]*' | head -1 | cut -d: -f2 || echo "0")
    AUDIT_MODERATE=$(echo "$AUDIT_RESULT" | grep -o '"moderate":[0-9]*' | head -1 | cut -d: -f2 || echo "0")
    AUDIT_LOW=$(echo "$AUDIT_RESULT" | grep -o '"low":[0-9]*' | head -1 | cut -d: -f2 || echo "0")

    TOTAL_VULNS=$((${AUDIT_CRITICAL:-0} + ${AUDIT_HIGH:-0} + ${AUDIT_MODERATE:-0} + ${AUDIT_LOW:-0}))

    if [ "$TOTAL_VULNS" -gt 0 ]; then
      add_finding "HIGH" "Dependencies" "npm audit" "${TOTAL_VULNS} vulnerabilities (${AUDIT_CRITICAL:-0} critical, ${AUDIT_HIGH:-0} high, ${AUDIT_MODERATE:-0} moderate)"
      echo "  ⚠️  npm audit: $TOTAL_VULNS vulnerabilities found"
      if $AUTO_FIX; then
        echo "  🔧 Running npm audit fix (safe mode)..."
        npm audit fix 2>/dev/null && ((FIXED++)) || echo "  ⚠️  Some vulnerabilities require manual fix"
      fi
    else
      echo "  ✅ npm audit: no vulnerabilities"
    fi
  fi

  # Outdated packages
  OUTDATED=$(npm outdated --json 2>/dev/null || true)
  if [ -n "$OUTDATED" ] && [ "$OUTDATED" != "{}" ]; then
    OUTDATED_COUNT=$(echo "$OUTDATED" | grep -c '"current"' || echo "0")
    add_finding "LOW" "Dependencies" "package.json" "${OUTDATED_COUNT} outdated package(s)"
    echo "  ℹ️  $OUTDATED_COUNT outdated packages"
  else
    echo "  ✅ All packages up to date"
  fi
fi

echo ""

# ══════════════════════════════════════════════════════
# FASE 4: Infraestrutura
# ══════════════════════════════════════════════════════
echo "━━━ FASE 4/5: Configurações de Infraestrutura ━━━"

# Docker running as root
if [ -f "Dockerfile" ]; then
  if ! grep -q "^USER" Dockerfile; then
    add_finding "HIGH" "Docker" "Dockerfile" "Container runs as root — no USER directive"
    echo "  ⚠️  Docker: running as root"
  else
    echo "  ✅ Docker: non-root user configured"
  fi

  # Secrets in Dockerfile
  DOCKER_SECRETS=$(grep -n -E "(ARG|ENV).*(PASSWORD|SECRET|TOKEN|KEY)\s*=" Dockerfile 2>/dev/null || true)
  if [ -n "$DOCKER_SECRETS" ]; then
    add_finding "HIGH" "Docker" "Dockerfile" "Secrets in build arguments"
    echo "  ⚠️  Docker: secrets in build args"
  else
    echo "  ✅ Docker: no secrets in build args"
  fi
else
  echo "  ℹ️  No Dockerfile found (skipping Docker checks)"
fi

# Pipeline secrets
PIPELINE_SECRETS=$(grep -rn --include="*.yml" --include="*.yaml" \
  -E "(password|secret|token):\s*['\"][^$\{]" \
  . --exclude-dir=node_modules --exclude-dir=.git 2>/dev/null || true)
if [ -n "$PIPELINE_SECRETS" ]; then
  COUNT=$(echo "$PIPELINE_SECRETS" | wc -l)
  add_finding "CRITICAL" "CI/CD" "pipeline" "${COUNT} secret(s) hardcoded in pipeline YAML"
  echo "  ⚠️  Pipeline: $COUNT hardcoded secrets"
else
  echo "  ✅ Pipeline: no hardcoded secrets"
fi

# HTTP in production code
HTTP_URLS=$(grep -rn $EXCLUDE --include="*.ts" --include="*.tsx" \
  "http://" . 2>/dev/null | grep -v "localhost\|127\.0\.0\.1\|0\.0\.0\.0\|//http" | head -10 || true)
if [ -n "$HTTP_URLS" ]; then
  COUNT=$(echo "$HTTP_URLS" | wc -l)
  add_finding "MEDIUM" "Transport" "multiple" "${COUNT} non-HTTPS URL(s) in source code"
  echo "  ⚠️  Transport: $COUNT HTTP (non-HTTPS) URLs"
else
  echo "  ✅ Transport: all URLs use HTTPS"
fi

echo ""

# ══════════════════════════════════════════════════════
# FASE 5: Relatório
# ══════════════════════════════════════════════════════
echo "━━━ FASE 5/5: Gerando Relatório ━━━"

TOTAL=$((CRITICAL + HIGH + MEDIUM + LOW))

cat > "$REPORT_FILE" << EOF
# Security Review Report

**Projeto**: $(basename "$(pwd)")
**Data**: $(date '+%Y-%m-%d %H:%M')
**Scanner**: Befly Security Agent v1.0
**Auto-fix**: $AUTO_FIX

---

## Sumário

| Severidade | Encontrados | Auto-fixados |
|------------|-------------|--------------|
| CRITICAL   | $CRITICAL   | $([ $AUTO_FIX = true ] && echo "$FIXED" || echo "—") |
| HIGH       | $HIGH       | $([ $AUTO_FIX = true ] && echo "—" || echo "—") |
| MEDIUM     | $MEDIUM     | — |
| LOW        | $LOW        | — |
| **TOTAL**  | **$TOTAL**  | **$FIXED** |

## Findings

| Severidade | Categoria | Arquivo | Descrição |
|------------|-----------|---------|-----------|
$(echo -e "$FINDINGS")

---

## Próximos Passos

1. Resolver todos os findings CRITICAL imediatamente
2. Planejar resolução dos HIGH no próximo sprint
3. Incluir MEDIUM no backlog de tech debt
4. Rodar este scanner no CI/CD pipeline (pre-merge)

---

*Gerado automaticamente pelo Befly Security Scanner*
EOF

echo "  📄 Relatório salvo em: $REPORT_FILE"
echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║  RESULTADO                                      ║"
echo "╠══════════════════════════════════════════════════╣"
echo "║  🔴 CRITICAL: $CRITICAL                              ║"
echo "║  🟠 HIGH:     $HIGH                              ║"
echo "║  🟡 MEDIUM:   $MEDIUM                              ║"
echo "║  🔵 LOW:      $LOW                              ║"
echo "║  ─────────────────────────────────────           ║"
echo "║  📊 TOTAL:    $TOTAL findings                    ║"
echo "║  🔧 FIXED:    $FIXED (auto)                      ║"
echo "╚══════════════════════════════════════════════════╝"

# Exit code based on severity
if [ "$CRITICAL" -gt 0 ]; then
  echo ""
  echo "❌ FAILED: $CRITICAL critical finding(s) — resolve before deploy"
  exit 2
elif [ "$HIGH" -gt 0 ]; then
  echo ""
  echo "⚠️  WARNING: $HIGH high severity finding(s)"
  exit 1
else
  echo ""
  echo "✅ PASSED: No critical or high severity issues"
  exit 0
fi

SCAN_SECURITY_HEREDOC

cat > .claude/skills/security-review/references/nestjs-security-fixes.md << 'REF_SEC_FIXES_HEREDOC'
# NestJS Security Fixes — Quick Reference

Use this reference when applying security fixes to NestJS backend projects.

---

## 1. Helmet (Security Headers)

```bash
npm install helmet
```

```typescript
// main.ts
import helmet from 'helmet';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  app.use(helmet()); // SECURITY-FIX: adds security headers
  await app.listen(3000);
}
```

---

## 2. Rate Limiting

```bash
npm install @nestjs/throttler
```

```typescript
// app.module.ts
import { ThrottlerModule, ThrottlerGuard } from '@nestjs/throttler';
import { APP_GUARD } from '@nestjs/core';

@Module({
  imports: [
    ThrottlerModule.forRoot([{
      ttl: 60000,    // 1 minute window
      limit: 100,    // max 100 requests per window
    }]),
  ],
  providers: [
    { provide: APP_GUARD, useClass: ThrottlerGuard }, // SECURITY-FIX: global rate limit
  ],
})
export class AppModule {}
```

---

## 3. CORS with Allowlist

```typescript
// main.ts
async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  // SECURITY-FIX: CORS restricted to allowed origins
  const allowedOrigins = process.env.ALLOWED_ORIGINS?.split(',') || [];
  app.enableCors({
    origin: (origin, callback) => {
      if (!origin || allowedOrigins.includes(origin)) {
        callback(null, true);
      } else {
        callback(new Error('CORS not allowed'));
      }
    },
    credentials: true,
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
  });

  await app.listen(3000);
}
```

---

## 4. JWT with Expiry

```typescript
// auth.service.ts
@Injectable()
export class AuthService {
  constructor(private jwtService: JwtService) {}

  async generateToken(payload: JwtPayload): Promise<string> {
    return this.jwtService.sign(payload, {
      expiresIn: process.env.JWT_EXPIRY || '1h', // SECURITY-FIX: token expires
      secret: process.env.JWT_SECRET,
    });
  }
}
```

---

## 5. Secure Cookie Configuration

```typescript
// SECURITY-FIX: secure cookie flags
response.cookie('session', token, {
  httpOnly: true,       // not accessible via JavaScript
  secure: true,         // only sent over HTTPS
  sameSite: 'strict',   // prevents CSRF
  maxAge: 3600000,      // 1 hour
  path: '/',
});
```

---

## 6. Input Validation (Global Pipe)

```typescript
// main.ts
import { ValidationPipe } from '@nestjs/common';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  // SECURITY-FIX: global input validation
  app.useGlobalPipes(new ValidationPipe({
    whitelist: true,           // strip unknown properties
    forbidNonWhitelisted: true, // throw on unknown properties
    transform: true,            // auto-transform types
  }));

  await app.listen(3000);
}
```

---

## 7. Error Response Sanitization

```typescript
// http-exception.filter.ts
import { ExceptionFilter, Catch, ArgumentsHost, HttpException, HttpStatus } from '@nestjs/common';

@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  catch(exception: unknown, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse();

    const status = exception instanceof HttpException
      ? exception.getStatus()
      : HttpStatus.INTERNAL_SERVER_ERROR;

    // SECURITY-FIX: never expose stack traces or internal errors
    const message = exception instanceof HttpException
      ? exception.getResponse()
      : { message: 'Internal server error' }; // generic message

    if (process.env.NODE_ENV !== 'development') {
      // Log full error internally
      console.error('Unhandled exception:', exception);
    }

    response.status(status).json({
      statusCode: status,
      message: typeof message === 'string' ? message : (message as any).message,
      timestamp: new Date().toISOString(),
    });
  }
}
```

---

## 8. SQL Injection Prevention (Prisma)

```typescript
// ❌ INSECURE: string concatenation in raw query
const users = await prisma.$queryRawUnsafe(
  `SELECT * FROM users WHERE name = '${userInput}'`
);

// ✅ SECURE: parameterized query
const users = await prisma.$queryRaw`
  SELECT * FROM users WHERE name = ${userInput}
`;

// ✅ BEST: use Prisma Client methods (always parameterized)
const users = await prisma.user.findMany({
  where: { name: userInput },
});
```

---

## 9. Path Traversal Prevention

```typescript
import * as path from 'path';

// SECURITY-FIX: validate file path is within allowed directory
function safeFilePath(userInput: string, baseDir: string): string {
  const resolved = path.resolve(baseDir, userInput);
  if (!resolved.startsWith(path.resolve(baseDir))) {
    throw new ForbiddenException('Path traversal detected');
  }
  return resolved;
}
```

---

## 10. SSRF Prevention

```typescript
import { URL } from 'url';

// SECURITY-FIX: validate URL against allowlist
const ALLOWED_HOSTS = ['api.befly.com.br', 'cdn.befly.com.br'];

function validateUrl(urlString: string): URL {
  const url = new URL(urlString);

  if (!ALLOWED_HOSTS.includes(url.hostname)) {
    throw new ForbiddenException(`Host ${url.hostname} not allowed`);
  }

  if (!['https:'].includes(url.protocol)) {
    throw new ForbiddenException('Only HTTPS allowed');
  }

  // Block internal IPs
  const blockedPatterns = ['127.', '10.', '172.16.', '192.168.', '169.254.', '0.'];
  if (blockedPatterns.some(p => url.hostname.startsWith(p))) {
    throw new ForbiddenException('Internal addresses not allowed');
  }

  return url;
}
```

REF_SEC_FIXES_HEREDOC

cat > .claude/skills/security-review/references/gitignore-security.txt << 'REF_GITIGNORE_HEREDOC'
# ─────────────────────────────────────────────────────
# BEFLY SECURITY .gitignore patterns
# Append to your existing .gitignore
# ─────────────────────────────────────────────────────

# Environment files (NEVER commit)
.env
.env.*
!.env.example
!.env.test

# Private keys and certificates
*.pem
*.key
*.p12
*.pfx
*.jks
*.keystore

# IDE/editor secrets
.idea/**/dataSources/
.idea/**/dataSources.local.xml
.vscode/settings.json

# OS files
.DS_Store
Thumbs.db

# Docker secrets
docker-compose.override.yml

# Terraform state (contains secrets)
*.tfstate
*.tfstate.*
.terraform/

# Coverage reports (may contain paths)
coverage/
.nyc_output/

REF_GITIGNORE_HEREDOC
}

generate_skill_transpile
generate_skill_cleanup
generate_skill_security
chmod +x .claude/skills/supabase-transpile/scripts/*.sh
chmod +x .claude/skills/security-review/scripts/*.sh
echo "  ✅ 3 Agent Skills criados (supabase-transpile, frontend-cleanup, security-review)"


# Conectar Azure DevOps (se fornecido)
if [[ -n "$AZURE_REPO" ]]; then
  git remote add origin "$AZURE_REPO"
  git remote set-url --add --push origin "$AZURE_REPO"
  git remote set-url --add --push origin "$LOVABLE_REPO"
  echo "  ✅ Azure DevOps configurado como origin (push duplo: Azure + Lovable)"
else
  echo "  ⏭️  Azure DevOps não configurado (use --azure-repo para adicionar depois)"
fi


# Commit inicial
git add -A
git commit -m "feat: bootstrap project from Lovable prototype"


echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║  🎉  SETUP COMPLETO!                            ║"
echo "╠══════════════════════════════════════════════════╣"
echo "║                                                  ║"
echo "║  Próximos passos:                                ║"
echo "║  1. cd $PROJECT_NAME                             ║"
echo "║  2. Configurar .env files com dados reais        ║"
echo "║  3. npm run lovable:transpile                    ║"
echo "║  4. npm run lovable:validate                     ║"
echo "║  5. npm run bootstrap:verify                     ║"
echo "║                                                  ║"
echo "╚══════════════════════════════════════════════════╝"
