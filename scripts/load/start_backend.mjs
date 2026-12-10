import { getEnv, setEnvForTesting } from '../../backend/dist/config/env.js';
import { start } from '../../backend/dist/server.js';

getEnv();
setEnvForTesting({
  PORT: Number(process.env.LOAD_PORT || 4010),
  LOG_LEVEL: 'error',
  DEV_SKIP_OTP: true,
});

start().catch((err) => {
  console.error(err);
  process.exit(1);
});
