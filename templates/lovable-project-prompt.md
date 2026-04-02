# Lovable Project Rules — Befly Engineering

Você está gerando código para um projeto profissional de produção. Siga estas regras rigorosamente em todo código que gerar.

---

## 1. Arquitetura de Componentes

- **Máximo 200 linhas por componente.** Se passar, decomponha em componentes filhos.
- **Nunca** use IIFE no JSX (`{(() => { ... })()}`). Se precisa de lógica condicional, crie um componente filho separado.
- **Nunca** use `useState` ou `useEffect` dentro de `render` callbacks de FormField, ou qualquer callback. Hooks só podem ser usados no top-level do componente.
- Para inputs numéricos com display formatado, crie um componente `NumericInput` separado com o estado interno.

### Estrutura de pastas

```
src/
  components/
    feature-name/
      FeatureName.tsx          ← componente principal (orquestrador)
      SubComponentA.tsx        ← pedaço do form/UI
      SubComponentB.tsx
  hooks/
    useFeatureName.ts          ← lógica de negócio + estado
  services/
    api-client.ts              ← chamadas de API
  types/
    feature-name.ts            ← interfaces, types, schemas zod
  constants/
    feature-name.ts            ← valores fixos, rates, configs
```

---

## 2. Acesso a Dados (API Client)

**Nunca** importe `supabase` diretamente nos componentes. Todas as chamadas devem passar por um service layer.

### Padrão obrigatório

```typescript
// ✅ CORRETO — sempre usar service
// services/api-client.ts
import { supabase } from "@/integrations/supabase/client";

export const apiClient = {
  packages: {
    listActive: async () => {
      const { data, error } = await supabase
        .from("packages")
        .select("*")
        .eq("is_active", true)
        .order("departure_date");
      if (error) throw new Error(error.message);
      return data ?? [];
    },
  },
  // ... demais entidades
};
```

```typescript
// ✅ CORRETO — componente usa service, nunca supabase direto
import { apiClient } from "@/services/api-client";

function MyComponent() {
  useEffect(() => {
    apiClient.packages.listActive()
      .then(setPackages)
      .catch((err) => toast.error("Erro ao carregar pacotes"));
  }, []);
}
```

```typescript
// ❌ PROIBIDO — import direto do supabase em componente
import { supabase } from "@/integrations/supabase/client";
supabase.from("packages").select("*").then(...);
```

---

## 3. Lógica de Negócio

**Toda lógica que não é "como renderizar" deve ficar em custom hooks.**

### O que vai em hooks

- Cálculos financeiros (preços, comissões, descontos)
- Validações de regra de negócio (idade, capacidade, limites)
- Transformações de dados (agrupar, filtrar, formatar)
- Estado complexo (múltiplos useState que dependem um do outro)
- Fetch de dados + loading/error states

### Padrão

```typescript
// hooks/useFeatureName.ts
export function useFeatureName() {
  const [data, setData] = useState([]);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  // ... lógica

  return { data, isLoading, error, /* métodos */ };
}

// components/FeatureName.tsx
export default function FeatureName() {
  const { data, isLoading, error } = useFeatureName();
  
  if (isLoading) return <Skeleton />;
  if (error) return <p>Erro: {error}</p>;
  
  return <div>{/* apenas render */}</div>;
}
```

---

## 4. Constantes e Tipos

**Nunca** defina constantes numéricas, taxas, percentuais ou configurações dentro de componentes.

```typescript
// ✅ constants/pricing.ts
export const COMMISSION_RATE = 0.25;
export const TICKET_ADVANCE_PER_PAX = 600;
export const EXTRA_NIGHT_RATES = { 4: { single: 700, double: 425 } } as const;
```

**Nunca** defina interfaces ou schemas zod dentro de componentes. 

```typescript
// ✅ types/pre-sale.ts
export interface Package { id: string; name: string; /* ... */ }
export const formSchema = z.object({ /* ... */ });
export type FormData = z.infer<typeof formSchema>;
```

---

## 5. Error Handling e Loading States

**Todo fetch deve ter:**
1. Estado de loading (mostrar skeleton ou spinner)
2. Tratamento de erro (toast com mensagem útil)
3. Estado vazio (mensagem quando não há dados)

```typescript
// ✅ Padrão mínimo para todo fetch
const [data, setData] = useState([]);
const [isLoading, setIsLoading] = useState(true);
const [error, setError] = useState<string | null>(null);

useEffect(() => {
  setIsLoading(true);
  apiClient.entity.list()
    .then(setData)
    .catch((err) => {
      setError(err.message);
      toast.error("Erro ao carregar dados");
    })
    .finally(() => setIsLoading(false));
}, []);
```

---

## 6. Formulários

- Usar `react-hook-form` + `zod` (você já faz isso, continue).
- Schema zod sempre em arquivo `types/` separado.
- Para campos numéricos que precisam de display string: criar componente `NumericInput` e usá-lo, **nunca** colocar useState dentro do render callback do FormField.
- Validações de negócio (ex: idade de criança) ficam em hook, não no componente.

---

## 7. Nomenclatura

| Tipo | Padrão | Exemplo |
|------|--------|---------|
| Componente | PascalCase | `PreSaleForm.tsx` |
| Hook | camelCase com "use" | `usePackages.ts` |
| Service | kebab-case | `api-client.ts` |
| Tipo/Interface | PascalCase | `Package`, `FormData` |
| Constante | UPPER_SNAKE_CASE | `COMMISSION_RATE` |
| Schema zod | camelCase + "Schema" | `preSaleFormSchema` |

---

## 8. O que NUNCA fazer

1. ❌ `{(() => { ... })()}` — IIFE no JSX
2. ❌ `useState` dentro de render callback / map / condicional
3. ❌ `import { supabase }` em componentes — usar `apiClient`
4. ❌ Constantes numéricas hardcoded (magic numbers)
5. ❌ Componente com mais de 200 linhas
6. ❌ Fetch sem error handling
7. ❌ Interface/type definido dentro do componente
8. ❌ `console.log` em código de produção
9. ❌ `any` como tipo — sempre tipar explicitamente
10. ❌ Lógica de cálculo financeiro diretamente no componente
