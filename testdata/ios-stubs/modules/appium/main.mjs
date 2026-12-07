#!/usr/bin/env node
// Appium, for the tests: one session with the counter in front, its tree as
// the real driver answered it (../../source.json), its pid in $HOME/appium.pid.
import { createServer } from 'node:http';
import { readFileSync, writeFileSync } from 'node:fs';

writeFileSync(process.env.HOME + '/appium.pid', String(process.pid));
const source = readFileSync(new URL('../../source.json', import.meta.url), 'utf8');
const pixel = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
createServer(async (req, res) => {
  let body = '';
  for await (const chunk of req) body += chunk;
  const { script } = body ? JSON.parse(body) : {};
  const value = script === 'mobile: activeAppInfo' ? { bundleId: 'dev.trot-cli.counter' }
    : script === 'mobile: source' ? JSON.parse(source)
    : req.url.endsWith('/screenshot') ? pixel
    : { sessionId: 'stub' };
  res.setHeader('content-type', 'application/json');
  res.end(JSON.stringify({ value }));
}).listen(Number(process.argv[process.argv.indexOf('--port') + 1]), '127.0.0.1');
