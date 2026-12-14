import './config/timezone';
import app from './app';
import dotenv from 'dotenv';
import { getJwtSecret } from './middleware/auth';

dotenv.config();

// Falha no boot (e não a cada request) se o segredo do JWT for inseguro em produção
getJwtSecret();

const port = process.env.PORT || 3000;

app.listen(port, () => {
  console.log(`Server running on http://localhost:${port} (TZ=${process.env.TZ})`);
});
