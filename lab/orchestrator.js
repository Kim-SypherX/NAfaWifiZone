#!/usr/bin/env node
/**
 * Orchestrateur du Lab Virtuel Multi-MikroTik CHR (RouterOS v7) — Nafa WiFi Zone
 *
 * Déploie sans sudo :
 *  - 1 concentrateur WireGuard réel dans le noyau Linux (interface `wg-nafa-hub`, UDP 51820)
 *    via un conteneur utilitaire léger (`nafa-wg-tools:local`),
 *  - 3 vrais routeurs virtuels MikroTik CHR 7.16.2 accélérés par KVM (`qemu-system-x86_64 -enable-kvm`) :
 *      * chr-1 : "Lab Station 1 - Centre Ville" (Propriétaire 1)
 *      * chr-2 : "Lab Station 2 - Grand Marche" (Propriétaire 1 — même réseau pour roaming & synchro)
 *      * chr-3 : "Lab Station 3 - Concurrent"   (Propriétaire 2 — isolation multi-locataires)
 *  - Provisionnement automatique par SSH/SFTP avec le VRAI script `.rsc` généré par le backend Nafa.
 */

const fs = require('fs');
const net = require('net');
const path = require('path');
const crypto = require('crypto');
const { execFileSync, spawn } = require('child_process');

const ROOT_DIR = path.resolve(__dirname, '..');
const BACKEND_DIR = path.join(ROOT_DIR, 'backend');
const LAB_DIR = __dirname;
const IMAGES_DIR = path.join(LAB_DIR, '.images');
const VMS_DIR = path.join(LAB_DIR, '.vms');
const STATE_DIR = path.join(LAB_DIR, '.state');

// Chargement des modules depuis backend/node_modules
const dotenv = require(path.join(BACKEND_DIR, 'node_modules/dotenv'));
const bcrypt = require(path.join(BACKEND_DIR, 'node_modules/bcryptjs'));
const jwt = require(path.join(BACKEND_DIR, 'node_modules/jsonwebtoken'));
const { Client: SshClient } = require(path.join(BACKEND_DIR, 'node_modules/ssh2'));

const ENV_PATH = path.join(BACKEND_DIR, '.env');
dotenv.config({ path: ENV_PATH });

const prisma = require(path.join(BACKEND_DIR, 'src/config/database'));
const { generateKeyPair, allocateSubnetOctet, calculateTunnelIps } = require(path.join(BACKEND_DIR, 'src/services/wireguardService'));
const { pingRouter } = require(path.join(BACKEND_DIR, 'src/services/mikrotikService'));

const BASE_QCOW2 = path.join(IMAGES_DIR, 'chr-7.16.2-base.qcow2');
const HUB_STATE_FILE = path.join(STATE_DIR, 'hub.json');
const LAB_STATE_FILE = path.join(STATE_DIR, 'routers.json');
const WG_IFACE = 'wg-nafa-hub';
const WG_DOCKER_IMAGE = 'nafa-wg-tools:local';
const CHR_ADMIN_PASS = 'NafaLab2026!';
const BACKEND_PORT = parseInt(process.env.PORT, 10) || 3000;
const BACKEND_URL = `http://127.0.0.1:${BACKEND_PORT}`;

const ROUTER_SPECS = [
  {
    key: 'chr-1',
    identity: 'Nafa-CHR-1',
    siteNom: 'Lab CHR-1 Centre-Ville',
    siteAdresse: 'Secteur 1, Bobo-Dioulasso (Virtuel CHR)',
    ownerEmail: 'proprio@nafawifi.com',
    ownerNom: 'Propriétaire Démo 1',
    sshPort: 2211,
    webPort: 18081,
    lanUdpLocal: 19101,
    lanUdpRemote: 19201,
    macWan: '52:54:00:99:01:01',
    macLan: '52:54:00:99:01:02',
  },
  {
    key: 'chr-2',
    identity: 'Nafa-CHR-2',
    siteNom: 'Lab CHR-2 Grand-Marche',
    siteAdresse: 'Secteur 10, Bobo-Dioulasso (Virtuel CHR)',
    ownerEmail: 'proprio@nafawifi.com',
    ownerNom: 'Propriétaire Démo 1',
    sshPort: 2212,
    webPort: 18082,
    lanUdpLocal: 19102,
    lanUdpRemote: 19202,
    macWan: '52:54:00:99:02:01',
    macLan: '52:54:00:99:02:02',
  },
  {
    key: 'chr-3',
    identity: 'Nafa-CHR-3',
    siteNom: 'Lab CHR-3 Concurrent',
    siteAdresse: 'Secteur 25, Ouagadougou (Virtuel CHR)',
    ownerEmail: 'proprio2.lab@nafawifi.com',
    ownerNom: 'Propriétaire Lab 2 (Isolé)',
    sshPort: 2213,
    webPort: 18083,
    lanUdpLocal: 19103,
    lanUdpRemote: 19203,
    macWan: '52:54:00:99:03:01',
    macLan: '52:54:00:99:03:02',
  },
];

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

