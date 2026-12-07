// The counter's server: the price of a mug, on 127.0.0.1 at the port given.
import { createServer } from 'node:http';

createServer((_, res) => res.end('$10')).listen(Number(process.argv[2]), '127.0.0.1');
