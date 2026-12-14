import { Request, Response } from 'express';
import crypto from 'crypto';
import { prisma } from '../app';
import bcrypt from 'bcryptjs';
import { OAuth2Client } from 'google-auth-library';
import { getJwtSecret } from '../middleware/auth';
import { handleSafeError } from '../middleware/errorHandler';
import { WhatsAppService } from '../services/whatsappService';
import { issueSession, rotateSession, revokeSession } from '../services/sessionService';
import { normalizeBrPhone, isValidBrPhone, phoneVariants } from '../utils/phone';

export const MIN_PASSWORD_LENGTH = 8;

// Marcador para contas sem senha (Google, celular, convidado, bot).
// Não é um hash bcrypt válido, então nenhuma senha digitada consegue casar com ele.
export const UNUSABLE_PASSWORD = '!no-password-login';

const MAX_FAILED_LOGINS = 5;
const LOCK_MINUTES = 15;

const OTP_TTL_MS = 5 * 60 * 1000;
const OTP_MAX_ATTEMPTS = 5;
const OTP_MAX_REQUESTS_PER_WINDOW = 3;
const OTP_REQUEST_WINDOW_MS = 15 * 60 * 1000;

// Hash real usado só para igualar o tempo de resposta quando o e-mail não existe
const DUMMY_HASH = bcrypt.hashSync('timing-equalizer-not-a-password', 10);

const isProduction = () => process.env.NODE_ENV === 'production';

function sanitizeUser(user: any) {
  return {
    id: user.id,
    email: user.email,
    name: user.name || 'Usuário',
    phone: user.phone || '',
    role: user.role || 'client',
    avatarUrl: user.avatarUrl || null,
    createdAt: user.createdAt,
  };
}

async function sendSession(res: Response, user: any, status = 200) {
  const tokens = await issueSession(user);
  return res.status(status).json({ ...tokens, user: sanitizeUser(user) });
}

// 1. Registro tradicional (Email + Senha)
export async function register(req: Request, res: Response) {
  try {
    const { email, password, name, phone } = req.body;

    if (!email || typeof email !== 'string' || !email.includes('@')) {
      return res.status(400).json({ error: 'E-mail válido é obrigatório' });
    }
    if (!password || typeof password !== 'string' || password.length < MIN_PASSWORD_LENGTH) {
      return res.status(400).json({ error: `Senha deve conter no mínimo ${MIN_PASSWORD_LENGTH} caracteres` });
    }

    const cleanEmail = email.trim().toLowerCase();
    const cleanName = String(name || '').trim().slice(0, 100);
    const cleanPhone = String(phone || '').trim().slice(0, 30);

    const existingUser = await prisma.user.findUnique({ where: { email: cleanEmail } });
    if (existingUser) {
      return res.status(409).json({ error: 'Já existe uma conta cadastrada com este e-mail' });
    }

    const hashedPassword = await bcrypt.hash(password, 10);

    // Contas criadas publicamente são SEMPRE 'client'. Perfis de equipe só via /users (admin).
    const user = await prisma.user.create({
      data: {
        email: cleanEmail,
        password: hashedPassword,
        name: cleanName || 'Novo Cliente',
        phone: cleanPhone,
        role: 'client',
      },
    });

    return sendSession(res, user, 201);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao registrar usuário');
  }
}

// 2. Login tradicional (Email + Senha) com bloqueio por conta
export async function login(req: Request, res: Response) {
  try {
    const { email, password } = req.body;

    if (!email || !password || typeof email !== 'string' || typeof password !== 'string') {
      return res.status(400).json({ error: 'E-mail e senha são obrigatórios' });
    }

    const cleanEmail = email.trim().toLowerCase();
    const user = await prisma.user.findUnique({ where: { email: cleanEmail } });

    if (!user) {
      // Custo semelhante ao caminho com usuário, para não revelar quais e-mails existem
      await bcrypt.compare(password, DUMMY_HASH);
      return res.status(401).json({ error: 'E-mail ou senha incorretos' });
    }

    if (user.lockedUntil && user.lockedUntil.getTime() > Date.now()) {
      return res.status(429).json({
        error: `Conta temporariamente bloqueada por excesso de tentativas. Tente novamente em ${LOCK_MINUTES} minutos.`,
      });
    }

    const hasPassword = typeof user.password === 'string' && user.password.startsWith('$2');
    const isMatch = hasPassword ? await bcrypt.compare(password, user.password) : false;

    if (!isMatch) {
      const attempts = (user.failedLoginAttempts ?? 0) + 1;
      const lock = attempts >= MAX_FAILED_LOGINS;
      await prisma.user.update({
        where: { id: user.id },
        data: {
          failedLoginAttempts: lock ? 0 : attempts,
          lockedUntil: lock ? new Date(Date.now() + LOCK_MINUTES * 60 * 1000) : user.lockedUntil,
        },
      });
      return res.status(401).json({ error: 'E-mail ou senha incorretos' });
    }

    if (user.failedLoginAttempts || user.lockedUntil) {
      await prisma.user.update({
        where: { id: user.id },
        data: { failedLoginAttempts: 0, lockedUntil: null },
      });
    }

    return sendSession(res, user);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao realizar login');
  }
}

