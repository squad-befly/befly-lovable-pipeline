# NestJS Module Templates

Substituir `{Entity}` por PascalCase e `{entity}` por camelCase.

## Module
```typescript
import { Module } from '@nestjs/common';
import { {Entity}Controller } from './{entity}.controller';
import { {Entity}Service } from './{entity}.service';
import { PrismaModule } from '@/prisma/prisma.module';

@Module({
  imports: [PrismaModule],
  controllers: [{Entity}Controller],
  providers: [{Entity}Service],
  exports: [{Entity}Service],
})
export class {Entity}Module {}
```

## Controller
```typescript
import { Controller, Get, Post, Patch, Delete, Body, Param, Query, UseGuards, ParseUUIDPipe } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiBearerAuth } from '@nestjs/swagger';
import { JwtAuthGuard } from '@/auth/guards/jwt-auth.guard';
import { {Entity}Service } from './{entity}.service';
import { Create{Entity}Dto } from './dto/create-{entity}.dto';
import { Update{Entity}Dto } from './dto/update-{entity}.dto';
import { PaginationDto } from '@/common/dto/pagination.dto';

@ApiTags('{entity}')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('{entity}')
export class {Entity}Controller {
  constructor(private readonly service: {Entity}Service) {}

  @Post()
  create(@Body() dto: Create{Entity}Dto) { return this.service.create(dto); }

  @Get()
  findAll(@Query() pagination: PaginationDto) { return this.service.findAll(pagination); }

  @Get(':id')
  findOne(@Param('id', ParseUUIDPipe) id: string) { return this.service.findOne(id); }

  @Patch(':id')
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: Update{Entity}Dto) { return this.service.update(id, dto); }

  @Delete(':id')
  remove(@Param('id', ParseUUIDPipe) id: string) { return this.service.remove(id); }
}
```

## Service
```typescript
import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '@/prisma/prisma.service';
import { Create{Entity}Dto } from './dto/create-{entity}.dto';
import { Update{Entity}Dto } from './dto/update-{entity}.dto';
import { PaginationDto } from '@/common/dto/pagination.dto';

@Injectable()
export class {Entity}Service {
  constructor(private readonly prisma: PrismaService) {}

  async create(dto: Create{Entity}Dto) {
    return this.prisma.{entity}.create({ data: dto });
  }

  async findAll({ page = 1, limit = 20, sortBy, order = 'asc' }: PaginationDto) {
    const [data, total] = await Promise.all([
      this.prisma.{entity}.findMany({
        skip: (page - 1) * limit,
        take: limit,
        orderBy: sortBy ? { [sortBy]: order } : { createdAt: 'desc' },
      }),
      this.prisma.{entity}.count(),
    ]);
    return { data, meta: { total, page, limit, totalPages: Math.ceil(total / limit) } };
  }

  async findOne(id: string) {
    const record = await this.prisma.{entity}.findUnique({ where: { id } });
    if (!record) throw new NotFoundException('{Entity} not found');
    return record;
  }

  async update(id: string, dto: Update{Entity}Dto) {
    await this.findOne(id);
    return this.prisma.{entity}.update({ where: { id }, data: dto });
  }

  async remove(id: string) {
    await this.findOne(id);
    return this.prisma.{entity}.delete({ where: { id } });
  }
}
```

## Create DTO
```typescript
import { IsString, IsNumber, IsOptional, Min } from 'class-validator';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';

export class Create{Entity}Dto {
  @ApiProperty() @IsString() name: string;
  @ApiPropertyOptional() @IsOptional() @IsString() description?: string;
  @ApiProperty() @IsNumber() @Min(0) value: number;
}
```

## Update DTO
```typescript
import { PartialType } from '@nestjs/swagger';
import { Create{Entity}Dto } from './create-{entity}.dto';
export class Update{Entity}Dto extends PartialType(Create{Entity}Dto) {}
```

## Pagination DTO (compartilhado)
```typescript
import { IsOptional, IsPositive, IsString, IsIn } from 'class-validator';
import { Type } from 'class-transformer';

export class PaginationDto {
  @IsOptional() @Type(() => Number) @IsPositive() page?: number = 1;
  @IsOptional() @Type(() => Number) @IsPositive() limit?: number = 20;
  @IsOptional() @IsString() sortBy?: string;
  @IsOptional() @IsIn(['asc', 'desc']) order?: 'asc' | 'desc' = 'asc';
}
```

## Prisma Module
```typescript
// prisma/prisma.module.ts
import { Global, Module } from '@nestjs/common';
import { PrismaService } from './prisma.service';
@Global()
@Module({ providers: [PrismaService], exports: [PrismaService] })
export class PrismaModule {}

// prisma/prisma.service.ts
import { Injectable, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { PrismaClient } from '@prisma/client';
@Injectable()
export class PrismaService extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  async onModuleInit() { await this.$connect(); }
  async onModuleDestroy() { await this.$disconnect(); }
}
```