function ensureDirs() {
  for (const d of [IMAGES_DIR, VMS_DIR, STATE_DIR]) {
    fs.mkdirSync(d, { recursive: true });
  }
}

function isProcessAlive(pid) {
  if (!pid || typeof pid !== 'number') return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch (_) {
    return false;
  }
}

/**
 * 1. Image Docker utilitaire pour piloter l'interface noyau WireGuard sans sudo
 */
function ensureWgDockerImage() {
  try {
    execFileSync('docker', ['image', 'inspect', WG_DOCKER_IMAGE], { stdio: 'ignore' });
  } catch (_) {
    console.log('[Lab] Construction de l\'image utilitaire WireGuard (nafa-wg-tools:local)...');
    execFileSync('docker', ['build', '-t', WG_DOCKER_IMAGE, '-f', path.join(LAB_DIR, 'Dockerfile.wg'), LAB_DIR], {
      stdio: 'inherit',
    });
  }
}

function runWgContainerShell(script) {
  return execFileSync(
    'docker',
    ['run', '--rm', '--network=host', '--cap-add=NET_ADMIN', WG_DOCKER_IMAGE, 'sh', '-ce', script],
    { encoding: 'utf8' },
  );
}

/**
 * 2. Clé privée / publique persistante du concentrateur WireGuard central
 */
function ensureHubKeysAndEnv() {
  let hub = null;
  if (fs.existsSync(HUB_STATE_FILE)) {
    try {
      hub = JSON.parse(fs.readFileSync(HUB_STATE_FILE, 'utf8'));
    } catch (_) {}
  }
  if (!hub || !hub.privateKey || !hub.publicKey) {
    hub = generateKeyPair();
    fs.writeFileSync(HUB_STATE_FILE, JSON.stringify(hub, null, 2), { mode: 0o600 });
    console.log(`[Lab] Nouvelle paire de clés WireGuard Hub générée (clé publique : ${hub.publicKey})`);
  }

  // Mettre à jour WG_SERVER_PUBLIC_KEY et WIREGUARD_SERVER_PUBLIC_KEY dans backend/.env si différentes
  let envContent = fs.existsSync(ENV_PATH) ? fs.readFileSync(ENV_PATH, 'utf8') : '';
  let changed = false;

  for (const keyName of ['WG_SERVER_PUBLIC_KEY', 'WIREGUARD_SERVER_PUBLIC_KEY']) {
    const regex = new RegExp(`^${keyName}=.*$`, 'm');
    const targetLine = `${keyName}="${hub.publicKey}"`;
    if (regex.test(envContent)) {
      const currentMatch = envContent.match(regex)[0];
      if (currentMatch !== targetLine) {
        envContent = envContent.replace(regex, targetLine);
        changed = true;
      }
    } else {
      envContent = `${envContent.replace(/\s*$/, '')}\n${targetLine}\n`;
      changed = true;
    }
  }

  if (changed) {
    fs.writeFileSync(ENV_PATH, envContent, 'utf8');
    console.log('[Lab] Clé publique du concentrateur WireGuard synchronisée dans backend/.env');
  }
  process.env.WG_SERVER_PUBLIC_KEY = hub.publicKey;
  process.env.WIREGUARD_SERVER_PUBLIC_KEY = hub.publicKey;

  return { hub, envChanged: changed };
}

/**
 * 3. Vérifie que le backend Nafa tourne sur :3000 avec la bonne clé WireGuard
 */
