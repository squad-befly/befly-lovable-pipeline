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
