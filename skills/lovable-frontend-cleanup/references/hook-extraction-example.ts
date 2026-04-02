// hooks/usePriceCalculation.ts
// Extraído: toda a lógica de cálculo de preço que estava inline no PreSaleForm
// ~120 linhas de useMemo movidas para hook dedicado

import { useMemo } from "react";
import { EXTRA_NIGHT_RATES, DISCOUNT_RATES } from "@/constants/pricing";
import type { Package, PriceBreakdown } from "@/types/pre-sale";

interface PriceCalculationInput {
  selectedPackage: Package | null;
  adultsCount: number;
  childrenCount: number;
  roomsDoubleCouple: number;
  roomsDoubleSingle: number;
  roomsSingle: number;
  checkinDate?: Date;
  checkoutDate?: Date;
  earlyCheckin: boolean;
  lateCheckout: boolean;
}

/** Parse "YYYY-MM-DD" sem timezone offset */
function parseDateSafe(d: string): Date {
  const [y, m, day] = d.split("-").map(Number);
  return new Date(y, m - 1, day);
}

function daysBetween(a: Date, b: Date): number {
  return Math.round((b.getTime() - a.getTime()) / (1000 * 60 * 60 * 24));
}

export function usePriceCalculation(input: PriceCalculationInput): PriceBreakdown | null {
  return useMemo(() => {
    const { selectedPackage: pkg } = input;
    if (!pkg) return null;

    // Distribuição de pax em quartos
    const doubleSpots = (input.roomsDoubleCouple + input.roomsDoubleSingle) * 2;
    const childrenInDouble = Math.min(input.childrenCount, doubleSpots);
    const adultsInDoubleActual = Math.min(input.adultsCount, doubleSpots - childrenInDouble);
    const adultsInSingleActual = input.roomsSingle;

    // Preço base por tipo de acomodação
    const adultDoubleCost = adultsInDoubleActual * pkg.price_double_adult;
    const childDoubleCost = childrenInDouble * pkg.price_double_child;
    const singleCost = adultsInSingleActual * pkg.price_single;
    const basePrice = adultDoubleCost + childDoubleCost + singleCost;

    // Diárias extras / desconto
    let extraNightsCost = 0;
    let discountAmount = 0;
    let extraNightsCount = 0;
    let discountNightsCount = 0;
    let extraDoubleRate = 0;
    let extraSingleRate = 0;
    let discountPerPax = 0;

    if (
      input.checkinDate &&
      input.checkoutDate &&
      pkg.default_checkin_date &&
      pkg.default_checkout_date
    ) {
      const defaultCheckin = parseDateSafe(pkg.default_checkin_date);
      const defaultCheckout = parseDateSafe(pkg.default_checkout_date);
      const defaultNights = daysBetween(defaultCheckin, defaultCheckout);
      const selectedNights = daysBetween(input.checkinDate, input.checkoutDate);
      const diff = selectedNights - defaultNights;

      const rates = EXTRA_NIGHT_RATES[pkg.stars];

      if (diff > 0 && rates) {
        extraNightsCount = diff;
        extraDoubleRate = rates.double;
        extraSingleRate = rates.single;
        const paxInDouble = adultsInDoubleActual + childrenInDouble;
        extraNightsCost =
          extraNightsCount * (paxInDouble * rates.double + adultsInSingleActual * rates.single);
      } else if (diff < 0) {
        const isFinais = pkg.name.toLowerCase().includes("finais");
        if (!isFinais) {
          discountNightsCount = Math.min(1, Math.abs(diff));
          discountPerPax = DISCOUNT_RATES[pkg.stars] ?? 0;
          const totalPaxForDiscount = adultsInDoubleActual + childrenInDouble + adultsInSingleActual;
          discountAmount = discountNightsCount * discountPerPax * totalPaxForDiscount;
        }
      }
    }

    // Early check-in / Late checkout (cada = 1 diária extra)
    let earlyCheckinCost = 0;
    let lateCheckoutCost = 0;
    const rates = EXTRA_NIGHT_RATES[pkg.stars];
    if (rates) {
      const paxInDouble = adultsInDoubleActual + childrenInDouble;
      const oneNightCost = paxInDouble * rates.double + adultsInSingleActual * rates.single;
      if (input.earlyCheckin) earlyCheckinCost = oneNightCost;
      if (input.lateCheckout) lateCheckoutCost = oneNightCost;
    }

    const total = Math.max(
      0,
      basePrice + extraNightsCost - discountAmount + earlyCheckinCost + lateCheckoutCost,
    );

    return {
      basePrice,
      extraNightsCost,
      discountAmount,
      earlyCheckinCost,
      lateCheckoutCost,
      total,
      adultsInDoubleActual,
      childrenInDouble,
      adultsInSingleActual,
      adultDoubleCost,
      childDoubleCost,
      singleCost,
      extraNightsCount,
      discountNightsCount,
      extraDoubleRate,
      extraSingleRate,
      discountPerPax,
      pkg,
    };
  }, [
    input.selectedPackage,
    input.adultsCount,
    input.childrenCount,
    input.roomsDoubleCouple,
    input.roomsDoubleSingle,
    input.roomsSingle,
    input.checkinDate,
    input.checkoutDate,
    input.earlyCheckin,
    input.lateCheckout,
  ]);
}

/** Formata valor em USD com separador brasileiro */
export function formatUsd(value: number): string {
  return value.toLocaleString("pt-BR", {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}
