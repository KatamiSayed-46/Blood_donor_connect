const jwt = require('jsonwebtoken');

const secret = () => process.env.JWT_SECRET || 'dev-secret';

function sign(user) {
  return jwt.sign({ id: user.user_id, role: user.role }, secret(), {
    expiresIn: process.env.JWT_EXPIRES || '7d',
  });
}

function verifyToken(token) {
  return jwt.verify(token, secret());
}

function requireAuth(req, res, next) {
  const h = req.headers.authorization || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'Not authenticated' });
  try {
    req.user = verifyToken(token);
    next();
  } catch {
    res.status(401).json({ error: 'Invalid or expired token' });
  }
}

function requireAdmin(req, res, next) {
  if (req.user?.role !== 'admin') return res.status(403).json({ error: 'Admin only' });
  next();
}

// Standard pagination: ?page=1&limit=10
function paging(req, maxLimit = 50) {
  const page = Math.max(1, parseInt(req.query.page) || 1);
  const limit = Math.min(maxLimit, Math.max(1, parseInt(req.query.limit) || 10));
  return { page, limit, offset: (page - 1) * limit };
}

module.exports = { sign, verifyToken, requireAuth, requireAdmin, paging };
