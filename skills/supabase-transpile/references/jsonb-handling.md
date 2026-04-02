# JSONB: PostgreSQL → SQL Server

## Prisma Schema
```prisma
// ❌ Não funciona com SQL Server
metadata Json

// ✅ Correto
metadata String @db.NVarChar(Max) @map("metadata")
```

## Service — Read
```typescript
async findOne(id: string) {
  const record = await this.prisma.entity.findUnique({ where: { id } });
  return { ...record, metadata: record.metadata ? JSON.parse(record.metadata) : null };
}
```

## Service — Write
```typescript
async create(dto: CreateEntityDto) {
  return this.prisma.entity.create({
    data: { ...dto, metadata: dto.metadata ? JSON.stringify(dto.metadata) : null },
  });
}
```

## Quando migrar para colunas dedicadas
- Campo usado em WHERE frequentemente → coluna dedicada
- Estrutura fixa e conhecida → colunas dedicadas
- Estrutura variável (metadata) → manter NVARCHAR(MAX) + parse
- Grande (>1MB) → tabela auxiliar
