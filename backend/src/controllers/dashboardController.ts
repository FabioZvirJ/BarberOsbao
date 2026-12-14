import { Request, Response } from 'express';
import { prisma } from '../app';
import { handleSafeError } from '../middleware/errorHandler';

// Todas as somas/contagens acontecem no banco: nada de carregar tabelas inteiras na memória.
export async function getDashboardMetrics(_req: Request, res: Response) {
  try {
    const now = new Date();
    const startOfDay = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const endOfDay = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 23, 59, 59, 999);

    const [
      totalClients,
      totalAppointments,
      todayAppointmentsCount,
      recentAppointments,
      totalsByType,
      lowStockRows,
      activePlans,
    ] = await Promise.all([
      prisma.client.count({ where: { status: 'active' } }),
      prisma.appointment.count(),
      prisma.appointment.count({ where: { dateTime: { gte: startOfDay, lte: endOfDay } } }),
      prisma.appointment.findMany({ orderBy: { dateTime: 'desc' }, take: 10 }),
      prisma.financialTransaction.groupBy({ by: ['type'], _sum: { amount: true } }),
      // Comparação entre duas colunas (stock <= minStock) não é expressável no where do Prisma
      prisma.$queryRaw<Array<{ count: bigint | number }>>`
        SELECT COUNT(*) AS count FROM "Product" WHERE "stock" <= "minStock"`,
      prisma.plan.count({ where: { status: true } }),
    ]);

    const sumOf = (type: string) =>
      totalsByType.find((t) => t.type === type)?._sum.amount ?? 0;
    const totalRevenue = sumOf('Receita');
    const totalExpenses = sumOf('Despesa');
    const lowStockProducts = Number(lowStockRows[0]?.count ?? 0);

    res.json({
      totalRevenue,
      dailyRevenue: totalRevenue,
      netProfit: totalRevenue - totalExpenses,
      totalAppointments,
      todayAppointments: todayAppointmentsCount,
      appointmentsTodayCount: todayAppointmentsCount,
      totalClients,
      newClientsCount: totalClients,
      averageRating: 4.9,
      lowStockProducts,
      activePlans,
      recentAppointments,
    });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}
