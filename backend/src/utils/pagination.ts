export interface Pagination {
  limit: number;
  offset: number;
}

// ?limit=&offset= opcionais. Sem parâmetros devolve até defaultLimit itens,
// o que mantém compatível o app que ainda não pagina.
export function parsePagination(
  query: Record<string, unknown>,
  { defaultLimit, maxLimit }: { defaultLimit: number; maxLimit: number },
): Pagination {
  const rawLimit = parseInt(String(query.limit ?? defaultLimit), 10);
  const rawOffset = parseInt(String(query.offset ?? 0), 10);
  return {
    limit: Math.min(Math.max(Number.isFinite(rawLimit) ? rawLimit : defaultLimit, 1), maxLimit),
    offset: Math.max(Number.isFinite(rawOffset) ? rawOffset : 0, 0),
  };
}
