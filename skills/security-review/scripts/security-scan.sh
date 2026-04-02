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
