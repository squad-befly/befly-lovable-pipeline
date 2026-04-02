---
name: lovable-frontend-cleanup
description: "Refatora código React gerado pelo Lovable para padrões de produção Befly. Decompõe componentes monolíticos (>200 linhas), extrai lógica de negócio para custom hooks, substitui chamadas diretas ao Supabase pelo adapter pattern (api-client), move valores hardcoded para constantes/config, e aplica boas práticas de React (separação de concerns, memoização, error boundaries). Use este skill quando: o usuário mencionar código do Lovable, cleanup de frontend, refatorar componente React, extrair hooks, remover Supabase do frontend, componente muito grande, ou preparar frontend para produção. Também usar quando o usuário colar código React com imports de @supabase/supabase-js ou chamadas supabase.from()."
---

# Lovable → Production Frontend Cleanup

Refatora código React gerado pelo Lovable para padrões de produção.
O Lovable gera código funcional mas com padrões que não escalam: componentes monolíticos, lógica de negócio misturada com UI, chamadas diretas ao Supabase, e valores hardcoded.

## Workflow

Executar as 6 fases na ordem para cada componente.

---

## Fase 1: Análise e Decomposição de Componente

### Regra de ouro
- Componente com **>200 linhas** → deve ser decomposto
- Componente com **>3 useState** para lógica de negócio → extrair custom hook
- Componente com **>2 useMemo de cálculo** → extrair para hook ou util

### Padrão de decomposição

```
# ANTES (Lovable gera)
PreSaleForm.tsx                    ← 600+ linhas, tudo junto

# DEPOIS (produção)
components/
  pre-sale/
    PreSaleForm.tsx                ← orquestrador ~80 linhas
    PackageSelector.tsx            ← seleção de pacote
    DateRangePicker.tsx            ← seleção de datas
    ChildrenManager.tsx            ← gestão de crianças
    RoomAllocator.tsx              ← alocação de quartos
    PriceSummary.tsx               ← memória de cálculo
    CommissionBreakdown.tsx        ← comissão e repasse
hooks/
  usePreSaleForm.ts               ← estado + lógica do formulário
  usePackages.ts                  ← fetch e seleção de pacotes
  usePriceCalculation.ts          ← toda a lógica de cálculo
  useRoomAllocation.ts            ← lógica de quartos
constants/
  pricing.ts                      ← taxas, rates, percentuais
  dates.ts                        ← ranges de data permitidos
types/
  pre-sale.ts                     ← interfaces e schemas zod
services/
  api-client.ts                   ← adapter Supabase ↔ API
  pre-sale.service.ts             ← chamadas de API de pré-venda
```

### Critérios de split

| Sinal no código | Ação |
|---|---|
| IIFE dentro do JSX `{(() => { ... })()}` | Extrair para componente filho |
| `useState` + `useEffect` para fetch | Extrair para custom hook |
| `useMemo` com >10 linhas de lógica | Extrair para hook ou função utilitária |
| Objeto de constantes (rates, configs) | Mover para `constants/` |
| Interface/type/schema zod | Mover para `types/` |
| Chamadas `supabase.from()` | Mover para `services/` com adapter |

---

## Fase 2: Supabase → API Client (Adapter Pattern)

### O que buscar

```bash
# Encontrar todos os arquivos com chamadas Supabase
grep -rn --include="*.ts" --include="*.tsx" \
  -E "(supabase\.|from\(|\.select\(|\.insert\(|\.update\(|\.delete\(|\.eq\(|\.single\()" \
  src/ --exclude-dir=node_modules
```

### Padrão de conversão

```typescript
// ❌ ANTES — Lovable gera chamada direta
import { supabase } from "@/integrations/supabase/client";

useEffect(() => {
  supabase
    .from("packages")
    .select("*")
    .eq("is_active", true)
    .order("departure_date")
    .then(({ data }) => {
      if (data) setPackages(data);
    });
}, []);

// ✅ DEPOIS — Adapter pattern
import { apiClient } from "@/services/api-client";

useEffect(() => {
  apiClient.packages.listActive()
    .then(setPackages)
    .catch((err) => toast.error("Erro ao carregar pacotes"));
}, []);
```

### Estrutura do api-client.ts

