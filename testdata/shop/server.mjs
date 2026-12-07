// The shop: serves index.html on 127.0.0.1 at the port given.
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';

const page = readFileSync(new URL('./index.html', import.meta.url));
createServer((_, res) => {
  res.writeHead(200, { 'content-type': 'text/html' });
  res.end(page);
}).listen(Number(process.argv[2]), '127.0.0.1');
