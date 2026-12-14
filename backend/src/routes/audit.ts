import { Router, Request, Response } from 'express';
import { prisma } from '../app';
import { requireAuth, requireRole } from '../middleware/auth';
import { handleSafeError } from '../middleware/errorHandler';
import { parsePagination } from '../utils/pagination';

const router = Router();

router.use(requireAuth);
router.use(requireRole(['admin']));

// GET /audit-logs?userId=&from=&to=&limit=&offset=
router.get('/', async (req: Request, res: Response) => {
  try {
    const { limit, offset } = parsePagination(req.query, { defaultLimit: 100, maxLimit: 500 });
    const where: any = {};
    if (typeof req.query.userId === 'string' && req.query.userId) where.userId = req.query.userId;

    const from = typeof req.query.from === 'string' ? new Date(req.query.from) : null;
    const to = typeof req.query.to === 'string' ? new Date(req.query.to) : null;
    if ((from && !isNaN(from.getTime())) || (to && !isNaN(to.getTime()))) {
      where.createdAt = {};
      if (from && !isNaN(from.getTime())) where.createdAt.gte = from;
      if (to && !isNaN(to.getTime())) where.createdAt.lte = to;
    }

    const [total, logs] = await Promise.all([
      prisma.auditLog.count({ where }),
      prisma.auditLog.findMany({ where, orderBy: { createdAt: 'desc' }, take: limit, skip: offset }),
    ]);
    res.setHeader('X-Total-Count', String(total));
    res.json(logs);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao listar auditoria');
  }
});

export default router;
