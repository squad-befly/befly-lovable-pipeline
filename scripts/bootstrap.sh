#!/bin/bash
set -euo pipefail

# ─────────────────────────────────────────────────────────
# BEFLY PROJECT BOOTSTRAP
# Cria monorepo completo a partir de um repo Lovable
# Zero interação manual — tudo por argumentos CLI
# ─────────────────────────────────────────────────────────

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

mkdir -p "$PROJECT_NAME"
cd "$PROJECT_NAME"
git init

mkdir -p apps/backend packages/shared scripts .skills/supabase-transpile

cat > package.json << EOF
{
  "name": "$PROJECT_NAME",
  "private": true,
  "scripts": {
    "lovable:sync": "./scripts/sync-lovable.sh",
    "lovable:transpile": "./scripts/transpile.sh",
    "lovable:validate": "./scripts/validate.sh",
    "lovable:update": "npm run lovable:sync && npm run lovable:transpile && npm run lovable:validate",
    "bootstrap:verify": "./scripts/verify-setup.sh"
  }
}
EOF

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

npm install @prisma/client class-validator class-transformer \
  @nestjs/config @nestjs/swagger helmet

npm install -D prisma @types/node

npx prisma init --datasource-provider "$DB_PROVIDER"

cat > prisma/schema.prisma << 'SCHEMA'
generator client {
  provider = "prisma-client-js"
}

