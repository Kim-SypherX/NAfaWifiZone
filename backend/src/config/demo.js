/**
 * Mode demonstration : autorise les replis "en memoire" quand la base est injoignable.
 * DESACTIVE par defaut : en exploitation, un ticket qui n'existe pas en base ne doit
 * jamais etre imprime ni vendu (il serait refuse par le routeur / RADIUS).
 */
module.exports = {
  enabled: String(process.env.DEMO_MODE || 'false').toLowerCase() === 'true',
};
