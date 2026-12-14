import { Request, Response } from 'express';
import { prisma } from '../app';
import { handleSafeError } from '../middleware/errorHandler';

// Data no fuso da aplicação (toISOString() usava UTC e mudava o dia à noite)
function formatDate(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

function formatTime(d: Date): string {
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}

// Transactions
export async function listTransactions(_req: Request, res: Response) {
  try {
    const transactions = await prisma.financialTransaction.findMany({
      orderBy: { date: 'desc' },
    });
    const formatted = transactions.map((t) => ({
      ...t,
      date: formatDate(new Date(t.date)),
    }));
    res.json(formatted);
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function createTransaction(req: Request, res: Response) {
  try {
    const { description, amount, type, category, date, paymentMethod, status } = req.body;
    if (!description || description.trim() === '') {
      return res.status(400).json({ error: 'Descrição é obrigatória' });
    }
    const amt = Number(amount);
    if (isNaN(amt) || amt <= 0) return res.status(400).json({ error: 'O valor da transação deve ser positivo' });

    const transaction = await prisma.financialTransaction.create({
      data: {
        description: description.trim(),
        amount: amt,
        type: type || 'Receita',
        category: category?.trim() || 'Serviços',
        date: date ? new Date(date) : new Date(),
        paymentMethod: paymentMethod || 'Pix',
        status: status || 'Confirmado',
      },
    });

    res.status(201).json({
      ...transaction,
      date: formatDate(new Date(transaction.date)),
    });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

// Financial Summary
const isIncomeType = (type: string) => {
  const t = (type || '').toLowerCase();
  return t.includes('receita') || t === 'income';
};

export async function getSummary(_req: Request, res: Response) {
  try {
    const now = new Date();
    const startOfDay = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const startOfMonth = new Date(now.getFullYear(), now.getMonth(), 1);
    const startOfHistory = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 6);
    const since = startOfHistory < startOfMonth ? startOfHistory : startOfMonth;

    // Só o período necessário (índice em "date"), e só as colunas usadas
    const [transactions, paidBills] = await Promise.all([
      prisma.financialTransaction.findMany({
        where: { date: { gte: since } },
        select: { amount: true, type: true, date: true },
      }),
      prisma.bill.aggregate({
        where: { status: 'Pago', dueDate: { gte: startOfMonth } },
        _sum: { amount: true },
      }),
    ]);

    const dayKey = (d: Date) => `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`;
    const revenueByDay = new Map<string, number>();
    const expenseByDay = new Map<string, number>();

    let dailyRevenue = 0;
    let monthlyRevenue = 0;
    let monthlyExpenses = 0;

    for (const t of transactions) {
      const tDate = new Date(t.date);
      const income = isIncomeType(t.type);
      if (income) {
        if (tDate >= startOfDay) dailyRevenue += t.amount;
        if (tDate >= startOfMonth) monthlyRevenue += t.amount;
      } else if (tDate >= startOfMonth) {
        monthlyExpenses += t.amount;
      }
      if (tDate >= startOfHistory) {
        const map = income ? revenueByDay : expenseByDay;
        map.set(dayKey(tDate), (map.get(dayKey(tDate)) || 0) + t.amount);
      }
    }

    // Contas pagas no mês entram nas despesas
    monthlyExpenses += paidBills._sum.amount || 0;

    const commissionsDue = monthlyRevenue * 0.15;
    const netProfit = monthlyRevenue - monthlyExpenses - commissionsDue;

    // Histórico real dos últimos 7 dias (antes eram valores fixos no código)
    const revenueHistory: Array<{ date: string; value: number }> = [];
    const expenseHistory: Array<{ date: string; value: number }> = [];
    for (let i = 6; i >= 0; i--) {
      const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i);
      const label = i === 0 ? 'Hoje' : `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}`;
      revenueHistory.push({ date: label, value: revenueByDay.get(dayKey(d)) || 0 });
      expenseHistory.push({ date: label, value: expenseByDay.get(dayKey(d)) || 0 });
    }

    res.json({
      dailyRevenue,
      monthlyRevenue,
      monthlyExpenses,
      commissionsDue,
      netProfit,
      revenueHistory,
      expenseHistory,
    });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

// Bills
export async function listBills(_req: Request, res: Response) {
  try {
    const bills = await prisma.bill.findMany({
      orderBy: { dueDate: 'asc' },
    });
    const formatted = bills.map((b) => ({
      id: b.id,
      clientName: b.recipient || b.description,
      items: [
        {
          id: `item_${b.id}`,
          name: b.description,
          type: 'service',
          price: b.amount,
          quantity: 1,
        },
      ],
      status: b.status.toLowerCase() === 'pago' ? 'paid' : (b.status.toLowerCase() === 'cancelado' ? 'cancelled' : 'open'),
      payments: [],
      date: formatDate(new Date(b.dueDate)),
      time: formatTime(new Date(b.dueDate)),
      discount: 0.0,
    }));
    res.json(formatted);
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function createBill(req: Request, res: Response) {
  try {
    const { clientName, recipient, description, amount, dueDate, date, items, status } = req.body;
    const finalDesc = description || (items && items[0]?.name) || clientName || 'Comanda / Conta';
    const finalAmount = amount !== undefined ? Number(amount) : (items && items[0]?.price ? Number(items[0].price) : 0.0);

    const bill = await prisma.bill.create({
      data: {
        description: finalDesc,
        amount: finalAmount,
        dueDate: (dueDate || date) ? new Date(dueDate || date) : new Date(),
        category: 'Geral',
        status: status === 'paid' ? 'Pago' : 'Pendente',
        recipient: clientName || recipient || null,
      },
    });

    res.status(201).json({
      id: bill.id,
      clientName: bill.recipient || bill.description,
      items: items || [
        {
          id: `item_${bill.id}`,
          name: bill.description,
          type: 'service',
          price: bill.amount,
          quantity: 1,
        },
      ],
      status: bill.status.toLowerCase() === 'pago' ? 'paid' : 'open',
      payments: [],
      date: formatDate(new Date(bill.dueDate)),
      time: formatTime(new Date(bill.dueDate)),
      discount: 0.0,
    });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function updateBill(req: Request, res: Response) {
  try {
    const { id } = req.params;
    const { clientName, recipient, description, amount, dueDate, date, items, status } = req.body;

    const data: any = {};
    if (description !== undefined) data.description = description.trim();
    if (clientName !== undefined || recipient !== undefined) data.recipient = clientName || recipient;
    if (amount !== undefined) data.amount = Number(amount);
    if (dueDate !== undefined || date !== undefined) data.dueDate = new Date(dueDate || date);
    if (status !== undefined) {
      data.status = status === 'paid' ? 'Pago' : (status === 'cancelled' ? 'Cancelado' : 'Pendente');
    }

    const bill = await prisma.bill.upsert({
      where: { id },
      update: data,
      create: {
        id,
        description: description || 'Comanda / Conta',
        amount: amount !== undefined ? Number(amount) : 0.0,
        dueDate: (dueDate || date) ? new Date(dueDate || date) : new Date(),
        category: 'Geral',
        status: status === 'paid' ? 'Pago' : 'Pendente',
        recipient: clientName || recipient || null,
      },
    });

    res.json({
      id: bill.id,
      clientName: bill.recipient || bill.description,
      items: items || [
        {
          id: `item_${bill.id}`,
          name: bill.description,
          type: 'service',
          price: bill.amount,
          quantity: 1,
        },
      ],
      status: bill.status.toLowerCase() === 'pago' ? 'paid' : 'open',
      payments: [],
      date: formatDate(new Date(bill.dueDate)),
      time: formatTime(new Date(bill.dueDate)),
      discount: 0.0,
    });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function deleteBill(req: Request, res: Response) {
  try {
    await prisma.bill.delete({ where: { id: req.params.id } });
    res.json({ message: 'Conta removida com sucesso' });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

// Cash Shifts
function formatShift(shift: any) {
  const openDate = new Date(shift.openedAt);
  const closeDate = shift.closedAt ? new Date(shift.closedAt) : null;
  return {
    id: shift.id,
    operatorName: 'Fábio Zvir',
    openDate: formatDate(openDate),
    openTime: formatTime(openDate),
    closeDate: closeDate ? formatDate(closeDate) : null,
    closeTime: closeDate ? formatTime(closeDate) : null,
    initialBalance: shift.initialAmount,
    totalExpected: shift.finalAmount || (shift.initialAmount + (shift.totalSales || 0)),
    totalReported: shift.finalAmount,
    status: shift.status === 'Aberto' ? 'open' : 'closed',
  };
}

export async function getActiveCashShift(_req: Request, res: Response) {
  try {
    const shift = await prisma.cashShift.findFirst({
      where: { status: 'Aberto' },
      orderBy: { openedAt: 'desc' },
    });
    if (!shift) return res.json(null);
    res.json(formatShift(shift));
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function listCashShifts(_req: Request, res: Response) {
  try {
    const shifts = await prisma.cashShift.findMany({
      orderBy: { openedAt: 'desc' },
    });
    res.json(shifts.map(formatShift));
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function openCashShift(req: Request, res: Response) {
  try {
    const { initialBalance, initialAmount } = req.body;
    const balance = initialBalance !== undefined ? Number(initialBalance) : (initialAmount !== undefined ? Number(initialAmount) : 0.0);

    const shift = await prisma.cashShift.create({
      data: {
        initialAmount: balance,
        status: 'Aberto',
      },
    });
    res.status(201).json(formatShift(shift));
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function closeCashShift(req: Request, res: Response) {
  try {
    const { id } = req.params;
    const { finalBalance, reportedCash, finalAmount, totalSales, difference } = req.body;

    const rep = reportedCash !== undefined ? Number(reportedCash) : (finalAmount !== undefined ? Number(finalAmount) : Number(finalBalance || 0));

    let shiftId = id;
    if (!shiftId || shiftId === 'active') {
      const active = await prisma.cashShift.findFirst({ where: { status: 'Aberto' }, orderBy: { openedAt: 'desc' } });
      if (!active) return res.status(404).json({ error: 'Nenhum caixa aberto encontrado' });
      shiftId = active.id;
    }

    const shift = await prisma.cashShift.update({
      where: { id: shiftId },
      data: {
        closedAt: new Date(),
        finalAmount: rep,
        totalSales: totalSales !== undefined ? Number(totalSales) : 0.0,
        difference: difference !== undefined ? Number(difference) : 0.0,
        status: 'Fechado',
      },
    });
    res.json(formatShift(shift));
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function addCashMovement(req: Request, res: Response) {
  try {
    const { cashShiftId, type, amount, description, time, user } = req.body;
    const numAmount = Number(amount);
    if (isNaN(numAmount) || numAmount <= 0) {
      return res.status(400).json({ error: 'O valor da movimentação deve ser maior que zero' });
    }

    const movement = await prisma.cashMovement.create({
      data: {
        cashShiftId: cashShiftId ? String(cashShiftId) : null,
        type: type === 'output' ? 'output' : 'input',
        amount: numAmount,
        description: description ? String(description).trim().slice(0, 255) : '',
        responsible: user ? String(user).trim().slice(0, 100) : 'Administrador',
        time: time || formatTime(new Date()),
      },
    });

    res.status(201).json({
      id: movement.id,
      cashShiftId: movement.cashShiftId,
      type: movement.type,
      amount: movement.amount,
      description: movement.description,
      time: movement.time,
      user: movement.responsible,
    });
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}

export async function getCashMovements(req: Request, res: Response) {
  try {
    const { id } = req.params;
    const movements = await prisma.cashMovement.findMany({
      where: { cashShiftId: id },
      orderBy: { createdAt: 'asc' },
    });

    res.json(
      movements.map((m) => ({
        id: m.id,
        cashShiftId: m.cashShiftId,
        type: m.type,
        amount: m.amount,
        description: m.description,
        time: m.time,
        user: m.responsible,
      })),
    );
  } catch (error: any) {
    return handleSafeError(res, error);
  }
}