datasource db {
  provider = "sqlserver"
  url      = env("DATABASE_URL")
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

cat > apps/backend/.env << 'ENV'
DATABASE_URL="sqlserver://localhost:1433;database=CHANGE_ME;user=sa;password=CHANGE_ME;encrypt=true;trustServerCertificate=true"
JWT_SECRET=CHANGE_ME
PORT=3000
ENV

cp apps/backend/.env apps/backend/.env.example

cat > .gitignore << 'GI'
node_modules/
dist/
.env
.env.*
!.env.example
*.log
apps/backend/prisma/*.db
.DS_Store
GI

echo "  ✅ Arquivos de ambiente criados"

# ══════════════════════════════════════════════════════
# FASE 5: Gerar Scripts de Automação
# ══════════════════════════════════════════════════════
echo "━━━ FASE 5/6: Gerando scripts de automação ━━━"

cat > scripts/sync-lovable.sh << 'SYNC'
#!/bin/bash
set -euo pipefail
echo "🔄 Sincronizando frontend do Lovable..."
git subtree pull --prefix=apps/frontend lovable main --squash \
  -m "chore: sync lovable prototype $(date +%Y-%m-%d)"
echo "✅ Frontend atualizado."
SYNC

cat > scripts/transpile.sh << 'TRANSPILE'
#!/bin/bash
set -euo pipefail
FRONTEND_DIR="apps/frontend/src"
BACKEND_DIR="apps/backend"
SKILL_PATH=".skills/supabase-transpile/SKILL.md"
echo "🔍 Analisando chamadas Supabase..."
SUPABASE_FILES=$(grep -rl "supabase\." $FRONTEND_DIR --include="*.ts" --include="*.tsx" || true)
if [ -z "$SUPABASE_FILES" ]; then
  echo "ℹ️  Nenhuma chamada Supabase encontrada."
  exit 0
fi
echo "📂 Arquivos: $(echo $SUPABASE_FILES | wc -w)"
claude --skill $SKILL_PATH \
  --input "$SUPABASE_FILES" \
  --output "$BACKEND_DIR" \
  --message "Transpilar Supabase para NestJS/Prisma/SQL Server"
cd $BACKEND_DIR && npx prisma generate && npx prisma format
echo "✅ Transpilação concluída."
TRANSPILE

cat > scripts/validate.sh << 'VALIDATE'
#!/bin/bash
set -euo pipefail
cd apps/backend
echo "🔨 Compilando..." && npm run build
echo "🧪 Testando..."   && npm run test
echo "📐 Lint..."       && npm run lint
echo "✅ Backend validado."
VALIDATE

cat > scripts/verify-setup.sh << 'VERIFY'
#!/bin/bash
set -euo pipefail
PASS=0; FAIL=0
check() {
  if eval "$2" > /dev/null 2>&1; then
    echo "  ✅ $1"; ((PASS++))
  else
    echo "  ❌ $1"; ((FAIL++))
  fi
}
echo "🔍 Verificando setup do projeto..."
echo ""
check "Monorepo estrutura"       "[ -d apps/frontend ] && [ -d apps/backend ]"
check "Frontend package.json"    "[ -f apps/frontend/package.json ]"
check "Backend package.json"     "[ -f apps/backend/package.json ]"
check "Prisma schema"            "[ -f apps/backend/prisma/schema.prisma ]"
check "Env development"          "[ -f apps/frontend/.env.development ]"
check "Env staging"              "[ -f apps/frontend/.env.staging ]"
check "Env production"           "[ -f apps/frontend/.env.production ]"
check "Script sync"              "[ -x scripts/sync-lovable.sh ]"
check "Script transpile"         "[ -x scripts/transpile.sh ]"
check "Script validate"          "[ -x scripts/validate.sh ]"
check "Git remote lovable"       "git remote get-url lovable"
check "Azure pipeline"           "[ -f azure-pipelines.yml ]"
check "Agent Skill"              "[ -f .skills/supabase-transpile/SKILL.md ]"
echo ""
echo "━━━ Resultado: $PASS passed, $FAIL failed ━━━"
[ "$FAIL" -eq 0 ] && echo "🎉 Setup completo!" || echo "⚠️  Corrija os itens acima."
VERIFY

chmod +x scripts/*.sh

echo "  ✅ Scripts de automação criados"

# ══════════════════════════════════════════════════════
# FASE 6: Azure Pipeline + Agent Skill + Git Remotes
# ══════════════════════════════════════════════════════
echo "━━━ FASE 6/6: Configurando CI/CD e ferramentas ━━━"

cat > azure-pipelines.yml << 'PIPELINE'
trigger:
  branches:
    include: [main, develop, 'feature/*']
  paths:
    include: ['apps/**', 'packages/**']

pool:
  vmImage: 'ubuntu-latest'

variables:
  - group: befly-secrets
  - name: nodeVersion
    value: '20.x'

stages:
  - stage: Build
    jobs:
      - job: Frontend
        steps:
          - task: NodeTool@0
            inputs: { versionSpec: '$(nodeVersion)' }
          - script: |
              cd apps/frontend
              npm ci
              npm run build
              npm run test -- --ci
          - publish: apps/frontend/dist
            artifact: frontend

      - job: Backend
        steps:
          - task: NodeTool@0
            inputs: { versionSpec: '$(nodeVersion)' }
          - script: |
              cd apps/backend
              npm ci
              npx prisma generate
              npm run build
              npm run test -- --ci
          - publish: apps/backend/dist
            artifact: backend

  - stage: Deploy_Staging
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/develop'))
    jobs:
      - deployment: DeployStaging
        environment: staging
        strategy:
          runOnce:
            deploy:
              steps:
                - script: echo 'Deploy to staging...'

  - stage: Deploy_Production
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    jobs:
      - deployment: DeployProduction
        environment: production
        strategy:
          runOnce:
            deploy:
              steps:
                - script: echo 'Deploy to production...'
PIPELINE

cat > .skills/supabase-transpile/SKILL.md << 'SKILL'
---
name: supabase-to-nestjs-transpile
description: Transpila Supabase para NestJS + Prisma + SQL Server
---
# Supabase → NestJS Transpiler
## Rules
1. Mapear tipos Supabase → Prisma (uuid→String, bool→Boolean, etc)
2. Arrays PostgreSQL → Tabela auxiliar N:N
3. RLS policies → NestJS Guards
4. Supabase Auth → JWT module
5. Queries .from() → Prisma Client methods em Services
6. Gerar DTOs com class-validator para todos os endpoints
7. snake_case → camelCase com @map no Prisma
8. Adicionar paginação e filtros em findMany
SKILL

if [[ -n "$AZURE_REPO" ]]; then
  git remote add azure "$AZURE_REPO"
  git remote set-url --add --push origin "$(git remote get-url origin)"
  git remote set-url --add --push origin "$AZURE_REPO"
  echo "  ✅ Azure DevOps conectado com push duplo"
else
  echo "  ⏭️  Azure DevOps não configurado (use --azure-repo para adicionar depois)"
fi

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
