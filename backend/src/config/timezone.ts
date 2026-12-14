// Deve ser o PRIMEIRO import da aplicação.
// Todas as datas "locais" (agenda, "hoje" do dashboard, horários do bot) passam a ser
// calculadas no horário de Brasília, independente do fuso do servidor (Render roda em UTC).
process.env.TZ = process.env.APP_TIMEZONE || 'America/Sao_Paulo';

export {};
