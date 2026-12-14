import crypto from 'crypto';
import request from 'supertest';
import app, { prisma } from '../src/app';

const hash = (raw: string) => crypto.createHash('sha256').update(raw).digest('hex');

describe('Sessions, audit log and pagination', () => {
  jest.setTimeout(60000);

  const tag = `sess${Date.now()}`;
  let adminToken: string;
  let adminId: string;

  async function registerClient(suffix: string) {
    const res = await request(app)
      .post('/auth/register')
      .send({ email: `${tag}-${suffix}@example.com`, password: 'SenhaForte123', name: `Cliente ${suffix}` });
    expect(res.status).toBe(201);
    return res.body as { token: string; refreshToken: string; user: { id: string } };
  }

  beforeAll(async () => {
    const login = await request(app)
      .post('/auth/login')
      .send({ email: 'admin@barberosbao.com.br', password: '123456' });
    adminToken = login.body.token;
    adminId = login.body.user.id;
  });

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { email: { contains: tag } } });
    await prisma.client.deleteMany({ where: { name: { contains: tag } } });
    await prisma.auditLog.deleteMany({ where: { path: { contains: tag } } });
  });

  it('Login returns a refresh token and a short-lived access token', async () => {
    const s = await registerClient('a');
    expect(typeof s.refreshToken).toBe('string');
    const [, payload] = s.token.split('.');
    const claims = JSON.parse(Buffer.from(payload, 'base64url').toString());
    expect(claims.exp - claims.iat).toBeLessThanOrEqual(60 * 60);
    // Só o hash fica no banco
    const stored = await prisma.refreshToken.findUnique({ where: { tokenHash: hash(s.refreshToken) } });
    expect(stored?.userId).toBe(s.user.id);
  });

  it('Refresh rotates the token and the new access token works', async () => {
    const s = await registerClient('b');
    const r1 = await request(app).post('/auth/refresh').send({ refreshToken: s.refreshToken });
    expect(r1.status).toBe(200);
    expect(r1.body.refreshToken).not.toBe(s.refreshToken);

    const me = await request(app).get('/auth/me').set('Authorization', `Bearer ${r1.body.token}`);
    expect(me.status).toBe(200);
    expect(me.body.id).toBe(s.user.id);

    // Reuso logo em seguida (duas abas) é tolerado
    const again = await request(app).post('/auth/refresh').send({ refreshToken: s.refreshToken });
    expect(again.status).toBe(200);
  });

  it('Reusing an old refresh token after the grace window kills the whole session family', async () => {
    const s = await registerClient('c');
    const r1 = await request(app).post('/auth/refresh').send({ refreshToken: s.refreshToken });
    expect(r1.status).toBe(200);

    // Simula o atacante usando o token antigo minutos depois
    await prisma.refreshToken.update({
      where: { tokenHash: hash(s.refreshToken) },
      data: { rotatedAt: new Date(Date.now() - 5 * 60 * 1000) },
    });
    const stolen = await request(app).post('/auth/refresh').send({ refreshToken: s.refreshToken });
    expect(stolen.status).toBe(401);

    // O token legítimo da mesma família também morreu
    const legit = await request(app).post('/auth/refresh').send({ refreshToken: r1.body.refreshToken });
    expect(legit.status).toBe(401);
  });

  it('Logout revokes the refresh token on the server', async () => {
    const s = await registerClient('d');
    const out = await request(app).post('/auth/logout').send({ refreshToken: s.refreshToken });
    expect(out.status).toBe(204);
    const r = await request(app).post('/auth/refresh').send({ refreshToken: s.refreshToken });
    expect(r.status).toBe(401);
  });

  it('Changing the role also invalidates refresh tokens', async () => {
    const s = await registerClient('e');
    const promote = await request(app)
      .put(`/users/${s.user.id}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'barber' });
    expect(promote.status).toBe(200);
    const r = await request(app).post('/auth/refresh').send({ refreshToken: s.refreshToken });
    expect(r.status).toBe(401);
  });

  it('Rejects garbage refresh tokens', async () => {
    for (const refreshToken of [undefined, '', 'x'.repeat(500), 'not-a-real-token-but-long-enough']) {
      const r = await request(app).post('/auth/refresh').send({ refreshToken });
      expect(r.status).toBe(401);
    }
  });

  it('Records staff changes in the audit log, without the request body', async () => {
    const res = await request(app)
      .post('/clients')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: `Auditado ${tag}`, phone: '42999990000' });
    expect(res.status).toBe(201);

    let entry = null;
    for (let i = 0; i < 20 && !entry; i++) {
      entry = await prisma.auditLog.findFirst({
        where: { userId: adminId, method: 'POST', path: '/clients' },
        orderBy: { createdAt: 'desc' },
      });
      if (!entry) await new Promise((r) => setTimeout(r, 50));
    }
    expect(entry).not.toBeNull();
    expect(entry!.statusCode).toBe(201);
    expect(JSON.stringify(entry)).not.toContain('42999990000');

    const list = await request(app).get('/audit-logs?limit=5').set('Authorization', `Bearer ${adminToken}`);
    expect(list.status).toBe(200);
    expect(list.body.length).toBeLessThanOrEqual(5);
    expect(Number(list.headers['x-total-count'])).toBeGreaterThan(0);
  });

  it('Audit log is admin-only', async () => {
    const s = await registerClient('f');
    const res = await request(app).get('/audit-logs').set('Authorization', `Bearer ${s.token}`);
    expect(res.status).toBe(403);
  });

  it('Clients and users lists support limit/offset with X-Total-Count', async () => {
    for (const path of ['/clients', '/users']) {
      const res = await request(app).get(`${path}?limit=1`).set('Authorization', `Bearer ${adminToken}`);
      expect(res.status).toBe(200);
      expect(res.body.length).toBeLessThanOrEqual(1);
      expect(Number(res.headers['x-total-count'])).toBeGreaterThanOrEqual(res.body.length);
    }
    const search = await request(app)
      .get(`/clients?search=${encodeURIComponent(`Auditado ${tag}`)}`)
      .set('Authorization', `Bearer ${adminToken}`);
    expect(search.status).toBe(200);
    expect(search.body.every((c: any) => c.name.includes(tag))).toBe(true);
  });
});
