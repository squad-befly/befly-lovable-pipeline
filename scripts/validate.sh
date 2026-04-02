#!/bin/bash
set -euo pipefail
cd apps/backend
echo "🔨 Compilando..." && npm run build
echo "🧪 Testando..."   && npm run test
echo "📐 Lint..."       && npm run lint
echo "✅ Backend validado."
