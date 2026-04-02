# Befly Agent Skills

3 Agent Skills para Claude Code, parte do workflow Lovable → Produção.

## Instalação

```bash
# Copiar para o diretório de skills do projeto
cp -r supabase-transpile/ .skills/user/supabase-transpile/
cp -r security-review/ .skills/user/security-review/
cp -r lovable-frontend-cleanup/ .skills/user/lovable-frontend-cleanup/
```

Ou para skills globais do Claude Code:
```bash
cp -r supabase-transpile/ /mnt/skills/user/supabase-transpile/
cp -r security-review/ /mnt/skills/user/security-review/
cp -r lovable-frontend-cleanup/ /mnt/skills/user/lovable-frontend-cleanup/
```

## Skills

### 1. supabase-transpile
Converte backend Supabase (gerado pelo Lovable) para NestJS + Prisma + SQL Server.
- Mapeia tipos PostgreSQL → SQL Server
- Mapeia queries Supabase → Prisma Client
- Gera modules, controllers, services, DTOs
- Templates completos em `references/nestjs-templates.md`
- Scanner: `scripts/scan-supabase.sh apps/frontend/src`

### 2. security-review
Revisa segurança do projeto e aplica correções automáticas.
- Fase 1: Secrets & environment variables
- Fase 2: Código inseguro (OWASP Top 10)
- Fase 3: Dependências com CVEs
- Fase 4: Configurações de infraestrutura
- Fase 5: Relatório SECURITY-REPORT.md
- Scanner standalone: `scripts/security-scan.sh --fix --path ./apps/backend`

### 3. lovable-frontend-cleanup
Refatora código React do Lovable para padrões de produção.
- Decompõe componentes monolíticos (>200 linhas)
- Extrai lógica de negócio para custom hooks
- Substitui Supabase direto por adapter pattern (api-client)
- Corrige violações de hooks React
- Move constantes e tipos para arquivos dedicados
- Inclui prompt para o Lovable em `references/lovable-project-prompt.md`
