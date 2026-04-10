const { authMiddleware, sanitize, prisma } = require('../../lib/auth');

module.exports = async function handler(req, res) {
  const user = await authMiddleware(req, res);
  if (!user) return;

  const payload = sanitize(req.body || {});

  try {
    await prisma.auditLog.create({
      data: { action: 'products-create', userId: user.id, payload: JSON.stringify(payload) },
    });
    res.status(200).json({ ok: true, echo: payload });
  } catch (e) {
    res.status(500).json({ error: 'internal' });
  }
};