async function ensureBackendRunning(restartRequired = false) {
  const healthOk = async () => {
    try {
      const r = await fetch(`${BACKEND_URL}/health`, { signal: AbortSignal.timeout(1500) });
      return r.ok;
    } catch (_) {
      return false;
    }
  };

  const statePidFile = path.join(STATE_DIR, 'backend.pid');
  if (restartRequired && fs.existsSync(statePidFile)) {
    const oldPid = parseInt(fs.readFileSync(statePidFile, 'utf8'), 10);
    if (isProcessAlive(oldPid)) {
      console.log(`[Lab] Redémarrage du backend lancé par le lab (PID ${oldPid}) pour recharger WG_SERVER_PUBLIC_KEY...`);
      try { process.kill(oldPid, 'SIGTERM'); } catch (_) {}
      await sleep(800);
    }
  }

  if (await healthOk()) {
    if (restartRequired) {
      console.log('[Lab] Note : un backend externe tourne déjà sur :3000. Redémarrage pour prendre en compte la clé WireGuard...');
      try {
        const pidOut = execFileSync('sh', ['-c', "ss -ltnp sport = :3000 | sed -n 's/.*pid=\\([0-9]*\\).*/\\1/p' | head -n1"], { encoding: 'utf8' }).trim();
        if (pidOut) {
          process.kill(parseInt(pidOut, 10), 'SIGTERM');
          await sleep(1000);
        }
      } catch (_) {}
    } else {
      return;
    }
  }

  if (!(await healthOk())) {
    console.log(`[Lab] Démarrage du backend Nafa sur le port ${BACKEND_PORT}...`);
    const logFd = fs.openSync(path.join(STATE_DIR, 'backend.log'), 'a');
    const child = spawn(process.execPath, ['src/app.js'], {
      cwd: BACKEND_DIR,
      detached: true,
      stdio: ['ignore', logFd, logFd],
      env: { ...process.env },
    });
    child.unref();
    fs.writeFileSync(statePidFile, String(child.pid));

    for (let i = 0; i < 20; i++) {
      if (await healthOk()) {
        console.log(`[Lab] Backend Nafa prêt sur ${BACKEND_URL} (PID ${child.pid}).`);
        return;
      }
      await sleep(400);
    }
    throw new Error('Impossible de démarrer le backend Nafa sur le port 3000.');
  }
}

/**
 * 4. Crée ou récupère les propriétaires et les 3 stations dans MySQL
 */
async function ensureLabSitesInDatabase() {
  const hash = await bcrypt.hash('proprio123', 10);
  const adminHash = await bcrypt.hash('admin123', 10);

  const admin = await prisma.user.upsert({
    where: { email: 'admin@nafawifi.com' },
    update: {},
    create: { nom: 'Admin Nafa', email: 'admin@nafawifi.com', password: adminHash, role: 'ADMIN' },
  });

  const owners = {};
  for (const spec of ROUTER_SPECS) {
    if (!owners[spec.ownerEmail]) {
      owners[spec.ownerEmail] = await prisma.user.upsert({
        where: { email: spec.ownerEmail },
        update: {},
        create: {
          nom: spec.ownerNom,
          email: spec.ownerEmail,
          password: hash,
          role: 'PROPRIETAIRE',
        },
      });
    }
  }

  const sitesByKey = {};
  for (const spec of ROUTER_SPECS) {
    const owner = owners[spec.ownerEmail];
    let site = await prisma.site.findFirst({
      where: { nom: spec.siteNom },
      include: { profils: true },
    });

    if (!site) {
      const subnetOctet = await allocateSubnetOctet();
      const tunnelIps = calculateTunnelIps(subnetOctet);
      const { privateKey, publicKey } = generateKeyPair();
      const onboardingToken = crypto.randomBytes(24).toString('hex');
      const apiPassword = crypto.randomBytes(8).toString('hex');

      site = await prisma.site.create({
        data: {
          nom: spec.siteNom,
          adresse: spec.siteAdresse,
          subnetOctet,
          mikrotikHost: tunnelIps.clientIpPlain,
          mikrotikPort: 8728,
          mikrotikUser: 'nafa_api',
          mikrotikPassword: apiPassword,
          tunnelIp: tunnelIps.clientIp,
          wireguardPrivateKey: privateKey,
          wireguardPublicKey: publicKey,
          onboardingToken,
          statut: 'EN_ATTENTE',
          proprietaireId: owner.id,
          profils: {
            create: [
              { nom: 'Pass 1 Heure', duree: 60, debit: '2M/2M', prix: 100 },
              { nom: 'Pass 3 Heures', duree: 180, debit: '3M/3M', prix: 250 },
              { nom: 'Pass 24 Heures', duree: 1440, debit: '5M/5M', prix: 500 },
              { nom: 'Pass 1 Mois', duree: 43200, debit: '10M/10M', prix: 10000 },
            ],
          },
        },
        include: { profils: true },
      });
      console.log(`[Lab] Site créé en base : ${site.nom} -> Tunnel ${site.tunnelIp}`);
    } else if (!site.wireguardPrivateKey || !site.wireguardPublicKey || !site.onboardingToken) {
      const kp = generateKeyPair();
      const tunnelIps = calculateTunnelIps(site.subnetOctet);
      site = await prisma.site.update({
        where: { id: site.id },
        data: {
          mikrotikHost: tunnelIps.clientIpPlain,
          tunnelIp: tunnelIps.clientIp,
          wireguardPrivateKey: kp.privateKey,
          wireguardPublicKey: kp.publicKey,
          onboardingToken: site.onboardingToken || crypto.randomBytes(24).toString('hex'),
          mikrotikUser: site.mikrotikUser || 'nafa_api',
          mikrotikPassword: site.mikrotikPassword || crypto.randomBytes(8).toString('hex'),
        },
        include: { profils: true },
      });
    }

    sitesByKey[spec.key] = site;
  }

  return { admin, sitesByKey };
}

