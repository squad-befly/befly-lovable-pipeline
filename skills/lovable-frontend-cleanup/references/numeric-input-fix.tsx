// components/ui/NumericInput.tsx
// FIX: Lovable coloca useState dentro do render callback do FormField.
// Isso viola a regra de hooks do React (hooks não podem ser condicionais).
// Este componente encapsula o padrão "display string ↔ numeric value"
// de forma segura como componente separado.

import { useState, useEffect } from "react";
import { Input } from "@/components/ui/input";

interface NumericInputProps {
  value: number;
  onChange: (value: number) => void;
  min?: number;
  placeholder?: string;
  className?: string;
}

export function NumericInput({
  value,
  onChange,
  min = 0,
  placeholder,
  className,
}: NumericInputProps) {
  const [display, setDisplay] = useState(String(value ?? ""));

  // Sync quando o valor externo muda (ex: form.setValue)
  useEffect(() => {
    if (String(value) !== display) {
      setDisplay(String(value));
    }
  }, [value]);

  return (
    <Input
      type="text"
      inputMode="numeric"
      value={display}
      placeholder={placeholder}
      className={className}
      onChange={(e) => setDisplay(e.target.value.replace(/[^0-9]/g, ""))}
      onBlur={() => {
        const parsed = parseInt(display) || min;
        const clamped = Math.max(min, parsed);
        onChange(clamped);
        setDisplay(String(clamped));
      }}
    />
  );
}