// 3. Login com Google: o e-mail vem do ID token assinado pelo Google, nunca do body.
let googleClient: OAuth2Client | null = null;
function getGoogleAudiences(): string[] {
  return String(process.env.GOOGLE_CLIENT_ID || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
}

export async function googleLogin(req: Request, res: Response) {
  try {
    const { idToken } = req.body;
    const audiences = getGoogleAudiences();

    if (audiences.length === 0) {
      return res.status(503).json({ error: 'Login com Google não está configurado no servidor' });
    }
    if (!idToken || typeof idToken !== 'string') {
      return res.status(400).json({ error: 'Token do Google ausente' });
    }

    googleClient ??= new OAuth2Client();
    let payload;
    try {
      const ticket = await googleClient.verifyIdToken({ idToken, audience: audiences });
      payload = ticket.getPayload();
    } catch {
      return res.status(401).json({ error: 'Token do Google inválido ou expirado' });
    }

    if (!payload?.email || payload.email_verified !== true) {
      return res.status(401).json({ error: 'E-mail da conta Google não verificado' });
    }

    const cleanEmail = payload.email.trim().toLowerCase();
    const cleanName = String(payload.name || '').trim().slice(0, 100);
    const cleanAvatar = typeof payload.picture === 'string' ? payload.picture : null;

    let user = await prisma.user.findUnique({ where: { email: cleanEmail } });

    if (!user) {
      user = await prisma.user.create({
        data: {
          email: cleanEmail,
          password: UNUSABLE_PASSWORD,
          name: cleanName || 'Usuário Google',
          avatarUrl: cleanAvatar,
          role: 'client',
        },
      });
    } else if (cleanAvatar && !user.avatarUrl) {
      user = await prisma.user.update({
        where: { id: user.id },
        data: { avatarUrl: cleanAvatar },
      });
    }

    return sendSession(res, user);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao autenticar com Google');
  }
}

// 4a. Login por celular, passo 1: gera e envia o código pelo WhatsApp
function otpHash(phone: string, code: string): string {
  return crypto.createHmac('sha256', getJwtSecret()).update(`${phone}:${code}`).digest('hex');
}

export async function requestPhoneOtp(req: Request, res: Response) {
  try {
    const national = normalizeBrPhone(req.body?.phone);
    if (!isValidBrPhone(national)) {
      return res.status(400).json({ error: 'Número de celular inválido' });
    }

    const recent = await prisma.phoneOtp.count({
      where: { phone: national, createdAt: { gte: new Date(Date.now() - OTP_REQUEST_WINDOW_MS) } },
    });
    if (recent >= OTP_MAX_REQUESTS_PER_WINDOW) {
      return res.status(429).json({ error: 'Muitos códigos solicitados para este número. Aguarde alguns minutos.' });
    }

    const whatsappConfigured = WhatsAppService.isConfigured();
    if (isProduction() && !whatsappConfigured) {
      return res.status(503).json({ error: 'Envio de código por WhatsApp indisponível no momento' });
    }

    const code = String(crypto.randomInt(100000, 1000000));

    // Só um código válido por número
    await prisma.phoneOtp.deleteMany({ where: { phone: national, consumedAt: null } });
    await prisma.phoneOtp.create({
      data: {
        phone: national,
        codeHash: otpHash(national, code),
        expiresAt: new Date(Date.now() + OTP_TTL_MS),
      },
    });

    const sendResult = await WhatsAppService.sendMessage(
      national,
      `🔐 *BarberOsbao*\n\nSeu código de acesso é: *${code}*\n\nEle expira em 5 minutos. Não compartilhe com ninguém.`,
    );
    if (!sendResult.success) {
      return res.status(502).json({ error: 'Não foi possível enviar o código. Tente novamente.' });
    }

    // Em desenvolvimento, sem WhatsApp configurado, o código volta na resposta para teste.
    return res.json({
      sent: true,
      expiresInSeconds: OTP_TTL_MS / 1000,
      ...(!isProduction() && !whatsappConfigured ? { devCode: code } : {}),
    });
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao enviar código');
  }
}

// 4b. Login por celular, passo 2: confere o código e autentica
export async function phoneLogin(req: Request, res: Response) {
  try {
    const { name, code } = req.body;
    const national = normalizeBrPhone(req.body?.phone);

    if (!isValidBrPhone(national)) {
      return res.status(400).json({ error: 'Número de celular inválido' });
    }
    if (!code || typeof code !== 'string' || !/^\d{6}$/.test(code.trim())) {
      return res.status(400).json({ error: 'Informe o código de 6 dígitos' });
    }

    const otp = await prisma.phoneOtp.findFirst({
      where: { phone: national, consumedAt: null },
      orderBy: { createdAt: 'desc' },
    });

    if (!otp || otp.expiresAt.getTime() < Date.now() || otp.attempts >= OTP_MAX_ATTEMPTS) {
      return res.status(401).json({ error: 'Código expirado ou inválido. Solicite um novo código.' });
    }

    const expected = Buffer.from(otp.codeHash, 'hex');
    const received = Buffer.from(otpHash(national, code.trim()), 'hex');
    const valid = expected.length === received.length && crypto.timingSafeEqual(expected, received);

    if (!valid) {
      await prisma.phoneOtp.update({ where: { id: otp.id }, data: { attempts: { increment: 1 } } });
      return res.status(401).json({ error: 'Código de validação incorreto' });
    }

    await prisma.phoneOtp.update({ where: { id: otp.id }, data: { consumedAt: new Date() } });

    const phoneEmail = `cel_${national}@phone.barberosbao.com.br`;
    let user = await prisma.user.findFirst({
      where: {
        OR: [{ phone: { in: phoneVariants(national) } }, { email: phoneEmail }],
      },
      orderBy: { createdAt: 'asc' },
    });

    if (!user) {
      user = await prisma.user.create({
        data: {
          email: phoneEmail,
          phone: national,
          password: UNUSABLE_PASSWORD,
          name: String(name || '').trim().slice(0, 100) || `Cliente (${national.slice(-4)})`,
          role: 'client',
        },
      });
    }

    return sendSession(res, user);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao autenticar por celular');
  }
}

// 5. Acesso Rápido / Convidado (rate limit dedicado nas rotas)
export async function guestLogin(req: Request, res: Response) {
  try {
    const guestId = crypto.randomBytes(8).toString('hex');
    const guestEmail = `guest_${guestId}@guest.barberosbao.com.br`;
    const clientName = String(req.body?.name || '').trim().slice(0, 100) || 'Cliente Convidado';

    const user = await prisma.user.create({
      data: {
        email: guestEmail,
        password: UNUSABLE_PASSWORD,
        name: clientName,
        role: 'client',
      },
    });

    return sendSession(res, user);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao gerar acesso de convidado');
  }
}

// 6. Renovação da sessão: troca o refresh token por um par novo
export async function refresh(req: Request, res: Response) {
  try {
    const result = await rotateSession(req.body?.refreshToken);
    if (!result.ok) {
      return res.status(401).json({ error: result.error });
    }
    return res.json(result.tokens);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao renovar sessão');
  }
}

// 7. Logout: encerra a sessão deste dispositivo no servidor
export async function logout(req: Request, res: Response) {
  try {
    await revokeSession(req.body?.refreshToken);
    return res.status(204).end();
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao encerrar sessão');
  }
}

// 8. Perfil autenticado (/auth/me)
export async function me(req: Request, res: Response) {
  try {
    const userId = req.user?.userId;
    if (!userId) {
      return res.status(401).json({ error: 'Não autenticado' });
    }

    const user = await prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      return res.status(404).json({ error: 'Usuário não encontrado' });
    }

    res.json(sanitizeUser(user));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao buscar perfil');
  }
}
