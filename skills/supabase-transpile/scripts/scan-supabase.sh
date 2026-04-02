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
