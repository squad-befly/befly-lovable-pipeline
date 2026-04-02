// services/api-client.ts
// Adapter pattern: mesma interface, backend intercambiável via env
// VITE_API_MODE=supabase → Lovable/prototipação
// VITE_API_MODE=api      → NestJS produção

import { supabase } from "@/integrations/supabase/client";
import { httpClient } from "./http-client";
import type { Package, CreatePreSaleDto } from "@/types/pre-sale";

const mode = import.meta.env.VITE_API_MODE ?? "supabase";

function dual<TArgs extends unknown[], TResult>(
  supabaseImpl: (...args: TArgs) => Promise<TResult>,
  apiImpl: (...args: TArgs) => Promise<TResult>,
): (...args: TArgs) => Promise<TResult> {
  return mode === "supabase" ? supabaseImpl : apiImpl;
}

export const apiClient = {
  packages: {
    listActive: dual<[], Package[]>(
      // Supabase (prototipação Lovable)
      async () => {
        const { data, error } = await supabase
          .from("packages")
          .select("*")
          .eq("is_active", true)
          .order("departure_date");
        if (error) throw new Error(error.message);
        return (data ?? []) as Package[];
      },
      // API NestJS (produção)
      async () => httpClient.get<Package[]>("/packages?active=true"),
    ),
  },

  preSales: {
    create: dual<[CreatePreSaleDto], { id: string }>(
      async (payload) => {
        const { data, error } = await supabase
          .from("pre_sales")
          .insert(payload)
          .select("id")
          .single();
        if (error) throw new Error(error.message);
        return data as { id: string };
      },
      async (payload) => httpClient.post<{ id: string }>("/pre-sales", payload),
    ),
  },
};