/**
 * 5. Configure l'interface WireGuard centrale `wg-nafa-hub` avec TOUS les sites de la base
 */
async function syncWireGuardHub(hub) {
  ensureWgDockerImage();
  const allSites = await prisma.site.findMany({
    where: { wireguardPublicKey: { not: null } },
    orderBy: { subnetOctet: 'asc' },
  });

  const wgPort = parseInt(process.env.WG_SERVER_PORT, 10) || 51820;
  const lines = [
    `ip link show ${WG_IFACE} >/dev/null 2>&1 || ip link add dev ${WG_IFACE} type wireguard`,
    `printf '%s' '${hub.privateKey}' > /tmp/wg_hub.key`,
    `wg set ${WG_IFACE} listen-port ${wgPort} private-key /tmp/wg_hub.key`,
    `rm -f /tmp/wg_hub.key`,
    `ip link set up dev ${WG_IFACE}`,
  ];

  const isValidWgKey = (k) =>
    typeof k === 'string' && /^[A-Za-z0-9+/]{43}=$/.test(k) && Buffer.from(k, 'base64').length === 32;

  let syncedPeers = 0;
  for (const s of allSites) {
    if (!isValidWgKey(s.wireguardPublicKey)) continue;
    const ips = calculateTunnelIps(s.subnetOctet);
    lines.push(`ip addr replace ${ips.serverIp} dev ${WG_IFACE}`);
    lines.push(`wg set ${WG_IFACE} peer '${s.wireguardPublicKey}' allowed-ips ${ips.clientIpPlain}/32`);
    syncedPeers++;
  }

  runWgContainerShell(lines.join('\n'));
  console.log(`[Lab] Concentrateur WireGuard '${WG_IFACE}' actif sur UDP :${wgPort} (${syncedPeers} pair(s) synchronisé(s)).`);
}

/**
 * 6. Démarre une VM MikroTik CHR sous QEMU/KVM
 */
