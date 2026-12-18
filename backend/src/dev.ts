/**
 * `npm run dev`: the only way the development paths open without setting NODE_ENV by hand.
 * The server itself treats an unset NODE_ENV as production.
 */
process.env.NODE_ENV ||= 'development';
void import('./server.js');
