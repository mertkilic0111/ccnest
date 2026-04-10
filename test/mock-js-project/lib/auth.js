// Shared auth middleware for the mock project.
// ccnest fingerprint-agent should pick authMiddleware as the auth_middleware.

const { PrismaClient } = require('@prisma/client');

const prisma = new PrismaClient();

function sanitize(value) {
  if (value == null) return value;
  if (typeof value === 'string') {
    return value.replace(/[<>]/g, '').trim();
  }
  if (Array.isArray(value)) {
    return value.map(sanitize);
  }
  if (typeof value === 'object') {
    const out = {};
    for (const k of Object.keys(value)) out[k] = sanitize(value[k]);
    return out;
  }
  return value;
}

async function authMiddleware(req, res) {
  const token = req.headers['authorization'];
  if (!token || !token.startsWith('Bearer ')) {
    res.status(401).json({ error: 'unauthorized' });
    return null;
  }
  const user = await prisma.user.findUnique({ where: { token: token.slice(7) } });
  if (!user) {
    res.status(401).json({ error: 'unauthorized' });
    return null;
  }
  return user;
}

module.exports = { authMiddleware, sanitize, prisma };
