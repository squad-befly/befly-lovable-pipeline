#!/bin/bash
set -euo pipefail
echo "🔄 Sincronizando frontend do Lovable..."
git subtree pull --prefix=apps/frontend lovable main --squash \
  -m "chore: sync lovable prototype $(date +%Y-%m-%d)"
echo "✅ Frontend atualizado."