function startChrVm(spec) {
  if (!fs.existsSync(BASE_QCOW2)) {
    throw new Error(`Image de base introuvable : ${BASE_QCOW2}`);
  }

  const diskPath = path.join(VMS_DIR, `${spec.key}.qcow2`);
  const pidPath = path.join(VMS_DIR, `${spec.key}.pid`);
  const logPath = path.join(VMS_DIR, `${spec.key}.log`);

  let isFreshDisk = false;
  if (!fs.existsSync(diskPath)) {
    execFileSync('qemu-img', ['create', '-f', 'qcow2', '-F', 'qcow2', '-b', BASE_QCOW2, diskPath], {
      stdio: 'ignore',
    });
    isFreshDisk = true;
  }

  if (fs.existsSync(pidPath)) {
    const existingPid = parseInt(fs.readFileSync(pidPath, 'utf8'), 10);
    if (isProcessAlive(existingPid)) {
      console.log(`[Lab] VM ${spec.key} déjà en cours d'exécution (PID ${existingPid}, SSH 127.0.0.1:${spec.sshPort}).`);
      return { pid: existingPid, isFreshDisk: false };
    }
  }

  const args = [
    '-name', spec.identity,
    '-enable-kvm',
    '-cpu', 'host',
    '-smp', '1',
    '-m', '192M',
    '-display', 'none',
    '-daemonize',
    '-pidfile', pidPath,
    '-drive', `file=${diskPath},if=virtio,format=qcow2`,
    // ether1 = WAN (DHCP 10.0.2.15/24, passerelle hôte 10.0.2.2 -> UDP 51820 WireGuard)
    '-netdev', `user,id=wan0,hostfwd=tcp:127.0.0.1:${spec.sshPort}-:22,hostfwd=tcp:127.0.0.1:${spec.webPort}-:80`,
    '-device', `virtio-net-pci,netdev=wan0,mac=${spec.macWan}`,
    // ether2 = LAN Hotspot (bridge1 sur MikroTik, lien actif sans serveur DHCP parasite)
    '-netdev', `socket,id=lan0,udp=127.0.0.1:${spec.lanUdpRemote},localaddr=127.0.0.1:${spec.lanUdpLocal}`,
    '-device', `virtio-net-pci,netdev=lan0,mac=${spec.macLan}`,
    '-serial', `file:${logPath}`,
  ];

  execFileSync('qemu-system-x86_64', args);
  const pid = parseInt(fs.readFileSync(pidPath, 'utf8'), 10);
  console.log(`[Lab] VM MikroTik ${spec.key} démarrée (PID ${pid}, SSH -> 127.0.0.1:${spec.sshPort}, WebFig -> http://127.0.0.1:${spec.webPort}).`);
  return { pid, isFreshDisk };
}

function waitTcpOpen(port, timeoutMs = 45000) {
  const start = Date.now();
  return new Promise((resolve, reject) => {
    const attempt = () => {
      const sock = net.createConnection({ host: '127.0.0.1', port });
      let settled = false;
      sock.setTimeout(1500);
      sock.once('data', (chunk) => {
        if (settled) return;
        if (chunk.toString('utf8').includes('SSH-')) {
          settled = true;
          sock.destroy();
          resolve();
        }
      });
      const retry = () => {
        if (settled) return;
        settled = true;
        sock.destroy();
        if (Date.now() - start >= timeoutMs) {
          reject(new Error(`Délai dépassé en attendant SSH sur 127.0.0.1:${port}`));
        } else {
          setTimeout(attempt, 700);
        }
      };
      sock.once('error', retry);
      sock.once('timeout', retry);
      sock.once('close', retry);
    };
    attempt();
  });
}

function connectSsh(port, username, password) {
  return new Promise((resolve, reject) => {
    const conn = new SshClient();
    conn
      .once('ready', () => resolve(conn))
      .once('error', (err) => reject(err))
      .connect({
        host: '127.0.0.1',
        port,
        username,
        password,
        readyTimeout: 8000,
        tryKeyboard: true,
      });
  });
}

/**
 * Sur un premier démarrage RouterOS 7, initialise le mot de passe admin via shell interactif.
 */
async function ensureChrAdminReady(port) {
  // Essai 1 : mot de passe lab déjà configuré
  for (let attempt = 0; attempt < 10; attempt++) {
    try {
      const conn = await connectSsh(port, 'admin+ct', CHR_ADMIN_PASS);
      return conn;
    } catch (err) {
      // Essai 2 : premier boot (mot de passe vide "")
      try {
        const firstConn = await connectSsh(port, 'admin+ct', '');
        await new Promise((resolve, reject) => {
          firstConn.shell({ term: 'dumb', cols: 200, rows: 40 }, (errShell, stream) => {
            if (errShell) return reject(errShell);
            let buf = '';
            let sentLicense = false;
            let sentNewPass = false;
            let sentRepeatPass = false;
            let finished = false;

            const done = () => {
              if (finished) return;
              finished = true;
              try { stream.end('/quit\r'); } catch (_) {}
              resolve();
            };

            const timer = setTimeout(done, 8000);
            stream.on('data', (d) => {
              buf += d.toString('utf8');
              if (!sentLicense && /software license\?/i.test(buf)) {
                sentLicense = true;
                stream.write('n\r');
              }
              if (!sentNewPass && /new password>/i.test(buf)) {
                sentNewPass = true;
                stream.write(`${CHR_ADMIN_PASS}\r`);
              }
              if (sentNewPass && !sentRepeatPass && /repeat new password>/i.test(buf)) {
                sentRepeatPass = true;
                stream.write(`${CHR_ADMIN_PASS}\r`);
              }
              if ((sentRepeatPass || !/new password>/i.test(buf)) && /\]\s*>\s*$/.test(buf)) {
                clearTimeout(timer);
                done();
              }
            });
            stream.on('close', () => {
              clearTimeout(timer);
              done();
            });
          });
        });
        firstConn.end();
        await sleep(500);
        return await connectSsh(port, 'admin+ct', CHR_ADMIN_PASS);
      } catch (_) {
        await sleep(1200);
      }
    }
  }
  throw new Error(`Impossible d'authentifier SSH sur le routeur CHR (127.0.0.1:${port}).`);
}

