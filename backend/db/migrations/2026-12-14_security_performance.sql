-- Migração: segurança e desempenho (2026-12-14)
-- Idempotente: pode ser executada mais de uma vez sem erro.
-- Aplique ANTES de publicar o novo backend (o código novo lê estas colunas):
--   psql "$DIRECT_URL" -f db/migrations/2026-12-14_security_performance.sql
-- ou cole no SQL Editor do Supabase.
-- Alternativa equivalente: `npx prisma db push` (só adiciona, não apaga nada).

BEGIN;

-- Revogação de token e bloqueio de login por conta
ALTER TABLE "User" ADD COLUMN IF NOT EXISTS "failedLoginAttempts" INTEGER NOT NULL DEFAULT 0;
ALTER TABLE "User" ADD COLUMN IF NOT EXISTS "lockedUntil" TIMESTAMP(3);
ALTER TABLE "User" ADD COLUMN IF NOT EXISTS "tokenVersion" INTEGER NOT NULL DEFAULT 0;

-- Dono do agendamento
ALTER TABLE "Appointment" ADD COLUMN IF NOT EXISTS "userId" TEXT;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'Appointment_userId_fkey') THEN
    ALTER TABLE "Appointment" ADD CONSTRAINT "Appointment_userId_fkey"
      FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

-- Agendamentos antigos criados pelo app cliente gravavam o id do usuário em "clientName".
-- Vincula esses registros ao dono para que continuem aparecendo para ele.
UPDATE "Appointment" a
   SET "userId" = u."id"
  FROM "User" u
 WHERE a."userId" IS NULL
   AND a."clientName" = u."id";

-- OTP de login por celular
CREATE TABLE IF NOT EXISTS "PhoneOtp" (
    "id" TEXT NOT NULL,
    "phone" TEXT NOT NULL,
    "codeHash" TEXT NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "consumedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "PhoneOtp_pkey" PRIMARY KEY ("id")
);

-- Sessões do bot do WhatsApp
CREATE TABLE IF NOT EXISTS "BotSession" (
    "phone" TEXT NOT NULL,
    "data" TEXT NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "BotSession_pkey" PRIMARY KEY ("phone")
);

-- Índices
CREATE INDEX IF NOT EXISTS "PhoneOtp_phone_createdAt_idx" ON "PhoneOtp"("phone", "createdAt");
CREATE INDEX IF NOT EXISTS "BotSession_updatedAt_idx" ON "BotSession"("updatedAt");
CREATE INDEX IF NOT EXISTS "User_phone_idx" ON "User"("phone");
CREATE INDEX IF NOT EXISTS "Client_phone_idx" ON "Client"("phone");
CREATE INDEX IF NOT EXISTS "Client_createdAt_idx" ON "Client"("createdAt");
CREATE INDEX IF NOT EXISTS "Employee_branchId_idx" ON "Employee"("branchId");
CREATE INDEX IF NOT EXISTS "Service_branchId_idx" ON "Service"("branchId");
CREATE INDEX IF NOT EXISTS "Service_name_idx" ON "Service"("name");
CREATE INDEX IF NOT EXISTS "StockMovement_createdAt_idx" ON "StockMovement"("createdAt");
CREATE INDEX IF NOT EXISTS "Appointment_dateTime_idx" ON "Appointment"("dateTime");
CREATE INDEX IF NOT EXISTS "Appointment_branchId_dateTime_idx" ON "Appointment"("branchId", "dateTime");
CREATE INDEX IF NOT EXISTS "Appointment_barberName_dateTime_idx" ON "Appointment"("barberName", "dateTime");
CREATE INDEX IF NOT EXISTS "Appointment_userId_idx" ON "Appointment"("userId");
CREATE INDEX IF NOT EXISTS "Appointment_clientPhone_idx" ON "Appointment"("clientPhone");
CREATE INDEX IF NOT EXISTS "FinancialTransaction_type_date_idx" ON "FinancialTransaction"("type", "date");
CREATE INDEX IF NOT EXISTS "FinancialTransaction_date_idx" ON "FinancialTransaction"("date");
CREATE INDEX IF NOT EXISTS "Bill_status_dueDate_idx" ON "Bill"("status", "dueDate");
CREATE INDEX IF NOT EXISTS "CashShift_status_idx" ON "CashShift"("status");
CREATE INDEX IF NOT EXISTS "CashMovement_cashShiftId_idx" ON "CashMovement"("cashShiftId");

-- RLS nas tabelas novas (mesmo padrão do scripts/enable_rls.ts: bloqueia a REST API pública do Supabase)
ALTER TABLE "PhoneOtp" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "BotSession" ENABLE ROW LEVEL SECURITY;

-- Refresh tokens (sessões curtas com renovação)
CREATE TABLE IF NOT EXISTS "RefreshToken" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "tokenHash" TEXT NOT NULL,
    "familyId" TEXT NOT NULL,
    "tokenVersion" INTEGER NOT NULL DEFAULT 0,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "rotatedAt" TIMESTAMP(3),
    "revokedAt" TIMESTAMP(3),
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "RefreshToken_pkey" PRIMARY KEY ("id")
);
ALTER TABLE "RefreshToken" ADD COLUMN IF NOT EXISTS "rotatedAt" TIMESTAMP(3);
CREATE UNIQUE INDEX IF NOT EXISTS "RefreshToken_tokenHash_key" ON "RefreshToken"("tokenHash");
CREATE INDEX IF NOT EXISTS "RefreshToken_userId_idx" ON "RefreshToken"("userId");
CREATE INDEX IF NOT EXISTS "RefreshToken_familyId_idx" ON "RefreshToken"("familyId");
CREATE INDEX IF NOT EXISTS "RefreshToken_expiresAt_idx" ON "RefreshToken"("expiresAt");
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'RefreshToken_userId_fkey') THEN
    ALTER TABLE "RefreshToken" ADD CONSTRAINT "RefreshToken_userId_fkey"
      FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;

-- Log de auditoria das alterações feitas pela equipe
CREATE TABLE IF NOT EXISTS "AuditLog" (
    "id" TEXT NOT NULL,
    "userId" TEXT,
    "userEmail" TEXT,
    "role" TEXT,
    "method" TEXT NOT NULL,
    "path" TEXT NOT NULL,
    "statusCode" INTEGER NOT NULL,
    "ip" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "AuditLog_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "AuditLog_createdAt_idx" ON "AuditLog"("createdAt");
CREATE INDEX IF NOT EXISTS "AuditLog_userId_createdAt_idx" ON "AuditLog"("userId", "createdAt");

ALTER TABLE "RefreshToken" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "AuditLog" ENABLE ROW LEVEL SECURITY;

COMMIT;
