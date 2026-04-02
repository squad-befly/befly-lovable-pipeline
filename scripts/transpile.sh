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
