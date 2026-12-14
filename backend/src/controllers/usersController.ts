import { Request, Response } from 'express';
import bcrypt from 'bcryptjs';
import { prisma } from '../app';
import { handleSafeError } from '../middleware/errorHandler';
import { invalidateAuthCache } from '../middleware/auth';
import { MIN_PASSWORD_LENGTH } from './authController';
import { parsePagination } from '../utils/pagination';

function sanitizeUser(user: any) {
  return {
    id: user.id,
    email: user.email,
    name: user.name || 'Sem nome',
    phone: user.phone || '',
    role: user.role || 'client',
    avatarUrl: user.avatarUrl || null,
    createdAt: user.createdAt,
  };
}

export async function listUsers(req: Request, res: Response) {
  try {
    const { role, search } = req.query;

    const where: any = {};
    if (role && typeof role === 'string' && role !== 'all') {
      where.role = role.toLowerCase();
    }
    if (search && typeof search === 'string' && search.trim()) {
      const q = search.trim().toLowerCase();
      where.OR = [
        { name: { contains: q, mode: 'insensitive' } },
        { email: { contains: q, mode: 'insensitive' } },
        { phone: { contains: q, mode: 'insensitive' } },
      ];
    }

    const { limit, offset } = parsePagination(req.query, { defaultLimit: 2000, maxLimit: 5000 });
    const [total, users] = await Promise.all([
      prisma.user.count({ where }),
      prisma.user.findMany({ where, orderBy: { createdAt: 'desc' }, take: limit, skip: offset }),
    ]);

    res.setHeader('X-Total-Count', String(total));
    res.json(users.map(sanitizeUser));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao listar usuários');
  }
}

export async function getUser(req: Request, res: Response) {
  try {
    const user = await prisma.user.findUnique({
      where: { id: req.params.id },
    });
    if (!user) {
      return res.status(404).json({ error: 'Usuário não encontrado' });
    }
    res.json(sanitizeUser(user));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao buscar usuário');
  }
}

export async function createUser(req: Request, res: Response) {
  try {
    const { name, email, password, phone, role, avatarUrl } = req.body;

    if (!email || typeof email !== 'string' || !email.includes('@')) {
      return res.status(400).json({ error: 'E-mail válido é obrigatório' });
    }
    if (!password || typeof password !== 'string' || password.length < MIN_PASSWORD_LENGTH) {
      return res.status(400).json({ error: `A senha deve conter no mínimo ${MIN_PASSWORD_LENGTH} caracteres` });
    }
    if (!name || typeof name !== 'string' || name.trim().length < 2) {
      return res.status(400).json({ error: 'Nome do usuário deve ter pelo menos 2 caracteres' });
    }

    const cleanEmail = email.trim().toLowerCase();
    const cleanName = name.trim();
    const cleanPhone = (phone || '').trim();
    const validRoles = ['admin', 'barber', 'client'];
    const assignedRole = validRoles.includes((role || '').toLowerCase())
      ? role.toLowerCase()
      : 'client';

    const existing = await prisma.user.findUnique({
      where: { email: cleanEmail },
    });
    if (existing) {
      return res.status(409).json({ error: 'Este e-mail já está cadastrado no sistema' });
    }

    const hashedPassword = await bcrypt.hash(password, 10);

    const user = await prisma.user.create({
      data: {
        name: cleanName,
        email: cleanEmail,
        password: hashedPassword,
        phone: cleanPhone || null,
        role: assignedRole,
        avatarUrl: avatarUrl ? String(avatarUrl).trim() : null,
      },
    });

    res.status(201).json(sanitizeUser(user));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao criar usuário');
  }
}

export async function updateUser(req: Request, res: Response) {
  try {
    const { id } = req.params;
    const { name, email, password, phone, role, avatarUrl } = req.body;

    const existing = await prisma.user.findUnique({ where: { id } });
    if (!existing) {
      return res.status(404).json({ error: 'Usuário não encontrado' });
    }

    const updateData: any = {};

    if (name !== undefined) {
      if (typeof name !== 'string' || name.trim().length < 2) {
        return res.status(400).json({ error: 'Nome inválido' });
      }
      updateData.name = name.trim();
    }

    if (email !== undefined) {
      const cleanEmail = email.trim().toLowerCase();
      if (!cleanEmail.includes('@')) {
        return res.status(400).json({ error: 'E-mail inválido' });
      }
      if (cleanEmail !== existing.email) {
        const emailTaken = await prisma.user.findUnique({ where: { email: cleanEmail } });
        if (emailTaken) {
          return res.status(409).json({ error: 'Este e-mail já está em uso por outro usuário' });
        }
      }
      updateData.email = cleanEmail;
    }

    if (password) {
      if (typeof password !== 'string' || password.length < MIN_PASSWORD_LENGTH) {
        return res.status(400).json({ error: `A nova senha deve ter no mínimo ${MIN_PASSWORD_LENGTH} caracteres` });
      }
      updateData.password = await bcrypt.hash(password, 10);
      updateData.failedLoginAttempts = 0;
      updateData.lockedUntil = null;
    }

    if (phone !== undefined) {
      updateData.phone = phone ? String(phone).trim() : null;
    }

    if (role !== undefined) {
      const validRoles = ['admin', 'barber', 'client'];
      if (typeof role !== 'string' || !validRoles.includes(role.toLowerCase())) {
        return res.status(400).json({ error: 'Perfil (role) inválido' });
      }
      updateData.role = role.toLowerCase();
    }

    if (avatarUrl !== undefined) {
      updateData.avatarUrl = avatarUrl ? String(avatarUrl).trim() : null;
    }

    // Troca de senha ou de perfil encerra as sessões abertas desse usuário
    const revokeSessions =
      updateData.password !== undefined ||
      (updateData.role !== undefined && updateData.role !== existing.role);
    if (revokeSessions) {
      updateData.tokenVersion = { increment: 1 };
    }

    const updated = await prisma.user.update({
      where: { id },
      data: updateData,
    });
    invalidateAuthCache(id);

    res.json(sanitizeUser(updated));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao atualizar usuário');
  }
}

export async function deleteUser(req: Request, res: Response) {
  try {
    const { id } = req.params;
    const currentUserId = req.user?.userId;

    if (id === currentUserId) {
      return res.status(400).json({ error: 'Você não pode excluir sua própria conta de administrador' });
    }

    const existing = await prisma.user.findUnique({ where: { id } });
    if (!existing) {
      return res.status(404).json({ error: 'Usuário não encontrado' });
    }

    await prisma.user.delete({ where: { id } });
    invalidateAuthCache(id);
    res.json({ message: 'Usuário removido com sucesso' });
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao remover usuário');
  }
}

