import { Request, Response, NextFunction } from 'express';
import jwt from 'jsonwebtoken';
import { prisma } from '../app';

export const STAFF_ROLES = ['admin', 'barber'];

export function getJwtSecret(): string {
  const secret = process.env.JWT_SECRET;
  if (!secret || secret === 'secret' || secret.length < 32) {
    if (process.env.NODE_ENV === 'production') {
      throw new Error('FATAL: JWT_SECRET must be securely configured with at least 32 characters in production.');
    }
    return 'dev_super_secret_jwt_key_barber_osbao_2026_minimum_32_chars';
  }
  return secret;
}

export interface AuthPayload {
  userId: string;
  email: string;
  role: string;
}

interface TokenClaims {
  userId: string;
  email: string;
  role: string;
  tv?: number;
}

declare global {
  namespace Express {
    interface Request {
      user?: AuthPayload;
    }
  }
}

// ---------------------------------------------------------------------------
// Cache curto do usuário autenticado: evita 1 consulta ao banco por request,
// mas mantém a revogação quase imediata (invalidateAuthCache é chamado quando
// perfil/senha mudam ou o usuário é excluído).
// ---------------------------------------------------------------------------
interface CachedUser {
  email: string;
  role: string;
  tokenVersion: number;
  expiresAt: number;
}
const AUTH_CACHE_TTL_MS = 30_000;
const AUTH_CACHE_MAX = 5_000;
const authCache = new Map<string, CachedUser>();

export function invalidateAuthCache(userId?: string) {
  if (userId) authCache.delete(userId);
  else authCache.clear();
}

async function loadUser(userId: string): Promise<CachedUser | null> {
  const now = Date.now();
  const cached = authCache.get(userId);
  if (cached && cached.expiresAt > now) return cached;

  const user = await prisma.user.findUnique({
    where: { id: userId },
    select: { email: true, role: true, tokenVersion: true },
  });
  if (!user) {
    authCache.delete(userId);
    return null;
  }

  if (authCache.size >= AUTH_CACHE_MAX) {
    const oldestKey = authCache.keys().next().value;
    if (oldestKey) authCache.delete(oldestKey);
  }
  const entry: CachedUser = {
    email: user.email,
    role: user.role || 'client',
    tokenVersion: user.tokenVersion ?? 0,
    expiresAt: now + AUTH_CACHE_TTL_MS,
  };
  authCache.set(userId, entry);
  return entry;
}

type ResolveResult =
  | { ok: true; user: AuthPayload }
  | { ok: false; status: number; error: string };

async function resolveToken(authHeader: string | undefined): Promise<ResolveResult> {
  if (!authHeader) {
    return { ok: false, status: 401, error: 'Token de autenticação não fornecido' };
  }

  const parts = authHeader.split(' ');
  if (parts.length !== 2 || parts[0] !== 'Bearer') {
    return { ok: false, status: 401, error: 'Formato de token inválido. Esperado: Bearer <token>' };
  }

  let claims: TokenClaims;
  try {
    claims = jwt.verify(parts[1], getJwtSecret(), { algorithms: ['HS256'] }) as TokenClaims;
  } catch (err: any) {
    if (err?.name === 'TokenExpiredError') {
      return { ok: false, status: 401, error: 'Token expirado. Por favor, faça login novamente.' };
    }
    return { ok: false, status: 401, error: 'Token inválido ou não autorizado' };
  }

  if (!claims?.userId) {
    return { ok: false, status: 401, error: 'Token inválido ou não autorizado' };
  }

  const user = await loadUser(claims.userId);
  // Usuário excluído ou token emitido antes de troca de senha/perfil
  if (!user || (claims.tv ?? 0) !== user.tokenVersion) {
    return { ok: false, status: 401, error: 'Sessão encerrada. Por favor, faça login novamente.' };
  }

  // O perfil vem do banco, nunca do token: rebaixar um admin tem efeito imediato.
  return { ok: true, user: { userId: claims.userId, email: user.email, role: user.role } };
}

export async function requireAuth(req: Request, res: Response, next: NextFunction) {
  try {
    const result = await resolveToken(req.headers.authorization);
    if (!result.ok) {
      return res.status(result.status).json({ error: result.error });
    }
    req.user = result.user;
    next();
  } catch (err) {
    next(err);
  }
}

export function requireRole(allowedRoles: string[]) {
  return (req: Request, res: Response, next: NextFunction) => {
    if (!req.user || !allowedRoles.includes(req.user.role)) {
      return res.status(403).json({ error: 'Acesso negado: privilégios insuficientes' });
    }
    next();
  };
}

export function isStaff(req: Request): boolean {
  return !!req.user && STAFF_ROLES.includes(req.user.role);
}

export async function optionalAuth(req: Request, _res: Response, next: NextFunction) {
  if (!req.headers.authorization) return next();
  try {
    const result = await resolveToken(req.headers.authorization);
    if (result.ok) req.user = result.user;
  } catch {
    // Opcional: segue como anônimo
  }
  next();
}
