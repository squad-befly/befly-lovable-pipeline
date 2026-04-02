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