function sftpPutContent(conn, remoteName, content) {
  return new Promise((resolve, reject) => {
    conn.sftp((err, sftp) => {
      if (err) return reject(err);
      const ws = sftp.createWriteStream(remoteName);
      ws.once('error', reject);
      ws.once('close', () => resolve());
      ws.end(Buffer.from(content, 'utf8'));
    });
  });
}

function sshExec(conn, command, timeoutMs = 25000) {
  return new Promise((resolve, reject) => {
    conn.exec(command, (err, stream) => {
      if (err) return reject(err);
      let out = '';
      let errOut = '';
      let settled = false;
      const finish = () => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        resolve({ stdout: out, stderr: errOut });
      };
      const timer = setTimeout(() => {
        try { conn.end(); } catch (_) {}
        finish();
      }, timeoutMs);
      stream.on('data', (d) => { out += d.toString('utf8'); });
      stream.stderr.on('data', (d) => { errOut += d.toString('utf8'); });
      stream.once('close', finish);
    });
  });
}

/**
 * 7. Récupère le VRAI script `.rsc` depuis l'API Backend Nafa et l'exécute sur le MikroTik CHR
 */
async function onboardChrRouter(spec, site, adminToken) {
  console.log(`[Lab] Attente du démarrage SSH de ${spec.key} (${spec.siteNom})...`);
  await waitTcpOpen(spec.sshPort, 50000);
  const conn = await ensureChrAdminReady(spec.sshPort);

  try {
    // Récupération du script .rsc officiel via l'endpoint HTTP du backend
    const rscRes = await fetch(`${BACKEND_URL}/sites/${site.id}/script-onboarding?download=true`, {
      headers: { Authorization: `Bearer ${adminToken}` },
    });
    if (!rscRes.ok) {
      throw new Error(`Échec téléchargement .rsc pour ${site.nom}: HTTP ${rscRes.status}`);
    }
    const rscScript = await rscRes.text();
    fs.writeFileSync(path.join(STATE_DIR, `${spec.key}-onboarding.rsc`), rscScript, 'utf8');

    // Upload par SFTP sur le système de fichiers du MikroTik CHR
    await sftpPutContent(conn, 'nafa_onboarding.rsc', rscScript);

    // Résolution DNS locale sur le routeur : vpn.nafawifi.com -> 10.0.2.2 (passerelle hôte QEMU)
    // pour que le script .rsc de production s'exécute SANS AUCUNE MODIFICATION !
    const bootstrapCmd = [
      `/system identity set name="${spec.identity}"`,
      `/ip dns set allow-remote-requests=yes`,
      `:do { /ip dns static remove [find name="vpn.nafawifi.com"] } on-error={}`,
      `/ip dns static add name="vpn.nafawifi.com" address=10.0.2.2 comment="Nafa Lab Local WG Hub"`,
      `/import file-name=nafa_onboarding.rsc`,
      `:delay 1s`,
      `:do { /system script run nafa-checkin } on-error={}`,
    ].join('; ');

    console.log(`[Lab] Exécution de nafa_onboarding.rsc sur ${spec.identity} (${site.tunnelIp})...`);
    const { stdout, stderr } = await sshExec(conn, bootstrapCmd);
    if (stderr && stderr.trim()) {
      console.warn(`[Lab] STDERR ${spec.identity}:`, stderr.trim());
    }
    if (/failure:|syntax error|interrupted/i.test(stdout)) {
      console.warn(`[Lab] Sortie /import ${spec.identity}:\n${stdout}`);
    }
  } finally {
    conn.end();
  }
}

