import 'dotenv/config';
import { Console } from 'node:console';
import { appendFileSync, existsSync, mkdirSync, renameSync, statSync } from 'node:fs';
import { Writable } from 'node:stream';

process.env.NODE_ENV = 'production';
process.env.COOKIE_SECURE ??= 'false';

if (!process.argv.includes('--console')) {
  mkdirSync('logs', { recursive: true });
  const logFile = 'logs/server.log';
  if (existsSync(logFile) && statSync(logFile).size > 20_000_000) {
    renameSync(logFile, 'logs/server-old.log');
  }
  const log = new Writable({
    write(chunk, _encoding, done) {
      try {
        appendFileSync(logFile, chunk);
        done();
      } catch (error) {
        done(error);
      }
    },
  });
  globalThis.console = new Console(log, log);
  process.on('uncaughtExceptionMonitor', (error) => console.error(error));
}

await import('../server/index.js');
