import crypto from 'crypto';
import jwt from 'jsonwebtoken';
import { prisma } from '../app';
import { getJwtSecret } from '../middleware/auth';

// Access token curto (vai em toda requisição) + refresh token longo e opaco,
// trocado a cada uso. Um access token vazado vale no máximo ACCESS_TOKEN_TTL.
const ACCESS_TOKEN_TTL = process.env.ACCESS_TOKEN_TTL || '30m';
const REFRESH_TOKEN_DAYS = Number(process.env.REFRESH_TOKEN_DAYS) || 30;

// Duas abas (ou uma requisição repetida) podem renovar o mesmo token quase ao
// mesmo tempo. Dentro desta janela isso não é tratado como roubo.
const REUSE_GRACE_MS = 30_000;

interface SessionUser {
  id: string;
  email: string;
  role?: string | null;
  tokenVersion?: number | null;
}

export interface SessionTokens {
  token: string;
  refreshToken: string;
}

export type RefreshResult =
  | { ok: true; tokens: SessionTokens; userId: string }
  | { ok: false; error: string };

function hashToken(raw: string): string {
  return crypto.createHash('sha256').update(raw).digest('hex');
}

export function generateAccessToken(user: SessionUser): string {
  return jwt.sign(
    {
      userId: user.id,
      email: user.email,
      role: user.role || 'client',
      tv: user.tokenVersion ?? 0,
    },
    getJwtSecret(),
    {
      algorithm: 'HS256',
      expiresIn: ACCESS_TOKEN_TTL as jwt.SignOptions['expiresIn'],
    },
  );
}

async function createRefreshToken(user: SessionUser, familyId: string): Promise<string> {
  const raw = crypto.randomBytes(32).toString('base64url');
  await prisma.refreshToken.create({
    data: {
      userId: user.id,
      tokenHash: hashToken(raw),
      familyId,
      tokenVersion: user.tokenVersion ?? 0,
      expiresAt: new Date(Date.now() + REFRESH_TOKEN_DAYS * 24 * 60 * 60 * 1000),
    },
  });

  // Limpeza ocasional dos tokens vencidos
  if (Math.random() < 0.02) {
    prisma.refreshToken
      .deleteMany({ where: { expiresAt: { lt: new Date() } } })
      .catch(() => undefined);
  }
  return raw;
}

export async function issueSession(user: SessionUser): Promise<SessionTokens> {
  const refreshToken = await createRefreshToken(user, crypto.randomUUID());
  return { token: generateAccessToken(user), refreshToken };
}

export async function rotateSession(rawToken: unknown): Promise<RefreshResult> {
  const invalid = { ok: false as const, error: 'Sessão expirada. Faça login novamente.' };
  if (typeof rawToken !== 'string' || rawToken.length < 20 || rawToken.length > 200) {
    return invalid;
  }

  const stored = await prisma.refreshToken.findUnique({
    where: { tokenHash: hashToken(rawToken) },
    include: { user: { select: { id: true, email: true, role: true, tokenVersion: true } } },
  });
  if (!stored) return invalid;

  const now = Date.now();
  if (stored.expiresAt.getTime() <= now) return invalid;

  // Senha ou perfil mudou depois que o token foi emitido
  if (stored.tokenVersion !== (stored.user.tokenVersion ?? 0)) {
    await revokeFamily(stored.familyId);
    return invalid;
  }

  if (stored.revokedAt) return invalid;

  if (!stored.rotatedAt) {
    // Marca como trocado só se ninguém trocou antes (corrida entre duas renovações)
    const { count } = await prisma.refreshToken.updateMany({
      where: { id: stored.id, rotatedAt: null, revokedAt: null },
      data: { rotatedAt: new Date(now) },
    });
    if (count === 0) {
      const fresh = await prisma.refreshToken.findUnique({ where: { id: stored.id } });
      if (!fresh || fresh.revokedAt) return invalid;
      stored.rotatedAt = fresh.rotatedAt;
    }
  }

  if (stored.rotatedAt && now - stored.rotatedAt.getTime() > REUSE_GRACE_MS) {
    // Token já trocado sendo usado de novo bem depois: provável vazamento.
    // Encerra a família inteira, inclusive o token que o dono legítimo tem agora.
    await revokeFamily(stored.familyId);
    return invalid;
  }

  const refreshToken = await createRefreshToken(stored.user, stored.familyId);
  return {
    ok: true,
    userId: stored.user.id,
    tokens: { token: generateAccessToken(stored.user), refreshToken },
  };
}

async function revokeFamily(familyId: string) {
  await prisma.refreshToken.updateMany({
    where: { familyId, revokedAt: null },
    data: { revokedAt: new Date() },
  });
}

export async function revokeSession(rawToken: unknown): Promise<void> {
  if (typeof rawToken !== 'string' || rawToken.length > 200) return;
  const stored = await prisma.refreshToken.findUnique({ where: { tokenHash: hashToken(rawToken) } });
  if (stored) await revokeFamily(stored.familyId);
}
