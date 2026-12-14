/**
 * Normaliza um celular brasileiro para apenas dígitos nacionais (DDD + número).
 * Ex.: "+55 (42) 99999-0000" -> "42999990000"
 */
export function normalizeBrPhone(raw: string | null | undefined): string {
  let digits = String(raw ?? '').replace(/\D/g, '');
  if (digits.startsWith('55') && (digits.length === 12 || digits.length === 13)) {
    digits = digits.substring(2);
  }
  return digits;
}

export function isValidBrPhone(national: string): boolean {
  return /^\d{10,11}$/.test(national);
}

/**
 * Todas as formas em que um mesmo número pode estar gravado no banco.
 * Usado com `{ phone: { in: phoneVariants(x) } }`: igualdade exata (usa índice)
 * e sem o risco de `contains`, que casava números diferentes.
 */
export function phoneVariants(raw: string | null | undefined): string[] {
  const n = normalizeBrPhone(raw);
  if (!isValidBrPhone(n)) return [];
  const ddd = n.substring(0, 2);
  const local = n.substring(2);
  const head = local.length === 9 ? local.substring(0, 5) : local.substring(0, 4);
  const tail = local.substring(head.length);
  return Array.from(
    new Set([
      n,
      `55${n}`,
      `+55${n}`,
      `(${ddd}) ${head}-${tail}`,
      `(${ddd})${head}-${tail}`,
      `(${ddd}) ${local}`,
      `${ddd} ${head}-${tail}`,
      `${ddd} ${local}`,
      `+55 (${ddd}) ${head}-${tail}`,
      `+55 ${ddd} ${head}-${tail}`,
    ]),
  );
}
