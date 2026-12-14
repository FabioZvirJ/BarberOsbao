import { Request, Response } from 'express';
import { Prisma } from '@prisma/client';
import { prisma } from '../app';
import { handleSafeError } from '../middleware/errorHandler';
import { isStaff } from '../middleware/auth';
import { phoneVariants } from '../utils/phone';
import { parsePagination } from '../utils/pagination';

const VALID_STATUSES = [
  'Pendente', 'Agendado', 'Confirmado', 'Em Aberto', 'Em Andamento',
  'Concluído', 'Concluido', 'Finalizado', 'Cancelado', 'Faltou',
];
// Paginação opcional (?limit=&offset=&from=&to=). Sem parâmetros, devolve até DEFAULT_LIMIT
// registros mais recentes: teto de proteção, já que as telas de estatística ainda usam a lista.
// O total real vai no cabeçalho X-Total-Count.
const DEFAULT_LIMIT = 2000;
const MAX_LIMIT = 5000;

const pad = (n: number) => String(n).padStart(2, '0');

// Datas formatadas no fuso da aplicação (America/Sao_Paulo, ver config/timezone.ts).
// Antes usava toISOString(), que devolve a data em UTC: um horário às 22h saía no dia seguinte.
function formatAppointment(appt: any) {
  const dt = new Date(appt.dateTime);
  const valid = !isNaN(dt.getTime());
  return {
    ...appt,
    services: appt.serviceName,
    date: valid ? `${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())}` : '',
    time: valid ? `${pad(dt.getHours())}:${pad(dt.getMinutes())}` : '',
  };
}

function parseDateTime(dateTime: any, date: any, time: any): Date | null {
  let resolved: Date | null = null;
  if (dateTime) {
    resolved = new Date(dateTime);
  } else if (date && time) {
    resolved = new Date(`${date}T${time}:00`);
  }
  return resolved && !isNaN(resolved.getTime()) ? resolved : null;
}

function parseQueryDate(value: unknown): Date | undefined {
  if (!value || typeof value !== 'string') return undefined;
  // "YYYY-MM-DD" é interpretado como meia-noite local
  const d = /^\d{4}-\d{2}-\d{2}$/.test(value) ? new Date(`${value}T00:00:00`) : new Date(value);
  return isNaN(d.getTime()) ? undefined : d;
}

/**
 * Filtro "agendamentos deste cliente": vínculo novo (userId), legado do app cliente
 * (gravava o id do usuário em clientName) e agendamentos do bot pelo telefone.
 */
async function ownAppointmentsFilter(userId: string): Promise<Prisma.AppointmentWhereInput> {
  const user = await prisma.user.findUnique({ where: { id: userId }, select: { phone: true } });
  const or: Prisma.AppointmentWhereInput[] = [{ userId }, { userId: null, clientName: userId }];
  const variants = phoneVariants(user?.phone);
  if (variants.length > 0) {
    or.push({ userId: null, clientPhone: { in: variants } });
  }
  return { OR: or };
}

async function canAccess(req: Request, appointmentId: string) {
  const appointment = await prisma.appointment.findUnique({ where: { id: appointmentId } });
  if (!appointment) return { appointment: null, allowed: false };
  if (isStaff(req)) return { appointment, allowed: true };
  const owns = await prisma.appointment.count({
    where: { AND: [{ id: appointmentId }, await ownAppointmentsFilter(req.user!.userId)] },
  });
  return { appointment, allowed: owns > 0 };
}

export async function listAppointments(req: Request, res: Response) {
  try {
    const { branchId, from, to, limit, offset } = req.query;

    const and: Prisma.AppointmentWhereInput[] = [];
    if (branchId) and.push({ branchId: String(branchId) });

    const fromDate = parseQueryDate(from);
    const toDate = parseQueryDate(to);
    if (fromDate || toDate) {
      and.push({ dateTime: { ...(fromDate ? { gte: fromDate } : {}), ...(toDate ? { lte: toDate } : {}) } });
    }

    if (!isStaff(req)) {
      and.push(await ownAppointmentsFilter(req.user!.userId));
    }

    const { limit: take, offset: skip } = parsePagination(
      { limit, offset },
      { defaultLimit: DEFAULT_LIMIT, maxLimit: MAX_LIMIT },
    );

    const where: Prisma.AppointmentWhereInput = and.length ? { AND: and } : {};
    const [appointments, total] = await Promise.all([
      prisma.appointment.findMany({
        where,
        include: { branch: true },
        orderBy: { dateTime: 'desc' },
        take,
        skip,
      }),
      prisma.appointment.count({ where }),
    ]);

    res.setHeader('X-Total-Count', String(total));
    res.json(appointments.map(formatAppointment));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao listar agendamentos');
  }
}

