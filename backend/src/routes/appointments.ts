import { Router } from 'express';
import { body, param } from 'express-validator';
import {
  listAppointments,
  getAppointment,
  createAppointment,
  updateAppointment,
  deleteAppointment,
} from '../controllers/appointmentsController';
import { validateRequest } from '../middleware/validate';
import { requireAuth, requireRole, STAFF_ROLES } from '../middleware/auth';

const router = Router();

router.use(requireAuth);

// Equipe vê todos; cliente vê só os próprios (filtro no controller)
router.get('/', listAppointments);
router.get('/:id', [param('id').notEmpty()], validateRequest, getAppointment);
router.post(
  '/',
  [
    body('barberName').trim().notEmpty().withMessage('Nome do barbeiro é obrigatório'),
    body('notes').optional({ nullable: true }).isString().isLength({ max: 1000 }),
  ],
  validateRequest,
  createAppointment,
);
// Cliente só pode cancelar o próprio (regra no controller)
router.put('/:id', [param('id').notEmpty()], validateRequest, updateAppointment);
router.delete('/:id', [param('id').notEmpty()], validateRequest, requireRole(STAFF_ROLES), deleteAppointment);

export default router;
