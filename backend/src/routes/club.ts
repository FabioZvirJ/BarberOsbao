import { Router } from 'express';
import {
  listBenefits,
  createBenefit,
  updateBenefit,
  deleteBenefit,
  listMembers,
  createMember,
} from '../controllers/clubController';
import { requireAuth, requireRole, STAFF_ROLES } from '../middleware/auth';

const router = Router();

router.use(requireAuth);

router.get('/benefits', listBenefits);
router.post('/benefits', requireRole(['admin']), createBenefit);
router.put('/benefits/:id', requireRole(['admin']), updateBenefit);
router.delete('/benefits/:id', requireRole(['admin']), deleteBenefit);

// Membros têm dados pessoais e pontos: leitura pela equipe, criação só admin
router.get('/members', requireRole(STAFF_ROLES), listMembers);
router.post('/members', requireRole(['admin']), createMember);

export default router;
