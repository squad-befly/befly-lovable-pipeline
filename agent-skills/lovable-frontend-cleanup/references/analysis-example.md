# Análise: PreSaleForm.tsx (Lovable → Produção)

## Resumo

| Métrica | Antes (Lovable) | Depois (Produção) |
|---|---|---|
| Linhas no componente principal | ~600 | ~120 |
| Arquivos | 1 | 12 |
| useState no componente | 8 | 0 (delegado a hooks) |
| useMemo no componente | 4 | 0 (delegado a hooks) |
| Imports de supabase | 1 direto | 0 (via apiClient) |
| Constantes hardcoded | 5 | 0 (em constants/) |
| Violações de hooks React | 3 | 0 |
| Error handling em fetches | 0 | 3 |
| Loading states | 0 | 2 |

---

## Problemas Encontrados e Correções

### CRITICAL: useState dentro de render callback (3 ocorrências)

**Linhas:** ~380, ~430, ~460 (cada FormField de quarto)

```tsx
// ❌ Lovable gera isso — VIOLA regra de hooks React
<FormField
  render={({ field }) => {
    const [display, setDisplay] = useState(String(field.value));
    //     ^^^^^^^^ Hook condicional! React pode crashar.
```

**Fix:** Extraído para `<NumericInput>` — componente que encapsula o padrão.

---

### CRITICAL: IIFE no JSX (2 ocorrências)

**Linhas:** ~270-330 (PackageSelector), ~340-400 (DateRangePicker)

```tsx
// ❌ Lovable gera blocos {(() => { ... })()} com 60+ linhas
{(() => {
  const getDisplayName = (name: string) => ...;
  const nameSet = new Set<string>();
  packages.forEach((p) => nameSet.add(...));
  const uniqueNames = [...nameSet].sort();
  const filteredByName = selectedPackageName ? ... : [];
  return (
    <>
      <Select>...</Select>
      {selectedPackageName && <Select>...</Select>}
    </>
  );
})()}
```

**Fix:** Lógica movida para `usePackages()` hook, JSX para `<PackageSelector>`.

---

### HIGH: Supabase direto no componente

**Linha:** ~135

```tsx
// ❌ Import direto e chamada inline
import { supabase } from "@/integrations/supabase/client";

useEffect(() => {
  supabase
    .from("packages")
    .select("*")
    .eq("is_active", true)
    .then(({ data }) => { if (data) setPackages(data); });
}, []);
```

**Fix:** Chamadas movidas para `apiClient.packages.listActive()` com adapter pattern.

---

### HIGH: Cálculo financeiro no frontend (~120 linhas)

**Linhas:** ~170-290

Toda a lógica de pricing (base, extras, desconto, early/late) está em um `useMemo` dentro do componente. Isso é:
1. Duplicação — o backend também precisa calcular (source of truth)
2. Risco — usuário pode manipular via DevTools
3. Manutenção — mudança de regra exige deploy de frontend E backend

**Fix:** Extraído para `usePriceCalculation()` hook. Em produção, o cálculo final deve vir do backend via `apiClient.preSales.calculatePrice()`.

---

### HIGH: Zero error handling nos fetches

**Linha:** ~135

```tsx
// ❌ Se o fetch falhar, nada acontece — usuário vê lista vazia
.then(({ data }) => { if (data) setPackages(data); });
```

**Fix:** `usePackages()` retorna `{ isLoading, error, refetch }` para tratamento adequado.

---

### MEDIUM: Constantes hardcoded no componente

**Linhas:** ~155-165

```tsx
// ❌ Magic numbers espalhados
const EXTRA_NIGHT_RATES = { 4: { single: 700, double: 425 }, ... };
const DISCOUNT_RATES = { 4: 350, 5: 450 };
// ... e 0.25 (comissão), 600 (ticket advance), 141 (idade max)
```

**Fix:** Movido para `constants/pricing.ts` com nomes semânticos e comentários.

---

### MEDIUM: Interfaces e schemas Zod inline

**Linhas:** ~30-65

```tsx
// ❌ Interface Package + formSchema dentro do componente
interface Package { ... }
const formSchema = z.object({ ... });
```

**Fix:** Movido para `types/pre-sale.ts`, exportado para reuso em hooks e services.

---

### LOW: Componente monolítico de 600 linhas

O componente faz tudo: fetch, cálculo, validação, render de 8 seções diferentes.

**Fix:** Decomposto em:

```
components/pre-sale/
  PreSaleForm.tsx          ← orquestrador (~120 linhas)
  PackageSelector.tsx      ← 2 dropdowns (nome + estrelas)
  DateRangePicker.tsx      ← calendário com range
  ChildrenManager.tsx      ← adicionar/remover crianças
  RoomAllocator.tsx        ← 3 inputs de quarto + validações
  PriceSummary.tsx         ← memória de cálculo
  CommissionBreakdown.tsx  ← comissão + repasse

hooks/
  usePackages.ts           ← fetch + seleção
  usePriceCalculation.ts   ← toda a lógica de preço
```

---

## Estrutura Final

```
src/
├── components/
│   ├── pre-sale/
│   │   ├── PreSaleForm.tsx           ← ~120 linhas
│   │   ├── PackageSelector.tsx
│   │   ├── DateRangePicker.tsx
│   │   ├── ChildrenManager.tsx
│   │   ├── RoomAllocator.tsx
│   │   ├── PriceSummary.tsx
│   │   └── CommissionBreakdown.tsx
│   └── ui/
│       └── NumericInput.tsx          ← fix do hook violation
├── hooks/
│   ├── usePackages.ts
│   └── usePriceCalculation.ts
├── services/
│   ├── api-client.ts                 ← adapter Supabase ↔ API
│   └── http-client.ts
├── constants/
│   └── pricing.ts
└── types/
    └── pre-sale.ts
```

---

## Compatibilidade com Lovable

O PO pode continuar iterando no Lovable normalmente. Quando o DEV roda `npm run lovable:sync`, o diff é aplicado sobre `apps/frontend/`. O adapter pattern garante que:

- Com `VITE_API_MODE=supabase` → tudo funciona com o backend do Lovable
- Com `VITE_API_MODE=api` → tudo aponta para NestJS de produção
- O PO nunca precisa saber que o backend mudou
