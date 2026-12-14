import { Request, Response } from 'express';
import { prisma } from '../app';
import { handleSafeError } from '../middleware/errorHandler';

export async function listPayments(_req: Request, res: Response) {
  try {
    const payments = await prisma.financialTransaction.findMany({ orderBy: { createdAt: 'desc' } });
    res.json(payments);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao listar pagamentos');
  }
}

export async function getPayment(req: Request, res: Response) {
  try {
    const payment = await prisma.financialTransaction.findUnique({ where: { id: req.params.id } });
    if (!payment) return res.status(404).json({ error: 'Pagamento não encontrado' });
    res.json(payment);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao buscar pagamento');
  }
}

export async function createPayment(req: Request, res: Response) {
  try {
    const { description, amount, method, type } = req.body;
    const numericAmount = Number(amount);
    if (!description || !Number.isFinite(numericAmount) || numericAmount <= 0) {
      return res.status(400).json({ error: 'Descrição e valor positivo são obrigatórios' });
    }
    if (type !== undefined && !['Receita', 'Despesa'].includes(type)) {
      return res.status(400).json({ error: 'Tipo deve ser Receita ou Despesa' });
    }
    const p = await prisma.financialTransaction.create({
      data: {
        description: String(description).trim().slice(0, 255),
        amount: numericAmount,
        paymentMethod: method || 'Pix',
        type: type || 'Receita',
        category: 'Serviço',
      },
    });
    res.status(201).json(p);
  } catch (error: any) {
    return handleSafeError(res, error, 'Erro ao registrar pagamento');
  }
}