```typescript
// services/api-client.ts
import { supabaseClient } from "@/integrations/supabase/client";
import { httpClient } from "./http-client";

const mode = import.meta.env.VITE_API_MODE; // "supabase" | "api"

// Helper para trocar implementação por ambiente
function createClient<T>(
  supabaseImpl: () => Promise<T>,
  apiImpl: () => Promise<T>
): () => Promise<T> {
  return mode === "supabase" ? supabaseImpl : apiImpl;
}

export const apiClient = {
  packages: {
    listActive: createClient(
      // Supabase (prototipação)
      async () => {
        const { data, error } = await supabaseClient
          .from("packages")
          .select("*")
          .eq("is_active", true)
          .order("departure_date");
        if (error) throw error;
        return data;
      },
      // API real (produção)
      async () => httpClient.get("/packages?active=true")
    ),
  },

  preSales: {
    create: createClient(
      async (payload: CreatePreSaleDto) => {
        const { data, error } = await supabaseClient
          .from("pre_sales")
          .insert(payload)
          .select("id")
          .single();
        if (error) throw error;
        return data;
      },
      async (payload: CreatePreSaleDto) =>
        httpClient.post("/pre-sales", payload)
    ),
  },
};
```

### Regras de conversão Supabase → apiClient

| Supabase | apiClient method |
|---|---|
| `.from("X").select("*")` | `apiClient.X.list()` |
| `.from("X").select("*").eq("field", val)` | `apiClient.X.listBy(field, val)` |
| `.from("X").select("*").single()` | `apiClient.X.getById(id)` |
| `.from("X").insert({...})` | `apiClient.X.create(dto)` |
| `.from("X").update({...}).eq("id", id)` | `apiClient.X.update(id, dto)` |
| `.from("X").delete().eq("id", id)` | `apiClient.X.delete(id)` |

---

## Fase 3: Extrair Lógica de Negócio para Hooks

### Regra
Toda lógica que NÃO é diretamente "como renderizar" deve sair do componente.

### Sinais de lógica de negócio no componente

1. **Cálculos financeiros** — preços, comissões, descontos
2. **Validações de regra de negócio** — idade de criança, capacidade de quartos
3. **Transformações de dados** — formatar datas, agrupar pacotes por nome
4. **Estado complexo** — múltiplos useState interdependentes
5. **Side effects de negócio** — recalcular quando X muda

### Padrão de extração

```typescript
// ❌ ANTES — 15 estados e 8 useMemo dentro do componente
export default function PreSaleForm() {
  const [packages, setPackages] = useState([]);
  const [checkinDate, setCheckinDate] = useState();
  const [checkoutDate, setCheckoutDate] = useState();
  // ... mais 12 estados
  
  const calculatedTotal = useMemo(() => {
    // 60 linhas de cálculo financeiro
  }, [deps]);
}

// ✅ DEPOIS — hook encapsula toda a lógica
export default function PreSaleForm() {
  const {
    form,
    packages,
    selectedPackage,
    dates: { checkinDate, checkoutDate, setCheckinDate, setCheckoutDate },
    rooms: { totalRooms, roomsInsufficient, suggestedRooms },
    children: { childrenBirthdays, addChild, removeChild },
    pricing: { calculatedTotal, formatUsd },
    submit: { onSubmit, submitting },
  } = usePreSaleForm({ onSuccess });

  // Componente só faz render — zero lógica
  return <Form>...</Form>;
}
```

### Estrutura típica de um custom hook extraído

```typescript
// hooks/usePriceCalculation.ts
import { useMemo } from "react";
import { EXTRA_NIGHT_RATES, DISCOUNT_RATES } from "@/constants/pricing";
import type { Package, RoomAllocation } from "@/types/pre-sale";

interface PriceCalculationInput {
  selectedPackage: Package | null;
  adultsCount: number;
  childrenCount: number;
  rooms: RoomAllocation;
  checkinDate?: Date;
  checkoutDate?: Date;
  earlyCheckin: boolean;
  lateCheckout: boolean;
}

export function usePriceCalculation(input: PriceCalculationInput) {
  const calculatedTotal = useMemo(() => {
    if (!input.selectedPackage) return null;
    // ... lógica de cálculo (extraída do componente)
  }, [/* deps explícitas */]);

  const formatUsd = (value: number) =>
    value.toLocaleString("pt-BR", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

  return { calculatedTotal, formatUsd };
}
```

---

## Fase 4: Mover Constantes e Tipos

### Constantes hardcoded → constants/

```typescript
// ❌ ANTES — hardcoded dentro do componente
const EXTRA_NIGHT_RATES: Record<number, { single: number; double: number }> = {
  4: { single: 700, double: 425 },
  5: { single: 950, double: 550 },
};
const DISCOUNT_RATES: Record<number, number> = { 4: 350, 5: 450 };

// ✅ DEPOIS — constants/pricing.ts
export const EXTRA_NIGHT_RATES = { ... } as const;
export const DISCOUNT_RATES = { ... } as const;
export const COMMISSION_RATE = 0.25;
export const TICKET_ADVANCE_PER_PAX = 600;
```

### Tipos e schemas → types/

