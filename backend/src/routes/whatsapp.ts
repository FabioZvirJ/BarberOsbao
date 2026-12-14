import { Router } from 'express';
import { WhatsAppController } from '../controllers/whatsappController';
import { requireAuth, requireRole } from '../middleware/auth';

const router = Router();

// 1. Verificação oficial da Meta (GET) - público, protegido pelo verify token
router.get('/', WhatsAppController.verifyWebhook);

// 2. Recebimento de mensagens (POST) - público, protegido pela assinatura X-Hub-Signature-256
router.post('/', WhatsAppController.handleIncomingWebhook);

// 3. Simulador (POST) - só admin: permite falar com o bot como qualquer número
router.post('/simulate', requireAuth, requireRole(['admin']), WhatsAppController.simulateWebhook);

// 4. Status da integração (GET) - só admin
router.get('/status', requireAuth, requireRole(['admin']), WhatsAppController.getStatus);

export default router;
