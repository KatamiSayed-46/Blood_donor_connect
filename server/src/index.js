require('dotenv').config();
require('express-async-errors');
const fs = require('fs');
const path = require('path');
const http = require('http');
const express = require('express');
const cors = require('cors');
const { Server } = require('socket.io');
const { verifyToken } = require('./core/auth');
const { loadFlags } = require('./core/modules');
const realtime = require('./core/realtime');

const app = express();
app.use(cors());
app.use(express.json({ limit: '5mb' }));

const server = http.createServer(app);
const io = new Server(server, { cors: { origin: '*' } });
realtime.setIo(io);

io.use((socket, next) => {
  try {
    socket.user = verifyToken(socket.handshake.auth?.token);
    next();
  } catch {
    next(new Error('unauthorized'));
  }
});

const flags = loadFlags();

app.use('/uploads', express.static(path.join(__dirname, '../uploads')));
app.get('/api/health', (_req, res) => res.json({ ok: true, time: new Date().toISOString() }));
app.get('/api/config/modules', (_req, res) => res.json(flags));

// Auto-register every folder in src/modules that exports { flag, path, router, onSocket?, init? }
const modulesDir = path.join(__dirname, 'modules');
const loaded = [];
for (const name of fs.readdirSync(modulesDir)) {
  const file = path.join(modulesDir, name, 'index.js');
  if (!fs.existsSync(file)) continue;
  const mod = require(file);
  if (!flags[mod.flag]) {
    console.log(`[module] ${name}: disabled`);
    continue;
  }
  app.use(`/api/${mod.path}`, mod.router);
  loaded.push(mod);
  console.log(`[module] ${name}: enabled`);
}

io.on('connection', (socket) => {
  realtime.userConnected(socket);
  loaded.forEach((m) => m.onSocket && m.onSocket(io, socket));
  socket.on('disconnect', () => realtime.userDisconnected(socket));
});
loaded.forEach((m) => m.init && m.init(app));

app.use((req, res) => res.status(404).json({ error: 'Not found' }));
app.use((err, _req, res, _next) => {
  // Expected errors (validation, OTP limits...) carry a user-facing message and extra fields such as retry_after
  if (err.isAppError) return res.status(err.status).json({ error: err.message, ...err.extra });
  // Malformed JSON / oversized bodies come from body-parser with a 4xx status
  if (err.status && err.status < 500) return res.status(err.status).json({ error: 'Invalid request' });
  console.error(err);
  res.status(500).json({ error: 'Server error' });
});

const port = process.env.PORT || 4000;
server.listen(port, '0.0.0.0', () => console.log(`API on :${port}`));