export async function getAppointment(req: Request, res: Response) {
  try {
    const { appointment, allowed } = await canAccess(req, req.params.id);
    // 404 também quando não é dono: não revela que o id existe
    if (!appointment || !allowed) return res.status(404).json({ error: 'Agendamento não encontrado' });
    res.json(formatAppointment(appointment));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao buscar agendamento');
  }
}

/** Soma o preço dos serviços pelo nome ("Corte, Barba"). Retorna null se algum não existir. */
async function priceFromServices(serviceNames: string[], branchId?: string | null): Promise<number | null> {
  const services = await prisma.service.findMany({
    where: {
      name: { in: serviceNames },
      status: true,
      ...(branchId ? { OR: [{ branchId }, { branchId: null }] } : {}),
    },
    select: { name: true, price: true, branchId: true },
  });
  let total = 0;
  for (const name of serviceNames) {
    // Prefere o preço da filial; senão o preço geral
    const match =
      services.find((s) => s.name === name && branchId && s.branchId === branchId) ||
      services.find((s) => s.name === name);
    if (!match) return null;
    total += match.price;
  }
  return total;
}

export async function createAppointment(req: Request, res: Response) {
  try {
    const {
      clientName,
      clientPhone,
      clientAvatar,
      barberName,
      barberAvatar,
      serviceName,
      services,
      dateTime,
      date,
      time,
      price,
      status,
      notes,
    } = req.body;

    const finalServiceName = String(serviceName || services || '').trim();
    if (!barberName || String(barberName).trim() === '') {
      return res.status(400).json({ error: 'Nome do profissional é obrigatório' });
    }
    if (!finalServiceName) {
      return res.status(400).json({ error: 'Serviço é obrigatório' });
    }

    const resolvedDateTime = parseDateTime(dateTime, date, time);
    if (!resolvedDateTime) {
      return res.status(400).json({ error: 'Data e hora são obrigatórios e válidos' });
    }

    const branchId: string | null = req.body.branchId || null;
    let data: Prisma.AppointmentUncheckedCreateInput;

    if (isStaff(req)) {
      if (!clientName || String(clientName).trim() === '') {
        return res.status(400).json({ error: 'Nome do cliente é obrigatório' });
      }
      if (status !== undefined && !VALID_STATUSES.includes(status)) {
        return res.status(400).json({ error: 'Status inválido' });
      }
      const numericPrice = price !== undefined ? Number(price) : 0;
      if (!Number.isFinite(numericPrice) || numericPrice < 0) {
        return res.status(400).json({ error: 'Preço inválido' });
      }
      data = {
        clientName: String(clientName).trim(),
        clientPhone: clientPhone ? String(clientPhone).trim() : null,
        clientAvatar: clientAvatar ? String(clientAvatar).trim() : null,
        barberName: String(barberName).trim(),
        barberAvatar: barberAvatar ? String(barberAvatar).trim() : null,
        serviceName: finalServiceName,
        dateTime: resolvedDateTime,
        price: numericPrice,
        status: status || 'Pendente',
        notes: notes ? String(notes).trim() : null,
        branchId,
      };
    } else {
      // Cliente: identidade, preço e status vêm do servidor, não do body.
      if (resolvedDateTime.getTime() < Date.now() - 5 * 60 * 1000) {
        return res.status(400).json({ error: 'Não é possível agendar em um horário que já passou' });
      }
      const serviceNames = finalServiceName.split(',').map((s) => s.trim()).filter(Boolean);
      const serverPrice = await priceFromServices(serviceNames, branchId);
      if (serverPrice === null) {
        return res.status(400).json({ error: 'Serviço inválido ou indisponível' });
      }
      const me = await prisma.user.findUnique({
        where: { id: req.user!.userId },
        select: { id: true, name: true, phone: true, avatarUrl: true },
      });
      if (!me) return res.status(401).json({ error: 'Sessão encerrada. Por favor, faça login novamente.' });

      data = {
        userId: me.id,
        clientName: me.name || 'Cliente',
        clientPhone: me.phone || null,
        clientAvatar: me.avatarUrl || null,
        barberName: String(barberName).trim(),
        barberAvatar: barberAvatar ? String(barberAvatar).trim() : null,
        serviceName: serviceNames.join(', '),
        dateTime: resolvedDateTime,
        price: serverPrice,
        status: 'Pendente',
        notes: notes ? String(notes).trim().slice(0, 500) : null,
        branchId,
      };
    }

    const appointment = await prisma.appointment.create({ data, include: { branch: true } });
    res.status(201).json(formatAppointment(appointment));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao criar agendamento');
  }
}

