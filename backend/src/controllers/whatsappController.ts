import { Request, Response } from 'express';
import crypto from 'crypto';
import { WhatsAppService } from '../services/whatsappService';
import { WhatsAppBotService } from '../services/whatsappBotService';
import { handleSafeError } from '../middleware/errorHandler';

const isProduction = () => process.env.NODE_ENV === 'production';

function getVerifyToken(): string | null {
  const token = process.env.WHATSAPP_VERIFY_TOKEN;
  if (token) return token;
  // Em produção não existe token padrão: sem configuração, o handshake é recusado.
  return isProduction() ? null : 'barberosbao_verify_token';
}

/**
 * Confere o cabeçalho X-Hub-Signature-256 (HMAC-SHA256 do corpo bruto com o App Secret da Meta).
 * Sem WHATSAPP_APP_SECRET: aceito só fora de produção.
 */
function hasValidMetaSignature(req: Request): boolean {
  const appSecret = process.env.WHATSAPP_APP_SECRET;
  if (!appSecret) return !isProduction();

  const header = req.get('x-hub-signature-256') || '';
  const rawBody: Buffer | undefined = (req as any).rawBody;
  if (!header.startsWith('sha256=') || !rawBody) return false;

  const expected = Buffer.from(
    crypto.createHmac('sha256', appSecret).update(rawBody).digest('hex'),
    'hex',
  );
  const received = Buffer.from(header.slice('sha256='.length), 'hex');
  return expected.length === received.length && crypto.timingSafeEqual(expected, received);
}

function maskPhone(phone: string): string {
  const digits = String(phone).replace(/\D/g, '');
  return digits.length > 4 ? `***${digits.slice(-4)}` : '***';
}

export class WhatsAppController {
  /**
   * Validação de Webhook oficial da Meta (GET /webhook/whatsapp)
   */
  public static verifyWebhook(req: Request, res: Response) {
    const mode = req.query['hub.mode'];
    const token = req.query['hub.verify_token'];
    const challenge = req.query['hub.challenge'];
    const expectedToken = getVerifyToken();

    if (expectedToken && mode === 'subscribe' && token === expectedToken) {
      console.log('[WhatsApp Webhook]: Handshake com a Meta validado com sucesso!');
      return res.status(200).type('text/plain').send(String(challenge ?? ''));
    }

    console.warn('[WhatsApp Webhook]: Tentativa inválida de validação de token');
    return res.status(403).json({ error: 'Token de verificação inválido' });
  }

  /**
   * Recebe notificações e mensagens do WhatsApp (POST /webhook/whatsapp)
   */
  public static async handleIncomingWebhook(req: Request, res: Response) {
    if (!hasValidMetaSignature(req)) {
      console.warn('[WhatsApp Webhook]: Assinatura inválida ou ausente, requisição descartada');
      return res.status(401).json({ error: 'Assinatura inválida' });
    }

    // Responde 200 OK imediatamente para a Meta não reenviar a mesma mensagem
    res.status(200).json({ status: 'received' });

    try {
      let fromPhone = '';
      let messageText = '';

      // 1. Formato oficial Meta WhatsApp Cloud API
      const entry = req.body?.entry?.[0];
      const changes = entry?.changes?.[0];
      const value = changes?.value;
      const message = value?.messages?.[0];

      if (message) {
        fromPhone = message.from;
        if (message.type === 'text') {
          messageText = message.text?.body || '';
        } else if (message.type === 'button') {
          messageText = message.button?.text || message.button?.payload || '';
        } else if (message.type === 'interactive') {
          messageText =
            message.interactive?.button_reply?.title ||
            message.interactive?.list_reply?.title ||
            message.interactive?.list_reply?.id ||
            '';
        }
      }

      // 2. Formato simplificado (Evolution API / Baileys): não tem assinatura da Meta,
      //    então só é aceito fora de produção.
      if (!fromPhone && !isProduction() && (req.body?.phone || req.body?.from)) {
        fromPhone = String(req.body.phone || req.body.from);
        messageText = String(req.body.text || req.body.message || '');
      }

      if (!fromPhone || !messageText || typeof fromPhone !== 'string') {
        return;
      }

      console.log(`[WhatsApp Webhook In] de ${maskPhone(fromPhone)} (${messageText.length} chars)`);

      const replyText = await WhatsAppBotService.processMessage(fromPhone, messageText.slice(0, 500));
      await WhatsAppService.sendMessage(fromPhone, replyText);
    } catch (err) {
      console.error('[WhatsApp Webhook Handler Error]:', err);
    }
  }

  /**
   * Simulador síncrono (somente admin: ver routes/whatsapp.ts)
   * POST /webhook/whatsapp/simulate
   * Body: { "phone": "41999999999", "text": "Olá" }
   */
  public static async simulateWebhook(req: Request, res: Response) {
    try {
      const { phone, text } = req.body;

      if (!phone || typeof phone !== 'string' || !text || typeof text !== 'string') {
        return res.status(400).json({
          error: 'Parâmetros "phone" e "text" são obrigatórios (ambos strings).',
        });
      }

      const reply = await WhatsAppBotService.processMessage(phone, text.slice(0, 500));

      return res.json({
        success: true,
        phone,
        input: text,
        reply,
      });
    } catch (err: any) {
      return handleSafeError(res, err, 'Erro ao processar simulação');
    }
  }

  /**
   * Status da configuração do Bot (somente admin)
   */
  public static getStatus(_req: Request, res: Response) {
    const isConfigured = WhatsAppService.isConfigured();

    return res.json({
      status: 'online',
      provider: isConfigured ? 'Meta WhatsApp Cloud API (Ativo)' : 'Modo Simulação / Desenvolvimento',
      metaConfigured: isConfigured,
      webhookVerifyToken: process.env.WHATSAPP_VERIFY_TOKEN ? 'Configurado' : 'Não configurado',
      webhookSignature: process.env.WHATSAPP_APP_SECRET ? 'Validada (App Secret configurado)' : 'Não configurada',
      webhookUrl: 'https://barberosbao-api.onrender.com/webhook/whatsapp',
    });
  }
}
