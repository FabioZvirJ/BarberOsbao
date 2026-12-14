import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import {
  register,
  login,
  googleLogin,
  phoneLogin,
  requestPhoneOtp,
  guestLogin,
  me,
} from '../controllers/authController';
import { requireAuth } from '../middleware/auth';

const router = Router();

// Cada convidado vira uma linha no banco: limite bem mais apertado que o geral de /auth
const guestLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 5,
  standardHeaders: true,
  legacyHeaders: false,
  skip: () => process.env.NODE_ENV === 'test',
  message: { error: 'Limite de acessos como convidado atingido. Tente novamente mais tarde.' },
});

// Cada pedido de código dispara uma mensagem paga no WhatsApp
const otpRequestLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 5,
  standardHeaders: true,
  legacyHeaders: false,
  skip: () => process.env.NODE_ENV === 'test',
  message: { error: 'Muitos códigos solicitados. Tente novamente em 15 minutos.' },
});

router.post('/register', register);
router.post('/login', login);
router.post('/google', googleLogin);
router.post('/phone/request', otpRequestLimiter, requestPhoneOtp);
router.post('/phone', phoneLogin);
router.post('/guest', guestLimiter, guestLogin);
router.get('/me', requireAuth, me);

export default router;