export async function updateAppointment(req: Request, res: Response) {
  try {
    const { id } = req.params;

    if (!isStaff(req)) {
      // Cliente só pode cancelar um agendamento próprio
      const { appointment, allowed } = await canAccess(req, id);
      if (!appointment || !allowed) return res.status(404).json({ error: 'Agendamento não encontrado' });

      const keys = Object.keys(req.body || {});
      if (keys.length !== 1 || keys[0] !== 'status' || req.body.status !== 'Cancelado') {
        return res.status(403).json({ error: 'Clientes só podem cancelar o próprio agendamento' });
      }
      const updated = await prisma.appointment.update({
        where: { id },
        data: { status: 'Cancelado' },
        include: { branch: true },
      });
      return res.json(formatAppointment(updated));
    }

    const {
      clientName,
      clientPhone,
      clientAvatar,
      barberName,
      barberAvatar,
      serviceName,
      services,
      dateTime,
      date,
      time,
      price,
      status,
      notes,
    } = req.body;

    const data: Prisma.AppointmentUncheckedUpdateInput = {};
    if (clientName !== undefined) data.clientName = String(clientName).trim();
    if (clientPhone !== undefined) data.clientPhone = clientPhone ? String(clientPhone).trim() : null;
    if (clientAvatar !== undefined) data.clientAvatar = clientAvatar ? String(clientAvatar).trim() : null;
    if (barberName !== undefined) data.barberName = String(barberName).trim();
    if (barberAvatar !== undefined) data.barberAvatar = barberAvatar ? String(barberAvatar).trim() : null;
    if (serviceName !== undefined || services !== undefined) {
      data.serviceName = String(serviceName || services).trim();
    }
    if (dateTime !== undefined || (date !== undefined && time !== undefined)) {
      const resolved = parseDateTime(dateTime, date, time);
      if (!resolved) return res.status(400).json({ error: 'Data e hora inválidas' });
      data.dateTime = resolved;
    }
    if (price !== undefined) {
      const numericPrice = Number(price);
      if (!Number.isFinite(numericPrice) || numericPrice < 0) {
        return res.status(400).json({ error: 'Preço inválido' });
      }
      data.price = numericPrice;
    }
    if (status !== undefined) {
      if (!VALID_STATUSES.includes(status)) return res.status(400).json({ error: 'Status inválido' });
      data.status = status;
    }
    if (notes !== undefined) data.notes = notes ? String(notes).trim() : null;
    if (req.body.branchId !== undefined) data.branchId = req.body.branchId || null;

    const appointment = await prisma.appointment.update({
      where: { id },
      data,
      include: { branch: true },
    });

    res.json(formatAppointment(appointment));
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao atualizar agendamento');
  }
}

export async function deleteAppointment(req: Request, res: Response) {
  try {
    await prisma.appointment.delete({ where: { id: req.params.id } });
    res.json({ message: 'Agendamento removido com sucesso' });
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao remover agendamento');
  }
}