async function cmdUp() {
  ensureDirs();
  const { hub, envChanged } = ensureHubKeysAndEnv();
  await ensureBackendRunning(envChanged);

  const { admin, sitesByKey } = await ensureLabSitesInDatabase();
  await syncWireGuardHub(hub);

  const adminToken = jwt.sign(
    { userId: admin.id, id: admin.id, email: admin.email, role: admin.role },
    process.env.JWT_SECRET || 'secret',
    { expiresIn: '2h' },
  );

  // Vérifier que le backend actif sert bien la clé publique actuelle du hub WireGuard
  const probeSite = Object.values(sitesByKey)[0];
  const probeRes = await fetch(`${BACKEND_URL}/sites/${probeSite.id}/script-onboarding?download=true`, {
    headers: { Authorization: `Bearer ${adminToken}` },
  });
  const probeRsc = probeRes.ok ? await probeRes.text() : '';
  if (
    !probeRsc.includes(hub.publicKey) ||
    probeRsc.includes('login-by=cookie,http-chap,https,') ||
    probeRsc.includes('comment="Profil Portail Captif Nafa"') ||
    probeRsc.includes('comment="Acces permanent Staff et Famille') ||
    !probeRsc.includes('/system script remove [find name="nafa-checkin"]')
  ) {
    await ensureBackendRunning(true);
  }

  // Démarrer les 3 VMs MikroTik CHR en parallèle
  const vms = ROUTER_SPECS.map((spec) => ({
    spec,
    site: sitesByKey[spec.key],
    vm: startChrVm(spec),
  }));

  // Provisionner les 3 routeurs via SSH/SFTP
  for (const { spec, site } of vms) {
    await onboardChrRouter(spec, site, adminToken);
  }

  // Laisser 2 s au handshake WireGuard et au webhook nafa-checkin
  await sleep(2000);

  const summary = [];
  for (const { spec, site, vm } of vms) {
    const freshSite = await prisma.site.findUnique({ where: { id: site.id } });
    const ping = await pingRouter({
      host: freshSite.mikrotikHost,
      port: freshSite.mikrotikPort,
      user: freshSite.mikrotikUser,
      password: freshSite.mikrotikPassword,
    });
    summary.push({
      key: spec.key,
      pid: vm.pid,
      siteId: freshSite.id,
      siteNom: freshSite.nom,
      ownerEmail: spec.ownerEmail,
      statutDb: freshSite.statut,
      tunnelIp: freshSite.mikrotikHost,
      ssh: `ssh -p ${spec.sshPort} admin@127.0.0.1`,
      adminPassword: CHR_ADMIN_PASS,
      webfig: `http://127.0.0.1:${spec.webPort}`,
      apiOnline: ping.online,
      routerIdentity: ping.identity || null,
      routerosVersion: ping.version || freshSite.routerosVersion || null,
      boardName: ping.boardName || freshSite.routerBoard || null,
    });
  }

  fs.writeFileSync(LAB_STATE_FILE, JSON.stringify(summary, null, 2));
  console.log('\n================ ÉTAT DU LAB MULTI-MIKROTIK CHR ================');
  console.table(summary.map((s) => ({
    Routeur: s.key,
    Site: s.siteNom,
    Statut_DB: s.statutDb,
    Tunnel_WG: s.tunnelIp,
    API_8728: s.apiOnline ? `EN LIGNE (${s.routerIdentity})` : 'HORS LIGNE',
    RouterOS: s.routerosVersion || '-',
    WebFig: s.webfig,
  })));
}