```typescript
// ❌ ANTES — interface e schema dentro do componente
interface Package { ... }
const formSchema = z.object({ ... });

// ✅ DEPOIS — types/pre-sale.ts
export interface Package { ... }
export const preSaleFormSchema = z.object({ ... });
export type PreSaleFormData = z.infer<typeof preSaleFormSchema>;
export interface CreatePreSaleDto { ... } // payload da API
```

---

## Fase 5: Padrões React de Produção

### 5.1 Nunca useState dentro de render props

```typescript
// ❌ LOVABLE FAZ ISSO — useState dentro do render do FormField
<FormField
  render={({ field }) => {
    const [display, setDisplay] = useState(String(field.value));
    // ILEGAL: Hook dentro de callback condicional
  }}
/>

// ✅ CORRETO — extrair para componente separado
function NumericInput({ field }: { field: ControllerRenderProps }) {
  const [display, setDisplay] = useState(String(field.value ?? ""));
  useEffect(() => { setDisplay(String(field.value ?? "")); }, [field.value]);
  return (
    <Input
      type="text"
      inputMode="numeric"
      value={display}
      onChange={(e) => setDisplay(e.target.value.replace(/[^0-9]/g, ""))}
      onBlur={() => { const v = parseInt(display) || 0; field.onChange(v); setDisplay(String(v)); }}
    />
  );
}
```

### 5.2 Nunca IIFE no JSX

```typescript
// ❌ LOVABLE FAZ ISSO — IIFE {(() => { ... })()}
{(() => {
  const getDisplayName = (name: string) => ...;
  const nameSet = new Set<string>();
  // 50 linhas de lógica
  return <Select>...</Select>;
})()}

// ✅ CORRETO — componente separado
<PackageSelector
  packages={packages}
  selectedName={selectedPackageName}
  onNameChange={setSelectedPackageName}
  onPackageChange={(id) => form.setValue("package_id", id)}
/>
```

### 5.3 Error boundaries e loading states

```typescript
// ❌ LOVABLE NÃO GERA — sem tratamento de erro no fetch
useEffect(() => {
  supabase.from("packages").select("*").then(({ data }) => {
    if (data) setPackages(data);
  });
}, []);

// ✅ CORRETO — loading, error, retry
const { data: packages, isLoading, error, refetch } = usePackages();

if (isLoading) return <Skeleton />;
if (error) return <ErrorCard message={error.message} onRetry={refetch} />;
```

### 5.4 Cálculos financeiros nunca no frontend

```typescript
// ⚠️ ATENÇÃO: Lovable coloca toda a lógica de preço no componente React.
// Em produção, o cálculo de preço DEVE ser feito no backend.
// O frontend pode exibir um preview, mas o valor final vem da API.

// Frontend: preview (pode divergir)
const previewTotal = usePriceCalculation(inputs);

// Backend: valor oficial (source of truth)
const { data: confirmedTotal } = await apiClient.preSales.calculatePrice(inputs);
```

---

## Fase 6: Checklist de Qualidade

Após refatorar, verificar cada item:

### Estrutura
- [ ] Nenhum componente com >200 linhas
- [ ] Nenhum useState para lógica de negócio dentro do componente principal
- [ ] Nenhuma IIFE `{(() => {})()}` no JSX
- [ ] Nenhum useState/useEffect dentro de render props/callbacks
- [ ] Tipos e interfaces em `types/`
- [ ] Constantes em `constants/`

### Supabase
- [ ] Zero imports de `@supabase/supabase-js` em componentes
- [ ] Zero chamadas `supabase.from()` em componentes
- [ ] Todas as chamadas passam pelo `apiClient`
- [ ] `apiClient` usa adapter pattern (supabase vs api por env)

### Qualidade
- [ ] Loading states em todos os fetches
- [ ] Error handling em todas as chamadas assíncronas
- [ ] Toast de erro com mensagem útil (não genérica)
- [ ] Formulários validados com zod (já feito pelo Lovable)
- [ ] Memoização apenas onde necessário (useMemo para cálculos caros)

### Segurança
- [ ] Nenhuma API key/secret no código frontend
- [ ] Valores financeiros finais calculados no backend
- [ ] Inputs sanitizados antes de enviar para API
- [ ] Nenhum `dangerouslySetInnerHTML`

---

## Regras do Agent

1. **Preservar funcionalidade** — a refatoração não pode mudar o comportamento visível
2. **Manter o design** — o visual/CSS/Tailwind do Lovable é mantido intacto
3. **Incremental** — refatorar um componente por vez, testar, seguir para o próximo
4. **Comentar decisões** — quando mover lógica de negócio para hook, comentar a motivação
5. **Não reescrever do zero** — extrair e reorganizar, não recriar
6. **Compatível com Lovable** — se o PO precisa continuar iterando no Lovable, manter o adapter pattern funcionando com VITE_API_MODE=supabase
