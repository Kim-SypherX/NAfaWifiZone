/**
 * Limiteur de tentatives (anti force brute sur les codes de tickets).
 * Un appareil (MAC) qui enchaine les codes invalides sur une station est bloque
 * temporairement : deviner un code a 6 chiffres devient impraticable.
 * Stockage memoire : suffisant pour une instance ; a remplacer par Redis en multi-instance.
 */
function createAttemptLimiter({ maxFailures = 5, windowMs = 10 * 60 * 1000, blockMs = 15 * 60 * 1000 } = {}) {
  const entries = new Map();

  function prune(now) {
    if (entries.size < 5000) return;
    for (const [key, e] of entries) {
      if (e.blockedUntil < now && e.windowStart + windowMs < now) entries.delete(key);
    }
  }

  return {
    /** Millisecondes de blocage restantes (0 si libre). */
    blockedFor(key, now = Date.now()) {
      const e = entries.get(key);
      return e && e.blockedUntil > now ? e.blockedUntil - now : 0;
    },
    fail(key, now = Date.now()) {
      prune(now);
      let e = entries.get(key);
      if (!e || e.windowStart + windowMs < now) {
        e = { failures: 0, windowStart: now, blockedUntil: 0 };
        entries.set(key, e);
      }
      e.failures += 1;
      if (e.failures >= maxFailures) {
        e.blockedUntil = now + blockMs;
        e.failures = 0;
        e.windowStart = now;
      }
    },
    reset(key) {
      entries.delete(key);
    },
  };
}

module.exports = { createAttemptLimiter };
