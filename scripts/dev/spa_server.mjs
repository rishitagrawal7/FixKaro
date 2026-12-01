import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const port = Number(process.argv[2] || 8080);
const rootDir = path.resolve(process.argv[3] || '.');

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.map': 'application/json',
};

const indexPath = path.join(rootDir, 'index.html');

const server = http.createServer((req, res) => {
  const urlPath = (req.url || '/').split('?')[0];
  let safePath = '/';
  try {
    safePath = path.posix.normalize(decodeURIComponent(urlPath));
  } catch {
    res.writeHead(400);
    res.end('Bad Request');
    return;
  }

  const relPath = safePath.replace(/^\/+/, '');
  let targetPath = path.join(rootDir, relPath || 'index.html');

  if (!targetPath.startsWith(rootDir)) {
    res.writeHead(403);
    res.end('Forbidden');
    return;
  }

  const serveFile = (filePath) => {
    const ext = path.extname(filePath).toLowerCase();
    const contentType = MIME_TYPES[ext] || 'application/octet-stream';
    res.writeHead(200, {
      'Content-Type': contentType,
      'Cache-Control': 'no-cache, no-store, must-revalidate',
    });
    fs.createReadStream(filePath).pipe(res);
  };

  fs.stat(targetPath, (err, stat) => {
    if (!err && stat.isFile()) {
      serveFile(targetPath);
      return;
    }
    if (!err && stat.isDirectory()) {
      const dirIndex = path.join(targetPath, 'index.html');
      if (fs.existsSync(dirIndex)) {
        serveFile(dirIndex);
        return;
      }
    }
    // SPA fallback to index.html for client-side routes
    if (fs.existsSync(indexPath)) {
      serveFile(indexPath);
    } else {
      res.writeHead(404);
      res.end('Not Found');
    }
  });
});

server.listen(port, '127.0.0.1', () => {
  console.log(`[spa_server] Serving ${rootDir} at http://127.0.0.1:${port}`);
});
