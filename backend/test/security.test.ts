import crypto from 'crypto';
import request from 'supertest';
import app, { prisma } from '../src/app';

/**
 * Regressão de segurança: cada teste reproduz um ataque que funcionava antes da correção.
 */
describe('Security hardening', () => {
  jest.setTimeout(60000);

  const tag = `sec${Date.now()}`;
  const serviceName = `Corte Teste ${tag}`;
  let adminToken: string;
  let serviceId: string;
  const createdUserEmails: string[] = [];

  async function registerClient(suffix: string, password = 'SenhaForte123') {
    const email = `${tag}-${suffix}@example.com`;
    createdUserEmails.push(email);
    const res = await request(app).post('/auth/register').send({ email, password, name: `Cliente ${suffix}` });
    return { email, password, token: res.body.token as string, user: res.body.user, res };
  }

  beforeAll(async () => {
    const login = await request(app)
      .post('/auth/login')
      .send({ email: 'admin@barberosbao.com.br', password: '123456' });
    adminToken = login.body.token;
    const service = await prisma.service.create({
      data: { name: serviceName, category: 'Cabelo', price: 45, status: true },
    });
    serviceId = service.id;
  });

  afterAll(async () => {
    await prisma.appointment.deleteMany({ where: { serviceName: { contains: tag } } });
    await prisma.service.deleteMany({ where: { id: serviceId } });
    await prisma.user.deleteMany({ where: { email: { in: createdUserEmails } } });
    await prisma.user.deleteMany({ where: { email: { contains: tag } } });
    await prisma.phoneOtp.deleteMany({ where: { phone: { startsWith: '4298' } } });
    await prisma.user.deleteMany({ where: { email: { startsWith: 'cel_4298' } } });
    await prisma.botSession.deleteMany({ where: { phone: { in: ['9', '4297'] } } });
  });

  // S1
  it('Google login ignores a bare e-mail (no admin token without a Google ID token)', async () => {
    const res = await request(app).post('/auth/google').send({ email: 'admin@barberosbao.com.br' });
    expect([400, 503]).toContain(res.status);
    expect(res.body.token).toBeUndefined();
  });

  it('Google login rejects a forged ID token', async () => {
    process.env.GOOGLE_CLIENT_ID = 'test-client-id.apps.googleusercontent.com';
    const res = await request(app).post('/auth/google').send({ idToken: 'forged.token.value' });
    delete process.env.GOOGLE_CLIENT_ID;
    expect(res.status).toBe(401);
    expect(res.body.token).toBeUndefined();
  });

  // S2
  it('Phone login requires a server-issued OTP', async () => {
    const phone = '42988887777';
    const noCode = await request(app).post('/auth/phone').send({ phone });
    expect(noCode.status).toBe(400);

    const guess = await request(app).post('/auth/phone').send({ phone, code: '123456' });
    expect(guess.status).toBe(401);

    const otp = await request(app).post('/auth/phone/request').send({ phone });
    expect(otp.status).toBe(200);
    expect(otp.body.devCode).toMatch(/^\d{6}$/);

    const wrong = await request(app)
      .post('/auth/phone')
      .send({ phone, code: otp.body.devCode === '000000' ? '111111' : '000000' });
    expect(wrong.status).toBe(401);

    const ok = await request(app).post('/auth/phone').send({ phone, code: otp.body.devCode });
    expect(ok.status).toBe(200);
    expect(ok.body.token).toBeDefined();
    expect(ok.body.user.role).toBe('client');

    const replay = await request(app).post('/auth/phone').send({ phone, code: otp.body.devCode });
    expect(replay.status).toBe(401);
  });

  // A3
  it('Public registration can never pick a staff role', async () => {
    for (const [i, role] of ['admin', 'barber', 'Admin'].entries()) {
      const email = `${tag}-role-${i}@example.com`;
      createdUserEmails.push(email);
      const res = await request(app)
        .post('/auth/register')
        .send({ email, password: 'SenhaForte123', name: 'X', role });
      expect(res.status).toBe(201);
      expect(res.body.user.role).toBe('client');
    }
  });

  it('Registration enforces the 8-character password minimum', async () => {
    const res = await request(app)
      .post('/auth/register')
      .send({ email: `${tag}-short@example.com`, password: '1234567' });
    expect(res.status).toBe(400);
  });

  // S3
  it('A guest token cannot read client PII, payments or club members', async () => {
    const guest = await request(app).post('/auth/guest').send({ name: `Guest ${tag}` });
    expect(guest.status).toBe(200);
    const token = guest.body.token;
    createdUserEmails.push(guest.body.user.email);

    for (const path of ['/clients', '/payments', '/club/members', '/users', '/financial/summary']) {
      const res = await request(app).get(path).set('Authorization', `Bearer ${token}`);
      expect(res.status).toBe(403);
    }
  });

  // S3 + A4
  it('Clients only see their own appointments and cannot tamper with price/status', async () => {
    const alice = await registerClient('alice');
    const bob = await registerClient('bob');
    const future = new Date(Date.now() + 3 * 24 * 60 * 60 * 1000);
    const date = `${future.getFullYear()}-${String(future.getMonth() + 1).padStart(2, '0')}-${String(future.getDate()).padStart(2, '0')}`;

    const created = await request(app)
      .post('/appointments')
      .set('Authorization', `Bearer ${alice.token}`)
      .send({
        clientName: 'Someone Else',
        barberName: 'Barbeiro Teste',
        serviceName,
        date,
        time: '10:00',
        price: 0.01,
        status: 'Confirmado',
      });
    expect(created.status).toBe(201);
    expect(created.body.price).toBe(45); // preço do servidor
    expect(created.body.status).toBe('Pendente'); // status do servidor
    expect(created.body.userId).toBe(alice.user.id);
    expect(created.body.clientName).toBe('Cliente alice');
    expect(created.body.time).toBe('10:00');
    expect(created.body.date).toBe(date);
    const apptId = created.body.id;

    const unknownService = await request(app)
      .post('/appointments')
      .set('Authorization', `Bearer ${alice.token}`)
      .send({ barberName: 'X', serviceName: 'Serviço Inexistente', date, time: '11:00' });
    expect(unknownService.status).toBe(400);

    const bobList = await request(app).get('/appointments').set('Authorization', `Bearer ${bob.token}`);
    expect(bobList.status).toBe(200);
    expect(bobList.body.find((a: any) => a.id === apptId)).toBeUndefined();

    const bobGet = await request(app).get(`/appointments/${apptId}`).set('Authorization', `Bearer ${bob.token}`);
    expect(bobGet.status).toBe(404);

    const bobCancel = await request(app)
      .put(`/appointments/${apptId}`)
      .set('Authorization', `Bearer ${bob.token}`)
      .send({ status: 'Cancelado' });
    expect(bobCancel.status).toBe(404);

    const aliceList = await request(app).get('/appointments').set('Authorization', `Bearer ${alice.token}`);
    expect(aliceList.body.map((a: any) => a.id)).toContain(apptId);

    const alicePrice = await request(app)
      .put(`/appointments/${apptId}`)
      .set('Authorization', `Bearer ${alice.token}`)
      .send({ price: 1 });
    expect(alicePrice.status).toBe(403);

    const aliceDelete = await request(app)
      .delete(`/appointments/${apptId}`)
      .set('Authorization', `Bearer ${alice.token}`);
    expect(aliceDelete.status).toBe(403);

    const aliceCancel = await request(app)
      .put(`/appointments/${apptId}`)
      .set('Authorization', `Bearer ${alice.token}`)
      .send({ status: 'Cancelado' });
    expect(aliceCancel.status).toBe(200);
    expect(aliceCancel.body.status).toBe('Cancelado');

    const adminList = await request(app)
      .get('/appointments?limit=5')
      .set('Authorization', `Bearer ${adminToken}`);
    expect(adminList.status).toBe(200);
    expect(adminList.body.length).toBeLessThanOrEqual(5);
    expect(Number(adminList.headers['x-total-count'])).toBeGreaterThanOrEqual(1);
  });

  // Login lockout
  it('Locks the account after 5 wrong passwords', async () => {
    const carol = await registerClient('carol');
    for (let i = 0; i < 5; i++) {
      const res = await request(app).post('/auth/login').send({ email: carol.email, password: 'errada-123' });
      expect(res.status).toBe(401);
    }
    const locked = await request(app).post('/auth/login').send({ email: carol.email, password: carol.password });
    expect(locked.status).toBe(429);
  });

  // A5
  it('Changing password or role revokes previously issued tokens', async () => {
    const dave = await registerClient('dave');
    const before = await request(app).get('/auth/me').set('Authorization', `Bearer ${dave.token}`);
    expect(before.status).toBe(200);

    const promote = await request(app)
      .put(`/users/${dave.user.id}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'barber' });
    expect(promote.status).toBe(200);

    const after = await request(app).get('/auth/me').set('Authorization', `Bearer ${dave.token}`);
    expect(after.status).toBe(401);
  });

  // A1
  it('Webhook rejects unsigned/forged payloads when the App Secret is set', async () => {
    process.env.WHATSAPP_APP_SECRET = 'test-app-secret';
    const payload = JSON.stringify({ entry: [] });

    const unsigned = await request(app)
      .post('/webhook/whatsapp')
      .set('Content-Type', 'application/json')
      .send(payload);
    expect(unsigned.status).toBe(401);

    const forged = await request(app)
      .post('/webhook/whatsapp')
      .set('Content-Type', 'application/json')
      .set('X-Hub-Signature-256', 'sha256=' + '0'.repeat(64))
      .send(payload);
    expect(forged.status).toBe(401);

    const sig = crypto.createHmac('sha256', 'test-app-secret').update(payload).digest('hex');
    const signed = await request(app)
      .post('/webhook/whatsapp')
      .set('Content-Type', 'application/json')
      .set('X-Hub-Signature-256', `sha256=${sig}`)
      .send(payload);
    expect(signed.status).toBe(200);
    delete process.env.WHATSAPP_APP_SECRET;
  });

  // A2
  it('Bot does not match a partial phone number to an existing customer', async () => {
    const res = await request(app)
      .post('/webhook/whatsapp/simulate')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ phone: '9', text: 'menu' });
    expect(res.status).toBe(200);
    expect(res.body.reply).toContain('Digite o seu Nome Completo');
  });

  // B: no internal error leakage
  it('Returns a generic 404 instead of a Prisma error message', async () => {
    const res = await request(app)
      .put('/appointments/does-not-exist')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ notes: 'x' });
    expect(res.status).toBe(404);
    expect(JSON.stringify(res.body)).not.toMatch(/prisma|invocation|Record to update/i);
  });

  it('Public employee list hides staff contact data', async () => {
    const res = await request(app).get('/employees');
    expect(res.status).toBe(200);
    for (const emp of res.body) {
      expect(emp).not.toHaveProperty('phone');
      expect(emp).not.toHaveProperty('email');
      expect(emp).not.toHaveProperty('cpf');
    }
  });
});
