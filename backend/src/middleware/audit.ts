import { Request, Response, NextFunction } from 'express';
import { prisma } from '../app';
import { STAFF_ROLES } from './auth';

const MUTATING = new Set(['POST', 'PUT', 'PATCH', 'DELETE']);
// Login e webhook não são ações da equipe sobre dados
const IGNORED_PREFIXES = ['/auth', '/webhook'];

// Registra quem alterou o quê (método, rota, status). O corpo nunca é salvo:
// pode conter senha ou dado pessoal. A gravação não atrasa nem derruba a resposta.
export function auditLog(req: Request, res: Response, next: NextFunction) {
  if (!MUTATING.has(req.method) || IGNORED_PREFIXES.some((p) => req.path.startsWith(p))) {
    return next();
  }

  res.on('finish', () => {
    const user = req.user; // preenchido pelo requireAuth dentro do router
    if (!user || !STAFF_ROLES.includes(user.role)) return;

    prisma.auditLog
      .create({
        data: {
          userId: user.userId,
          userEmail: user.email,
          role: user.role,
          method: req.method,
          path: (req.originalUrl || req.path).split('?')[0].slice(0, 300),
          statusCode: res.statusCode,
          ip: req.ip?.slice(0, 64) ?? null,
        },
      })
      .catch((err) => console.error('[Audit] falha ao registrar:', err?.message || err));
  });

  next();
}
