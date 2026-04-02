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