async function cmdStatus() {
  ensureDirs();
  console.log('--- Interface WireGuard Centrale (wg-nafa-hub) ---');
  try {
    const wgOut = runWgContainerShell(`wg show ${WG_IFACE}`);
    console.log(wgOut.trim() || '(aucun pair)');
  } catch (_) {
    console.log(`Interface ${WG_IFACE} inactive.`);
  }

  if (!fs.existsSync(LAB_STATE_FILE)) {
    console.log('Aucun routeur lab enregistré. Lancez : ./lab/lab.sh up');
    return;
  }

  const saved = JSON.parse(fs.readFileSync(LAB_STATE_FILE, 'utf8'));
  const rows = [];
  for (const item of saved) {
    const spec = ROUTER_SPECS.find((s) => s.key === item.key);
    const pidFile = path.join(VMS_DIR, `${item.key}.pid`);
    const pid = fs.existsSync(pidFile) ? parseInt(fs.readFileSync(pidFile, 'utf8'), 10) : null;
    const vmRunning = isProcessAlive(pid);
    const site = await prisma.site.findUnique({ where: { id: item.siteId } });
    const ping = (vmRunning && site)
      ? await pingRouter({
          host: site.mikrotikHost,
          port: site.mikrotikPort,
          user: site.mikrotikUser,
          password: site.mikrotikPassword,
        })
      : { online: false };

    rows.push({
      Routeur: item.key,
      VM_KVM: vmRunning ? `ACTIF (PID ${pid})` : 'ARRÊTÉ',
      Site: site?.nom || item.siteNom,
      Statut_DB: site?.statut || '-',
      Tunnel_WG: site?.mikrotikHost || item.tunnelIp,
      API_8728: ping.online ? `OK (${ping.identity} v${ping.version})` : 'INJOIGNABLE',
      SSH: spec ? `127.0.0.1:${spec.sshPort}` : '-',
      WebFig: spec ? `http://127.0.0.1:${spec.webPort}` : '-',
    });
  }
  console.table(rows);
}

async function cmdSyncWg() {
  ensureDirs();
  const { hub } = ensureHubKeysAndEnv();
  await syncWireGuardHub(hub);
}

async function cmdDown(cleanDisks = false) {
  ensureDirs();
  for (const spec of ROUTER_SPECS) {
    const pidPath = path.join(VMS_DIR, `${spec.key}.pid`);
    if (fs.existsSync(pidPath)) {
      const pid = parseInt(fs.readFileSync(pidPath, 'utf8'), 10);
      if (isProcessAlive(pid)) {
        console.log(`[Lab] Arrêt de la VM ${spec.key} (PID ${pid})...`);
        try { process.kill(pid, 'SIGTERM'); } catch (_) {}
      }
      fs.rmSync(pidPath, { force: true });
    }
    if (cleanDisks) {
      const diskPath = path.join(VMS_DIR, `${spec.key}.qcow2`);
      if (fs.existsSync(diskPath)) {
        fs.rmSync(diskPath, { force: true });
        console.log(`[Lab] Disque réinitialisé : ${diskPath}`);
      }
    }
  }

  try {
    ensureWgDockerImage();
    runWgContainerShell(`ip link show ${WG_IFACE} >/dev/null 2>&1 && ip link del dev ${WG_IFACE} || true`);
    console.log(`[Lab] Interface WireGuard '${WG_IFACE}' supprimée proprement.`);
  } catch (_) {}
}

async function cmdDiag() {
  console.log('=== WG HUB ===');
  try {
    console.log(runWgContainerShell(`wg show ${WG_IFACE}; ip addr show dev ${WG_IFACE}`));
  } catch (e) {
    console.error('WG HUB err:', e.message);
  }
  console.log('=== CHR-1 ROUTEROS DIAGNOSTIC ===');
  const conn = await ensureChrAdminReady(ROUTER_SPECS[0].sshPort);
  try {
    const cmds = [
      '/import verbose=yes file-name=nafa_onboarding.rsc',
      '/interface wireguard print',
      '/interface wireguard peers print detail',
    ];
    for (const c of cmds) {
      console.log(`\n--- ${c} ---`);
      const r = await sshExec(conn, c);
      console.log(r.stdout || r.stderr || '(vide)');
    }
  } finally {
    conn.end();
  }
}

async function main() {
  const action = process.argv[2] || 'status';
  try {
    if (action === 'up') await cmdUp();
    else if (action === 'status') await cmdStatus();
    else if (action === 'diag') await cmdDiag();
    else if (action === 'sync-wg') await cmdSyncWg();
    else if (action === 'down') await cmdDown(process.argv.includes('--clean'));
    else {
      console.error(`Commande inconnue: ${action} (attendu: up | status | sync-wg | down [--clean])`);
      process.exitCode = 1;
    }
  } finally {
    await prisma.$disconnect().catch(() => {});
  }
}

main().catch((err) => {
  console.error('[Lab ERREUR]', err);
  process.exit(1);
});
