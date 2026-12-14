import { Response } from 'express';

/**
 * Resposta de erro padronizada: nunca expõe mensagem interna (Prisma revela tabelas/colunas).
 * Os detalhes vão só para o log do servidor.
 */
export function handleSafeError(res: Response, error: any, defaultMessage: string = 'Erro interno no servidor') {
  const code: string | undefined = error?.code;

  // Registro não encontrado (update/delete em id inexistente)
  if (code === 'P2025') {
    return res.status(404).json({ error: 'Registro não encontrado' });
  }
  // Violação de unicidade
  if (code === 'P2002') {
    return res.status(409).json({ error: 'Já existe um registro com estes dados' });
  }
  // Violação de chave estrangeira
  if (code === 'P2003') {
    return res.status(409).json({ error: 'Registro está vinculado a outros dados' });
  }

  console.error('[API Error]:', error?.message || error);
  if (process.env.NODE_ENV === 'development') {
    return res.status(500).json({ error: error?.message || defaultMessage });
  }
  return res.status(500).json({ error: defaultMessage });
}
