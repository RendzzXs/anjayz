#!/bin/bash

# ==============================================================================
# RenClouds v4.0 Auto-Installer (Free Storefront Rp 0 + Daily 5 Quota Reset 00:00 + Separate Admin URL + Auto SSL)
# Port Backend: 2003 | Reverse Proxy: Nginx + Certbot Auto SSL
# ==============================================================================

set -e

GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

clear
echo -e "${CYAN}================================================================${NC}"
echo -e "${CYAN}   RenClouds v4.0 — Free Hosting Storefront & Full Admin        ${NC}"
echo -e "${CYAN}================================================================${NC}"
echo ""

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}[ERROR] Jalankan script ini sebagai root! (sudo bash install-renclouds-v4.sh)${NC}"
  exit 1
fi

read -p "Masukkan Domain untuk RenClouds (contoh: rendzzclouds.my.id): " APP_DOMAIN
if [ -z "$APP_DOMAIN" ]; then
  echo -e "${RED}[ERROR] Domain tidak boleh kosong!${NC}"
  exit 1
fi

read -p "Masukkan Email untuk SSL Let's Encrypt (contoh: admin@${APP_DOMAIN}): " SSL_EMAIL
SSL_EMAIL=${SSL_EMAIL:-"admin@${APP_DOMAIN}"}

read -p "Buat Username Admin Awal [default: admin]: " INIT_ADMIN_USER
INIT_ADMIN_USER=${INIT_ADMIN_USER:-"admin"}

read -p "Buat Password Admin Awal [default: admin123]: " INIT_ADMIN_PASS
INIT_ADMIN_PASS=${INIT_ADMIN_PASS:-"admin123"}

APP_DIR="/opt/renclouds-manager"
APP_PORT=2003

echo -e "\n${YELLOW}[1/6] Mengupdate sistem & menginstall dependensi (Curl, Nginx, Certbot)...${NC}"
apt-get update -y
apt-get install -y curl git nginx certbot python3-certbot-nginx ufw

if ! command -v node &> /dev/null; then
  echo -e "${YELLOW}[2/6] Menginstall Node.js 20 LTS...${NC}"
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
else
  echo -e "${GREEN}[2/6] Node.js sudah terinstall: $(node -v)${NC}"
fi

echo -e "${YELLOW}[3/6] Membuat struktur proyek RenClouds di ${APP_DIR}...${NC}"
mkdir -p "${APP_DIR}/public"
mkdir -p "${APP_DIR}/data"

# Generate package.json
cat << 'EOF' > "${APP_DIR}/package.json"
{
  "name": "renclouds-storefront",
  "version": "4.0.0",
  "description": "RenClouds Free Pterodactyl Storefront (Rp 0) + Daily 00:00 Quota Reset + Separate Admin",
  "main": "server.js",
  "scripts": {
    "start": "node server.js"
  },
  "dependencies": {
    "axios": "^1.7.7",
    "bcryptjs": "^2.4.3",
    "express": "^4.21.1",
    "express-session": "^1.18.1"
  }
}
EOF

# Generate initial config.json
SESSION_SECRET=$(openssl rand -hex 24)
cat << EOF > "${APP_DIR}/data/config.json"
{
  "port": ${APP_PORT},
  "appDomain": "${APP_DOMAIN}",
  "siteName": "RenClouds",
  "tagline": "FREE CLOUD HOSTING & BOT DEPLOYER",
  "welcomeTitle": "Deploy Server Pterodactyl Gratis Rp 0 — Instan & Aktif 24/7",
  "welcomeMessage": "Klaim server game & bot Node.js/Python gratis setiap hari tanpa biaya sepeserpun. Kuota 5 server gratis per hari di-reset otomatis setiap pukul 00:00 WIB!",
  "adminUser": "${INIT_ADMIN_USER}",
  "adminPass": "${INIT_ADMIN_PASS}",
  "sessionSecret": "${SESSION_SECRET}",
  "maintenanceMode": false,
  "maintenanceMessage": "RenClouds sedang melakukan pemeliharaan sistem. Silakan kembali beberapa saat lagi.",
  "registrationOpen": true,
  "chatEnabled": true,
  "dailyGlobalQuota": 5,
  "maxServersPerUser": 1,
  "freePlan": {
    "name": "Starter Free Cloud",
    "price": "Rp 0 / Gratis",
    "cpu": 100,
    "memory": 1024,
    "disk": 2048,
    "databases": 1,
    "allocations": 1,
    "backups": 1
  },
  "panelDomain": "https://panel.domainkamu.com",
  "pltaKey": "ptla_XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
  "pltcKey": "ptlc_XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
  "defaultEggId": 15,
  "defaultNestId": 1,
  "defaultLocationId": 1,
  "defaultDockerImage": "ghcr.io/parkervcp/yolks:nodejs_18",
  "defaultStartup": "npm start",
  "faqs": [
    {
      "q": "Apakah server Pterodactyl di RenClouds benar-benar Rp 0 (Gratis)?",
      "a": "Ya! Semua paket Free Cloud di RenClouds gratis Rp 0 tanpa kartu kredit. Cukup daftar atau login akun untuk langsung klaim server."
    },
    {
      "q": "Kapan kuota harian 5 panel gratis di-reset?",
      "a": "Kuota global harian sebanyak 5 panel gratis akan di-reset otomatis tepat pukul 00:00 WIB setiap harinya."
    },
    {
      "q": "Bagaimana cara login ke Panel Pterodactyl setelah Create Server?",
      "a": "Setelah menekan tombol Create Server, sistem langsung menampilkan Username, Password Panel, dan tombol Link Login Pterodactyl di bawah form."
    },
    {
      "q": "Bot atau script apa saja yang bisa dijalankan?",
      "a": "Mendukung Bot WhatsApp, Bot Telegram, Discord.js, Node.js, dan berbagai script ringan 24/7."
    }
  ]
}
EOF

# Generate initial users.json, quota.json & chat.json
if [ ! -f "${APP_DIR}/data/users.json" ]; then
  echo "[]" > "${APP_DIR}/data/users.json"
fi

if [ ! -f "${APP_DIR}/data/quota.json" ]; then
  echo '{"date":"","used":0}' > "${APP_DIR}/data/quota.json"
fi

if [ ! -f "${APP_DIR}/data/chat.json" ]; then
  cat << 'EOF' > "${APP_DIR}/data/chat.json"
[
  {
    "id": 1,
    "username": "RenClouds Official",
    "role": "admin",
    "verified": true,
    "message": "Selamat datang di RenClouds! Klaim server Pterodactyl gratis Rp 0 setiap hari (kuota reset jam 00:00 WIB).",
    "timestamp": "2026-12-09T00:00:00.000Z"
  }
]
EOF
fi

# Generate server.js
cat << 'EOF' > "${APP_DIR}/server.js"
const express = require('express');
const session = require('express-session');
const axios = require('axios');
const bcrypt = require('bcryptjs');
const fs = require('fs');
const path = require('path');

const app = express();
const CONFIG_PATH = path.join(__dirname, 'data', 'config.json');
const USERS_PATH = path.join(__dirname, 'data', 'users.json');
const QUOTA_PATH = path.join(__dirname, 'data', 'quota.json');
const CHAT_PATH = path.join(__dirname, 'data', 'chat.json');

function getConfig() {
  return JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
}
function saveConfig(cfg) {
  fs.writeFileSync(CONFIG_PATH, JSON.stringify(cfg, null, 2), 'utf8');
}
function getLocalUsers() {
  if (!fs.existsSync(USERS_PATH)) return [];
  return JSON.parse(fs.readFileSync(USERS_PATH, 'utf8'));
}
function saveLocalUsers(users) {
  fs.writeFileSync(USERS_PATH, JSON.stringify(users, null, 2), 'utf8');
}
function getChats() {
  if (!fs.existsSync(CHAT_PATH)) return [];
  return JSON.parse(fs.readFileSync(CHAT_PATH, 'utf8'));
}
function saveChats(chats) {
  fs.writeFileSync(CHAT_PATH, JSON.stringify(chats.slice(-100), null, 2), 'utf8');
}

// Helper Tanggal WIB (Asia/Jakarta) untuk Reset Otomatis Jam 00:00
function getTodayWIB() {
  return new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Jakarta' }); // YYYY-MM-DD
}

function getDailyQuotaState() {
  const cfg = getConfig();
  const limit = Number(cfg.dailyGlobalQuota || 5);
  const today = getTodayWIB();
  let state = { date: today, used: 0 };

  if (fs.existsSync(QUOTA_PATH)) {
    try {
      state = JSON.parse(fs.readFileSync(QUOTA_PATH, 'utf8'));
    } catch (_) {}
  }

  // Otomatis reset ke 0 jika sudah berganti hari (lewat jam 00:00 WIB)
  if (state.date !== today) {
    state = { date: today, used: 0 };
    fs.writeFileSync(QUOTA_PATH, JSON.stringify(state, null, 2), 'utf8');
  }

  return {
    date: state.date,
    used: state.used,
    limit,
    remaining: Math.max(0, limit - state.used)
  };
}

function incrementDailyQuota() {
  const q = getDailyQuotaState();
  const nextState = { date: q.date, used: q.used + 1 };
  fs.writeFileSync(QUOTA_PATH, JSON.stringify(nextState, null, 2), 'utf8');
  return getDailyQuotaState();
}

function resetDailyQuotaManual() {
  const today = getTodayWIB();
  fs.writeFileSync(QUOTA_PATH, JSON.stringify({ date: today, used: 0 }, null, 2), 'utf8');
  return getDailyQuotaState();
}

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const initCfg = getConfig();
app.use(
  session({
    secret: initCfg.sessionSecret || 'renclouds-secret-2026',
    resave: false,
    saveUninitialized: false,
    cookie: { maxAge: 24 * 60 * 60 * 1000 }
  })
);

// Route terpisah khusus Admin Panel (/admin)
app.get('/admin', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'admin.html'));
});

app.use(express.static(path.join(__dirname, 'public')));

// Middlewares
function requireAdmin(req, res, next) {
  if (req.session && req.session.role === 'admin') return next();
  return res.status(401).json({ success: false, message: 'Akses khusus Admin RenClouds!' });
}

function requireUser(req, res, next) {
  const cfg = getConfig();
  if (cfg.maintenanceMode && req.session?.role !== 'admin') {
    return res.status(503).json({ success: false, maintenance: true, message: cfg.maintenanceMessage });
  }
  if (req.session && (req.session.role === 'user' || req.session.role === 'admin')) return next();
  return res.status(401).json({ success: false, message: 'Silakan daftar atau login terlebih dahulu untuk klaim server gratis!' });
}

function pteroAppClient() {
  const cfg = getConfig();
  const baseURL = cfg.panelDomain.replace(/\/+$/, '');
  return axios.create({
    baseURL: `${baseURL}/api/application`,
    headers: {
      Authorization: `Bearer ${cfg.pltaKey}`,
      Accept: 'application/json',
      'Content-Type': 'application/json'
    },
    timeout: 15000
  });
}

function pteroClientApi() {
  const cfg = getConfig();
  const baseURL = cfg.panelDomain.replace(/\/+$/, '');
  return axios.create({
    baseURL: `${baseURL}/api/client`,
    headers: {
      Authorization: `Bearer ${cfg.pltcKey}`,
      Accept: 'application/json',
      'Content-Type': 'application/json'
    },
    timeout: 15000
  });
}

// ==================== PUBLIC & STOREFRONT STATUS ====================
app.get('/api/status', (req, res) => {
  const cfg = getConfig();
  const quota = getDailyQuotaState();
  let userProfile = null;

  if (req.session && req.session.role === 'user') {
    const found = getLocalUsers().find(u => u.username === req.session.username);
    if (found) {
      userProfile = {
        username: found.username,
        email: found.email,
        panelPassword: found.panelPassword || '(Sesuai password daftar)',
        bio: found.bio || 'Member RenClouds',
        pteroUserId: found.pteroUserId
      };
    }
  } else if (req.session && req.session.role === 'admin') {
    userProfile = {
      username: cfg.adminUser,
      email: 'admin@renclouds.local',
      bio: 'Official Verified Admin',
      verified: true
    };
  }

  res.json({
    siteName: cfg.siteName || 'RenClouds',
    tagline: cfg.tagline || 'FREE CLOUD HOSTING & BOT DEPLOYER',
    welcomeTitle: cfg.welcomeTitle,
    welcomeMessage: cfg.welcomeMessage,
    maintenanceMode: cfg.maintenanceMode,
    maintenanceMessage: cfg.maintenanceMessage,
    registrationOpen: cfg.registrationOpen,
    chatEnabled: cfg.chatEnabled !== false,
    freePlan: cfg.freePlan,
    maxServersPerUser: cfg.maxServersPerUser,
    panelDomain: cfg.panelDomain,
    faqs: cfg.faqs || [],
    dailyQuota: quota,
    session: req.session && req.session.role ? {
      role: req.session.role,
      username: req.session.username,
      verified: req.session.role === 'admin',
      profile: userProfile
    } : null
  });
});

// ==================== USER REGISTER & LOGIN ====================
app.post('/api/register', async (req, res) => {
  const cfg = getConfig();
  if (cfg.maintenanceMode) return res.status(503).json({ success: false, message: cfg.maintenanceMessage });
  if (!cfg.registrationOpen) return res.status(403).json({ success: false, message: 'Pendaftaran member baru sedang ditutup.' });

  const { username, email, password } = req.body;
  if (!username || !email || !password || password.length < 6) {
    return res.status(400).json({ success: false, message: 'Lengkapi Username, Email & Password (minimal 6 karakter).' });
  }

  const cleanUser = username.trim().toLowerCase().replace(/[^a-z0-9_]/g, '');
  const cleanEmail = email.trim().toLowerCase();
  if (cleanUser.length < 3) return res.status(400).json({ success: false, message: 'Username minimal 3 karakter.' });

  const users = getLocalUsers();
  if (users.find(u => u.username === cleanUser || u.email === cleanEmail) || cleanUser === cfg.adminUser.toLowerCase()) {
    return res.status(400).json({ success: false, message: 'Username atau Email sudah terdaftar!' });
  }

  try {
    const appApi = pteroAppClient();
    let pteroUserId = null;

    const searchRes = await appApi.get(`/users?filter[email]=${encodeURIComponent(cleanEmail)}`);
    if (searchRes.data.data && searchRes.data.data.length > 0) {
      pteroUserId = searchRes.data.data[0].attributes.id;
    } else {
      const createPtero = await appApi.post('/users', {
        email: cleanEmail,
        username: cleanUser,
        first_name: cleanUser,
        last_name: 'RenClouds',
        password: password,
        root_admin: false
      });
      pteroUserId = createPtero.data.attributes.id;
    }

    const hash = await bcrypt.hash(password, 10);
    const newUser = {
      id: Date.now(),
      username: cleanUser,
      email: cleanEmail,
      panelPassword: password,
      bio: 'Member RenClouds',
      passwordHash: hash,
      pteroUserId,
      createdAt: new Date().toISOString()
    };
    users.push(newUser);
    saveLocalUsers(users);

    req.session.role = 'user';
    req.session.username = newUser.username;
    req.session.email = newUser.email;
    req.session.pteroUserId = newUser.pteroUserId;

    res.json({ success: true, message: 'Akun berhasil dibuat! Sekarang Anda bisa langsung Create Server Gratis Rp 0.' });
  } catch (err) {
    const detail = err.response?.data?.errors?.[0]?.detail || err.message;
    res.status(400).json({ success: false, message: 'Gagal membuat akun Panel: ' + detail });
  }
});

app.post('/api/login', async (req, res) => {
  const { username, password } = req.body;
  const cfg = getConfig();

  if (cfg.maintenanceMode) {
    return res.status(503).json({ success: false, message: cfg.maintenanceMessage });
  }

  const users = getLocalUsers();
  const found = users.find(u => u.username === username.trim().toLowerCase() || u.email === username.trim().toLowerCase());
  if (!found) return res.status(401).json({ success: false, message: 'Username/Email atau Password salah!' });

  const match = await bcrypt.compare(password, found.passwordHash);
  if (!match) return res.status(401).json({ success: false, message: 'Username/Email atau Password salah!' });

  req.session.role = 'user';
  req.session.username = found.username;
  req.session.email = found.email;
  req.session.pteroUserId = found.pteroUserId;

  return res.json({ success: true, message: 'Berhasil masuk! Silakan klaim server gratis Anda.' });
});

// Login Khusus Admin Terpisah
app.post('/api/admin/login', (req, res) => {
  const { username, password } = req.body;
  const cfg = getConfig();
  if (username === cfg.adminUser && password === cfg.adminPass) {
    req.session.role = 'admin';
    req.session.username = cfg.adminUser;
    return res.json({ success: true, message: 'Login Verified Admin berhasil!' });
  }
  return res.status(401).json({ success: false, message: 'Username atau Password Admin salah!' });
});

app.post('/api/logout', (req, res) => {
  req.session.destroy();
  res.json({ success: true });
});

// ==================== STOREFRONT CREATE FREE SERVER (Rp 0) ====================
app.post('/api/user/create-free-server', requireUser, async (req, res) => {
  try {
    const cfg = getConfig();
    const quota = getDailyQuotaState();

    // Cek Kuota Harian 5 Panel Gratis (Reset otomatis jam 00:00 WIB)
    if (quota.remaining <= 0) {
      return res.status(429).json({
        success: false,
        message: `Kuota harian ${quota.limit} panel gratis hari ini sudah habis! Akan di-reset otomatis pukul 00:00 WIB.`
      });
    }

    const { name } = req.body;
    if (!name || name.trim().length < 3) {
      return res.status(400).json({ success: false, message: 'Nama server minimal 3 karakter!' });
    }

    const appApi = pteroAppClient();
    const existingRes = await appApi.get('/servers?per_page=100');
    const myServers = (existingRes.data.data || []).filter(s => s.attributes.user === req.session.pteroUserId);

    if (myServers.length >= cfg.maxServersPerUser) {
      return res.status(403).json({
        success: false,
        message: `Akun Anda sudah memiliki ${myServers.length}/${cfg.maxServersPerUser} server aktif. Hapus server lama di tab My Server jika ingin membuat baru.`
      });
    }

    const plan = cfg.freePlan;
    const payload = {
      name: name.trim(),
      user: Number(req.session.pteroUserId),
      egg: Number(cfg.defaultEggId || 15),
      docker_image: cfg.defaultDockerImage || 'ghcr.io/parkervcp/yolks:nodejs_18',
      startup: cfg.defaultStartup || 'npm start',
      environment: { INST: 'npm', USER_UPLOAD: '0', AUTO_UPDATE: '0', CMD_RUN: 'npm start' },
      limits: { memory: Number(plan.memory), swap: 0, disk: Number(plan.disk), io: 500, cpu: Number(plan.cpu) },
      feature_limits: { databases: Number(plan.databases), allocations: Number(plan.allocations), backups: Number(plan.backups) },
      deploy: { locations: [Number(cfg.defaultLocationId || 1)], dedicated_ip: false, port_range: [] }
    };

    const created = await appApi.post('/servers', payload);
    const updatedQuota = incrementDailyQuota();

    const userRecord = getLocalUsers().find(u => u.username === req.session.username);

    res.json({
      success: true,
      message: 'Server Gratis Rp 0 Berhasil Dibuat!',
      server: created.data.attributes,
      credentials: {
        panelUrl: cfg.panelDomain,
        username: userRecord ? userRecord.username : req.session.username,
        email: userRecord ? userRecord.email : req.session.email,
        password: userRecord ? userRecord.panelPassword : '(Password akun Anda)'
      },
      dailyQuota: updatedQuota
    });
  } catch (err) {
    res.status(400).json({ success: false, message: 'Gagal membuat server: ' + (err.response?.data?.errors?.[0]?.detail || err.message) });
  }
});

app.get('/api/user/servers', requireUser, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    const response = await appApi.get('/servers?per_page=100');
    const myServers = (response.data.data || []).filter(s => s.attributes.user === req.session.pteroUserId);
    res.json({ success: true, servers: myServers });
  } catch (err) {
    res.status(500).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.delete('/api/user/servers/:id', requireUser, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    const srv = await appApi.get(`/servers/${req.params.id}`);
    if (srv.data.attributes.user !== req.session.pteroUserId) {
      return res.status(403).json({ success: false, message: 'Akses ditolak!' });
    }
    await appApi.delete(`/servers/${req.params.id}/force`);
    res.json({ success: true, message: 'Server berhasil dihapus.' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.post('/api/user/profile', requireUser, async (req, res) => {
  const { bio, newPassword } = req.body;
  const users = getLocalUsers();
  const idx = users.findIndex(u => u.username === req.session.username);
  if (idx === -1) return res.status(404).json({ success: false, message: 'User tidak ditemukan.' });

  if (bio !== undefined) users[idx].bio = bio.trim().slice(0, 120);
  if (newPassword && newPassword.trim().length >= 6) {
    users[idx].passwordHash = await bcrypt.hash(newPassword.trim(), 10);
    users[idx].panelPassword = newPassword.trim();
    try {
      const appApi = pteroAppClient();
      const uRes = await appApi.get(`/users/${users[idx].pteroUserId}`);
      const attr = uRes.data.attributes;
      await appApi.patch(`/users/${users[idx].pteroUserId}`, {
        email: attr.email,
        username: attr.username,
        first_name: attr.first_name,
        last_name: attr.last_name,
        password: newPassword.trim()
      });
    } catch (_) {}
  }

  saveLocalUsers(users);
  res.json({ success: true, message: 'Profil & Password Panel diperbarui!' });
});

app.post('/api/client/servers/:identifier/power', requireUser, async (req, res) => {
  try {
    const clientApi = pteroClientApi();
    await clientApi.post(`/servers/${req.params.identifier}/power`, { signal: req.body.signal });
    res.json({ success: true, message: `Sinyal ${req.body.signal.toUpperCase()} dikirim!` });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

// ==================== PUBLIC CHAT ====================
app.get('/api/chat', requireUser, (req, res) => {
  const cfg = getConfig();
  if (cfg.chatEnabled === false && req.session.role !== 'admin') {
    return res.json({ success: true, enabled: false, messages: [] });
  }
  res.json({ success: true, enabled: cfg.chatEnabled !== false, messages: getChats() });
});

app.post('/api/chat', requireUser, (req, res) => {
  const cfg = getConfig();
  if (cfg.chatEnabled === false && req.session.role !== 'admin') {
    return res.status(403).json({ success: false, message: 'Public chat dinonaktifkan sementara.' });
  }
  const { message } = req.body;
  if (!message || !message.trim()) return res.status(400).json({ success: false, message: 'Pesan kosong.' });

  const isAdmin = req.session.role === 'admin';
  const chats = getChats();
  const entry = {
    id: Date.now(),
    username: req.session.username,
    role: req.session.role,
    verified: isAdmin,
    message: message.trim().slice(0, 300),
    timestamp: new Date().toISOString()
  };
  chats.push(entry);
  saveChats(chats);
  res.json({ success: true, entry });
});

// ==================== FULL CONTROL ADMIN ROUTES ====================
app.get('/api/admin/status', (req, res) => {
  const cfg = getConfig();
  res.json({
    authenticated: req.session?.role === 'admin',
    username: req.session?.username || null,
    siteName: cfg.siteName || 'RenClouds'
  });
});

app.get('/api/admin/config', requireAdmin, (req, res) => {
  const cfg = getConfig();
  const safeCfg = { ...cfg };
  delete safeCfg.adminPass;
  delete safeCfg.sessionSecret;
  res.json({ success: true, config: safeCfg, dailyQuota: getDailyQuotaState() });
});

app.post('/api/admin/config', requireAdmin, (req, res) => {
  try {
    const cfg = getConfig();
    const b = req.body;

    if (b.siteName !== undefined) cfg.siteName = b.siteName.trim() || 'RenClouds';
    if (b.tagline !== undefined) cfg.tagline = b.tagline.trim();
    if (b.welcomeTitle !== undefined) cfg.welcomeTitle = b.welcomeTitle.trim();
    if (b.welcomeMessage !== undefined) cfg.welcomeMessage = b.welcomeMessage.trim();
    if (b.adminUser && b.adminUser.trim()) cfg.adminUser = b.adminUser.trim();
    if (b.adminPass && b.adminPass.trim()) cfg.adminPass = b.adminPass.trim();
    if (typeof b.maintenanceMode === 'boolean') cfg.maintenanceMode = b.maintenanceMode;
    if (b.maintenanceMessage !== undefined) cfg.maintenanceMessage = b.maintenanceMessage;
    if (typeof b.registrationOpen === 'boolean') cfg.registrationOpen = b.registrationOpen;
    if (typeof b.chatEnabled === 'boolean') cfg.chatEnabled = b.chatEnabled;
    if (b.dailyGlobalQuota !== undefined) cfg.dailyGlobalQuota = Number(b.dailyGlobalQuota);
    if (b.maxServersPerUser !== undefined) cfg.maxServersPerUser = Number(b.maxServersPerUser);

    if (b.freePlan) {
      cfg.freePlan = {
        name: b.freePlan.name || 'Starter Free Cloud',
        price: b.freePlan.price || 'Rp 0 / Gratis',
        cpu: Number(b.freePlan.cpu || 100),
        memory: Number(b.freePlan.memory || 1024),
        disk: Number(b.freePlan.disk || 2048),
        databases: Number(b.freePlan.databases || 1),
        allocations: Number(b.freePlan.allocations || 1),
        backups: Number(b.freePlan.backups || 1)
      };
    }

    if (b.panelDomain !== undefined) cfg.panelDomain = b.panelDomain.trim().replace(/\/+$/, '');
    if (b.pltaKey !== undefined) cfg.pltaKey = b.pltaKey.trim();
    if (b.pltcKey !== undefined) cfg.pltcKey = b.pltcKey.trim();
    if (b.defaultEggId) cfg.defaultEggId = Number(b.defaultEggId);
    if (b.defaultNestId) cfg.defaultNestId = Number(b.defaultNestId);
    if (b.defaultLocationId) cfg.defaultLocationId = Number(b.defaultLocationId);
    if (b.defaultDockerImage) cfg.defaultDockerImage = b.defaultDockerImage.trim();
    if (b.defaultStartup) cfg.defaultStartup = b.defaultStartup.trim();
    if (Array.isArray(b.faqs)) cfg.faqs = b.faqs;

    saveConfig(cfg);
    req.session.username = cfg.adminUser;
    res.json({ success: true, message: 'Semua konfigurasi RenClouds berhasil disimpan!' });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
});

app.post('/api/admin/quota/reset', requireAdmin, (req, res) => {
  const q = resetDailyQuotaManual();
  res.json({ success: true, message: 'Kuota harian berhasil di-reset ke 0!', dailyQuota: q });
});

app.get('/api/admin/overview', requireAdmin, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    const [usersRes, serversRes, nodesRes] = await Promise.all([
      appApi.get('/users?per_page=100'),
      appApi.get('/servers?per_page=100&include=user,node'),
      appApi.get('/nodes?per_page=100')
    ]);
    const servers = serversRes.data.data || [];
    let totalRam = 0, totalDisk = 0, totalCpu = 0;
    servers.forEach(s => {
      totalRam += s.attributes.limits.memory || 0;
      totalDisk += s.attributes.limits.disk || 0;
      totalCpu += s.attributes.limits.cpu || 0;
    });

    res.json({
      success: true,
      dailyQuota: getDailyQuotaState(),
      stats: {
        pteroUsers: usersRes.data.meta.pagination.total,
        webUsers: getLocalUsers().length,
        totalServers: serversRes.data.meta.pagination.total,
        totalNodes: nodesRes.data.meta.pagination.total,
        allocatedRamMB: totalRam,
        allocatedDiskMB: totalDisk,
        allocatedCpuPercent: totalCpu
      },
      nodes: nodesRes.data.data || [],
      servers,
      pteroUsersList: usersRes.data.data || []
    });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Gagal terhubung ke Pterodactyl: ' + (err.response?.data?.errors?.[0]?.detail || err.message) });
  }
});

app.post('/api/admin/servers', requireAdmin, async (req, res) => {
  try {
    const cfg = getConfig();
    const { name, user_id, cpu, memory, disk, egg_id, location_id } = req.body;
    const appApi = pteroAppClient();
    await appApi.post('/servers', {
      name,
      user: Number(user_id),
      egg: Number(egg_id || cfg.defaultEggId),
      docker_image: cfg.defaultDockerImage,
      startup: cfg.defaultStartup,
      environment: { INST: 'npm', USER_UPLOAD: '0', AUTO_UPDATE: '0', CMD_RUN: 'npm start' },
      limits: { memory: Number(memory), swap: 0, disk: Number(disk), io: 500, cpu: Number(cpu) },
      feature_limits: { databases: 1, allocations: 1, backups: 1 },
      deploy: { locations: [Number(location_id || cfg.defaultLocationId)], dedicated_ip: false, port_range: [] }
    });
    res.json({ success: true, message: 'Server berhasil dideploy oleh Admin!' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.patch('/api/admin/servers/:id/build', requireAdmin, async (req, res) => {
  try {
    const { allocation, memory, disk, cpu } = req.body;
    const appApi = pteroAppClient();
    await appApi.patch(`/servers/${req.params.id}/build`, {
      allocation: Number(allocation),
      memory: Number(memory),
      swap: 0,
      disk: Number(disk),
      io: 500,
      cpu: Number(cpu),
      feature_limits: { databases: 1, allocations: 1, backups: 1 }
    });
    res.json({ success: true, message: 'Limit CPU/RAM/Disk server diperbarui!' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.post('/api/admin/servers/:id/:action', requireAdmin, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    await appApi.post(`/servers/${req.params.id}/${req.params.action}`);
    res.json({ success: true, message: `Server berhasil di-${req.params.action}!` });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.delete('/api/admin/servers/:id', requireAdmin, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    await appApi.delete(`/servers/${req.params.id}/force`);
    res.json({ success: true, message: 'Server dihapus permanen!' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.delete('/api/admin/users/:id', requireAdmin, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    await appApi.delete(`/users/${req.params.id}`);
    res.json({ success: true, message: 'User Pterodactyl dihapus!' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.delete('/api/admin/chat/:id', requireAdmin, (req, res) => {
  const chats = getChats().filter(c => String(c.id) !== String(req.params.id));
  saveChats(chats);
  res.json({ success: true });
});

app.post('/api/admin/chat/clear', requireAdmin, (req, res) => {
  saveChats([]);
  res.json({ success: true, message: 'Chat dibersihkan!' });
});

app.listen(initCfg.port || 2003, '0.0.0.0', () => {
  console.log(`RenClouds v4.0 berjalan di port ${initCfg.port || 2003}`);
});
EOF

# Generate Public Storefront & User App (public/index.html)
cat << 'EOF' > "${APP_DIR}/public/index.html"
<!DOCTYPE html>
<html lang="id" class="dark scroll-smooth">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>RenClouds — Free Pterodactyl Hosting Rp 0</title>
  <script src="https://cdn.tailwindcss.com"></script>
  <script src="https://unpkg.com/lucide@latest"></script>
  <style>
    @import url('https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap');
    body { font-family: 'Plus Jakarta Sans', sans-serif; background-color: #050811; color: #f8fafc; overflow-x: hidden; }
    .glass { background: rgba(15, 23, 42, 0.8); backdrop-filter: blur(16px); border: 1px solid rgba(51, 65, 85, 0.55); }
    .glass-card { background: linear-gradient(145deg, rgba(30, 27, 75, 0.55), rgba(15, 23, 42, 0.9)); backdrop-filter: blur(16px); border: 1px solid rgba(99, 102, 241, 0.35); }
    input, select, textarea { font-size: 16px !important; }
    @media (min-width: 768px) { input, select, textarea { font-size: 13px !important; } }

    /* Web Animations */
    @keyframes floatSlow {
      0%, 100% { transform: translateY(0px); }
      50% { transform: translateY(-8px); }
    }
    @keyframes pulseGlow {
      0%, 100% { opacity: 0.45; transform: scale(1); }
      50% { opacity: 0.8; transform: scale(1.06); }
    }
    @keyframes fadeUp {
      from { opacity: 0; transform: translateY(16px); }
      to { opacity: 1; transform: translateY(0); }
    }
    .animate-float { animation: floatSlow 4s ease-in-out infinite; }
    .animate-glow { animation: pulseGlow 6s ease-in-out infinite; }
    .animate-fade-up { animation: fadeUp 0.55s ease-out forwards; }
  </style>
</head>
<body class="min-h-screen antialiased pb-24 lg:pb-12">

  <!-- Ambient Glow Background -->
  <div class="fixed inset-0 -z-10 overflow-hidden pointer-events-none">
    <div class="animate-glow absolute -top-24 left-1/2 -translate-x-1/2 w-[520px] h-[520px] rounded-full bg-indigo-600/20 blur-[120px]"></div>
    <div class="animate-glow absolute bottom-10 right-0 w-[360px] h-[360px] rounded-full bg-purple-600/15 blur-[110px]"></div>
  </div>

  <div id="toast-box" class="fixed top-4 left-4 right-4 sm:left-auto sm:right-5 sm:w-80 z-50 flex flex-col gap-2"></div>

  <!-- ================= TOP NAVBAR ================= -->
  <header class="sticky top-0 z-40 glass border-b border-slate-800/80">
    <div class="max-w-5xl mx-auto px-4 py-3.5 flex items-center justify-between">
      <a href="#" class="flex items-center gap-2.5">
        <div class="w-9 h-9 rounded-xl bg-gradient-to-br from-indigo-500 to-purple-600 flex items-center justify-center text-white shadow-lg shadow-indigo-500/25">
          <i data-lucide="cloud-lightning" class="w-5 h-5"></i>
        </div>
        <div>
          <span id="nav-brand" class="font-extrabold text-white text-base tracking-tight">RenClouds</span>
          <span class="block text-[10px] text-indigo-400 font-semibold -mt-0.5">FREE CLOUD HOSTING</span>
        </div>
      </a>

      <!-- Guest Buttons -->
      <div id="nav-guest-actions" class="flex items-center gap-2">
        <button onclick="openAuthModal('login')" class="px-3.5 py-2 rounded-xl bg-slate-900 border border-slate-700 text-xs font-bold text-gray-200 hover:text-white transition">
          Login
        </button>
        <button onclick="openAuthModal('register')" class="px-3.5 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-xs font-bold text-white shadow-lg shadow-indigo-600/25 transition">
          Daftar Gratis
        </button>
      </div>

      <!-- Logged-in User Info -->
      <div id="nav-user-actions" class="hidden flex items-center gap-2.5">
        <div class="text-right hidden sm:block">
          <div class="text-xs font-bold text-white" id="nav-username">User</div>
          <div class="text-[10px] text-emerald-400">● Member Aktif</div>
        </div>
        <button onclick="logout()" class="px-3 py-2 rounded-xl bg-rose-500/15 border border-rose-500/30 text-rose-400 text-xs font-bold flex items-center gap-1 hover:bg-rose-500/25">
          <i data-lucide="log-out" class="w-3.5 h-3.5"></i> Keluar
        </button>
      </div>
    </div>
  </header>

  <!-- Maintenance Banner -->
  <div id="maint-banner" class="hidden max-w-5xl mx-auto px-4 mt-4">
    <div class="p-4 rounded-2xl bg-amber-500/15 border border-amber-500/40 text-amber-200 text-xs flex items-start gap-3">
      <i data-lucide="alert-triangle" class="w-5 h-5 text-amber-400 shrink-0 mt-0.5"></i>
      <div>
        <div class="font-bold text-amber-300 text-sm">Mode Maintenance Sedang Aktif</div>
        <p id="maint-text" class="mt-0.5"></p>
      </div>
    </div>
  </div>

  <main class="max-w-5xl mx-auto px-4 pt-6 space-y-10">

    <!-- ================= 1. HERO WELCOME SECTION ================= -->
    <section class="text-center space-y-4 py-4 animate-fade-up">
      <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-indigo-500/15 border border-indigo-400/30 text-indigo-300 text-xs font-bold">
        <i data-lucide="sparkles" class="w-3.5 h-3.5 animate-pulse"></i>
        <span id="hero-tagline">FREE CLOUD HOSTING & BOT DEPLOYER</span>
      </div>

      <h1 id="hero-title" class="text-2xl sm:text-4xl font-extrabold text-white tracking-tight max-w-2xl mx-auto leading-tight">
        Deploy Server Pterodactyl Gratis Rp 0 — Instan & Aktif 24/7
      </h1>

      <p id="hero-msg" class="text-xs sm:text-sm text-gray-300 max-w-xl mx-auto leading-relaxed">
        Klaim server game & bot gratis setiap hari tanpa biaya sepeserpun. Kuota 5 server gratis per hari di-reset otomatis setiap pukul 00:00 WIB!
      </p>

      <!-- Live Daily Quota Pill & Countdown -->
      <div class="flex flex-wrap items-center justify-center gap-3 pt-2">
        <div class="glass px-4 py-2.5 rounded-2xl flex items-center gap-2.5 text-xs">
          <span class="w-2.5 h-2.5 rounded-full bg-emerald-400 animate-ping"></span>
          <span class="text-gray-300">Sisa Kuota Hari Ini:</span>
          <strong id="hero-quota-text" class="text-emerald-400 text-sm font-extrabold">5 / 5 Panel</strong>
        </div>
        <div class="glass px-4 py-2.5 rounded-2xl flex items-center gap-2 text-xs text-indigo-300">
          <i data-lucide="clock" class="w-4 h-4"></i>
          <span>Reset 00:00 WIB dalam: <strong id="reset-countdown" class="font-mono text-white">--:--:--</strong></span>
        </div>
      </div>
    </section>

    <!-- ================= 2. STOREFRONT PRODUCT CARD (HARGA RP 0 + CREATE + CREDENTIALS) ================= -->
    <section id="sec-storefront" class="animate-fade-up">
      <div class="max-w-lg mx-auto glass-card rounded-3xl p-6 sm:p-7 shadow-2xl relative overflow-hidden">
        
        <!-- Price Tag Badge -->
        <div class="flex items-center justify-between border-b border-indigo-400/20 pb-4">
          <div>
            <span class="px-2.5 py-1 rounded-lg bg-emerald-500/20 text-emerald-300 text-[10px] font-extrabold uppercase tracking-wider">INSTANT DEPLOY</span>
            <h2 id="plan-name" class="text-lg sm:text-xl font-extrabold text-white mt-1.5">Starter Free Cloud</h2>
          </div>
          <div class="text-right">
            <div id="plan-price" class="text-2xl sm:text-3xl font-extrabold text-emerald-400">Rp 0</div>
            <div class="text-[11px] text-gray-400 line-through">Rp 15.000/bln</div>
          </div>
        </div>

        <!-- Specs Grid -->
        <div class="grid grid-cols-3 gap-2.5 my-5">
          <div class="bg-slate-950/90 border border-slate-800 rounded-2xl p-3 text-center">
            <i data-lucide="cpu" class="w-4 h-4 text-amber-400 mx-auto mb-1"></i>
            <div class="text-[10px] text-gray-400">CPU Limit</div>
            <div id="plan-cpu" class="text-sm font-extrabold text-white">100%</div>
          </div>
          <div class="bg-slate-950/90 border border-slate-800 rounded-2xl p-3 text-center">
            <i data-lucide="memory-stick" class="w-4 h-4 text-indigo-400 mx-auto mb-1"></i>
            <div class="text-[10px] text-gray-400">RAM Memory</div>
            <div id="plan-ram" class="text-sm font-extrabold text-white">1024 MB</div>
          </div>
          <div class="bg-slate-950/90 border border-slate-800 rounded-2xl p-3 text-center">
            <i data-lucide="hard-drive" class="w-4 h-4 text-emerald-400 mx-auto mb-1"></i>
            <div class="text-[10px] text-gray-400">NVMe Disk</div>
            <div id="plan-disk" class="text-sm font-extrabold text-white">2048 MB</div>
          </div>
        </div>

        <!-- Form Input [ Nama Server ] + [ Create ] -->
        <form id="form-claim-server" class="space-y-3.5">
          <div>
            <label class="block text-xs font-semibold text-gray-300 mb-1.5">Nama Server Anda</label>
            <div class="relative">
              <i data-lucide="terminal" class="w-4 h-4 text-indigo-400 absolute left-3.5 top-3.5"></i>
              <input type="text" id="claim-srv-name" required placeholder="Masukkan nama server (contoh: Bot-RenClouds)" class="w-full bg-slate-950 border border-slate-700/80 rounded-2xl pl-10 pr-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
            </div>
          </div>

          <button type="submit" id="btn-claim-submit" class="w-full py-3.5 rounded-2xl bg-gradient-to-r from-indigo-600 to-purple-600 hover:from-indigo-500 hover:to-purple-500 font-extrabold text-sm text-white shadow-xl shadow-indigo-600/30 flex items-center justify-center gap-2 transition active:scale-[0.99]">
            <i data-lucide="rocket" class="w-4 h-4"></i>
            <span id="btn-claim-text">Create Server Gratis (Rp 0)</span>
          </button>
          <p id="guest-hint" class="text-center text-[11px] text-gray-400">
            * Wajib <button type="button" onclick="openAuthModal('register')" class="text-indigo-400 underline font-semibold">Daftar</button> atau <button type="button" onclick="openAuthModal('login')" class="text-indigo-400 underline font-semibold">Login</button> untuk mengklaim panel gratis.
          </p>
        </form>

        <!-- KOTAK HASIL DI BAWAH FORM: DATA USER, PASSWORD & LINK LOGIN PANEL -->
        <div id="panel-credentials-box" class="hidden mt-5 pt-5 border-t border-emerald-500/30 space-y-3 animate-fade-up">
          <div class="flex items-center gap-2 text-emerald-400 text-xs font-extrabold">
            <i data-lucide="check-circle-2" class="w-4 h-4"></i>
            <span>Data Akun & Link Login Panel Pterodactyl Anda:</span>
          </div>

          <div class="bg-slate-950 border border-slate-800 rounded-2xl p-4 space-y-2.5 text-xs">
            <div class="flex items-center justify-between gap-2">
              <span class="text-gray-400">Username / Email:</span>
              <div class="flex items-center gap-1.5">
                <code id="cred-user" class="text-indigo-300 font-bold">-</code>
                <button type="button" onclick="copyText('cred-user')" class="p-1 rounded bg-slate-800 text-gray-300 hover:text-white"><i data-lucide="copy" class="w-3 h-3"></i></button>
              </div>
            </div>
            <div class="flex items-center justify-between gap-2">
              <span class="text-gray-400">Password Panel:</span>
              <div class="flex items-center gap-1.5">
                <code id="cred-pass" class="text-amber-300 font-bold">-</code>
                <button type="button" onclick="copyText('cred-pass')" class="p-1 rounded bg-slate-800 text-gray-300 hover:text-white"><i data-lucide="copy" class="w-3 h-3"></i></button>
              </div>
            </div>
            <div class="pt-2 border-t border-slate-800/80">
              <a id="cred-login-link" href="#" target="_blank" class="w-full py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white font-bold text-xs flex items-center justify-center gap-1.5 transition">
                <i data-lucide="external-link" class="w-3.5 h-3.5"></i> Login ke Panel Pterodactyl Sekarang
              </a>
            </div>
          </div>
        </div>

      </div>
    </section>

    <!-- ================= 3. MEMBER WORKSPACE (MY SERVER, PUBLIC CHAT, PROFILE) ================= -->
    <section id="sec-member-area" class="hidden space-y-5">
      <div class="flex items-center justify-center gap-2 p-1.5 bg-slate-900/90 border border-slate-800 rounded-2xl max-w-md mx-auto">
        <button onclick="switchMemberTab('servers')" data-mtab="servers" class="m-tab flex-1 py-2 rounded-xl text-xs font-bold bg-indigo-600 text-white">My Server</button>
        <button onclick="switchMemberTab('chat')" data-mtab="chat" class="m-tab flex-1 py-2 rounded-xl text-xs font-bold text-gray-400">Public Chat</button>
        <button onclick="switchMemberTab('profile')" data-mtab="profile" class="m-tab flex-1 py-2 rounded-xl text-xs font-bold text-gray-400">Profile</button>
      </div>

      <!-- Tab: My Server -->
      <div id="mtab-servers" class="space-y-3">
        <div class="flex items-center justify-between">
          <h3 class="font-bold text-white text-sm flex items-center gap-2"><i data-lucide="server" class="w-4 h-4 text-indigo-400"></i> Server Aktif Saya</h3>
          <button onclick="loadUserServers()" class="px-3 py-1.5 rounded-xl bg-slate-900 border border-slate-800 text-xs text-gray-300 flex items-center gap-1"><i data-lucide="refresh-cw" class="w-3 h-3"></i> Refresh</button>
        </div>
        <div id="my-servers-grid" class="grid grid-cols-1 md:grid-cols-2 gap-4"></div>
      </div>

      <!-- Tab: Public Chat (Admin Verified Badge vs User Biasa) -->
      <div id="mtab-chat" class="hidden max-w-2xl mx-auto">
        <div class="glass rounded-3xl overflow-hidden flex flex-col h-[420px]">
          <div class="p-3.5 border-b border-slate-800 flex items-center justify-between bg-slate-900/70">
            <span class="font-bold text-white text-xs flex items-center gap-2"><i data-lucide="message-circle" class="w-4 h-4 text-indigo-400"></i> RenClouds Public Chat</span>
            <span class="text-[10px] text-emerald-400 font-bold">● Live Community</span>
          </div>
          <div id="public-chat-feed" class="flex-1 p-4 overflow-y-auto space-y-2.5"></div>
          <form id="form-public-chat" class="p-3 border-t border-slate-800 bg-slate-950 flex gap-2">
            <input type="text" id="chat-msg-input" required maxlength="300" placeholder="Kirim pesan ke publik..." class="flex-1 bg-slate-900 border border-slate-800 rounded-xl px-3.5 py-2 text-white focus:border-indigo-500 focus:outline-none" />
            <button type="submit" class="px-4 py-2 rounded-xl bg-indigo-600 text-white font-bold text-xs flex items-center gap-1"><i data-lucide="send" class="w-3.5 h-3.5"></i></button>
          </form>
        </div>
      </div>

      <!-- Tab: Profile -->
      <div id="mtab-profile" class="hidden max-w-lg mx-auto glass rounded-3xl p-5 space-y-4">
        <div class="flex items-center gap-3 border-b border-slate-800 pb-3">
          <div id="prof-init" class="w-11 h-11 rounded-2xl bg-indigo-600 flex items-center justify-center font-extrabold text-white text-lg">U</div>
          <div>
            <div class="font-bold text-white text-sm" id="prof-name">user</div>
            <div class="text-xs text-gray-400" id="prof-mail">email@domain.com</div>
          </div>
        </div>
        <form id="form-update-profile" class="space-y-3">
          <div>
            <label class="block text-xs text-gray-400 mb-1">Bio Singkat</label>
            <input type="text" id="prof-bio-input" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
          </div>
          <div>
            <label class="block text-xs text-gray-400 mb-1">Password Baru (Web & Panel Pterodactyl)</label>
            <input type="password" id="prof-pass-input" placeholder="Kosongkan jika tidak diganti" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
          </div>
          <button type="submit" class="w-full py-2.5 rounded-xl bg-indigo-600 font-bold text-xs text-white">Simpan Perubahan</button>
        </form>
      </div>
    </section>

    <!-- ================= 4. KEUNGGULAN & FAQ SECTION ================= -->
    <section class="space-y-6 pt-4">
      <div class="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <div class="glass rounded-3xl p-5 hover:-translate-y-1 transition duration-300">
          <div class="w-10 h-10 rounded-xl bg-emerald-500/15 text-emerald-400 flex items-center justify-center mb-3"><i data-lucide="badge-dollar-sign" class="w-5 h-5"></i></div>
          <h3 class="font-bold text-white text-sm">Gratis Rp 0 Setiap Hari</h3>
          <p class="text-xs text-gray-400 mt-1.5 leading-relaxed">Tidak perlu bayar. Tersedia 5 kuota panel gratis setiap hari untuk member terdaftar.</p>
        </div>
        <div class="glass rounded-3xl p-5 hover:-translate-y-1 transition duration-300">
          <div class="w-10 h-10 rounded-xl bg-indigo-500/15 text-indigo-400 flex items-center justify-center mb-3"><i data-lucide="zap" class="w-5 h-5"></i></div>
          <h3 class="font-bold text-white text-sm">Deploy Otomatis 3 Detik</h3>
          <p class="text-xs text-gray-400 mt-1.5 leading-relaxed">Akun Pterodactyl dan server langsung dibuat otomatis lengkap dengan detail login.</p>
        </div>
        <div class="glass rounded-3xl p-5 hover:-translate-y-1 transition duration-300">
          <div class="w-10 h-10 rounded-xl bg-purple-500/15 text-purple-400 flex items-center justify-center mb-3"><i data-lucide="refresh-ccw" class="w-5 h-5"></i></div>
          <h3 class="font-bold text-white text-sm">Reset Kuota Jam 00:00</h3>
          <p class="text-xs text-gray-400 mt-1.5 leading-relaxed">Kehabisan kuota hari ini? Sistem otomatis me-reset 5 kuota baru tepat pukul 00:00 WIB.</p>
        </div>
      </div>

      <!-- FAQ Accordion -->
      <div class="max-w-2xl mx-auto space-y-3">
        <h2 class="text-center font-extrabold text-white text-lg">Pertanyaan Umum (FAQ)</h2>
        <div id="faq-container" class="space-y-2.5"></div>
      </div>
    </section>

  </main>

  <!-- ================= AUTH MODAL (LOGIN / DAFTAR) ================= -->
  <div id="modal-auth" class="hidden fixed inset-0 z-50 bg-black/80 backdrop-blur-sm flex items-center justify-center p-4">
    <div class="glass w-full max-w-md rounded-3xl p-6 space-y-5 relative animate-fade-up">
      <button onclick="document.getElementById('modal-auth').classList.add('hidden')" class="absolute right-4 top-4 text-gray-400 hover:text-white"><i data-lucide="x" class="w-5 h-5"></i></button>

      <div class="text-center">
        <h3 class="font-extrabold text-white text-lg">Akses Member RenClouds</h3>
        <p class="text-xs text-gray-400 mt-1">Daftar atau login untuk klaim server Pterodactyl gratis Rp 0</p>
      </div>

      <div class="grid grid-cols-2 gap-1.5 p-1 bg-slate-950 rounded-2xl border border-slate-800">
        <button id="m-tab-login" onclick="switchAuthMode('login')" class="py-2 rounded-xl text-xs font-bold bg-indigo-600 text-white">Login</button>
        <button id="m-tab-register" onclick="switchAuthMode('register')" class="py-2 rounded-xl text-xs font-bold text-gray-400">Daftar Baru</button>
      </div>

      <form id="form-modal-login" class="space-y-3.5">
        <input type="text" id="in-login-user" required placeholder="Username atau Email" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <input type="password" id="in-login-pass" required placeholder="Password" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <button type="submit" class="w-full py-3 rounded-xl bg-indigo-600 hover:bg-indigo-500 font-bold text-sm text-white">Masuk Sekarang</button>
      </form>

      <form id="form-modal-register" class="hidden space-y-3.5">
        <input type="text" id="in-reg-user" required placeholder="Username Baru (huruf/angka)" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <input type="email" id="in-reg-email" required placeholder="Email Aktif" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <input type="password" id="in-reg-pass" required placeholder="Password (minimal 6 karakter)" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <button type="submit" class="w-full py-3 rounded-xl bg-emerald-600 hover:bg-emerald-500 font-bold text-sm text-white">Daftar & Klaim Gratis</button>
      </form>
    </div>
  </div>

  <script>
    let isLoggedIn = false;
    let appConfig = null;
    let chatTimer = null;

    function toast(msg, err = false) {
      const box = document.getElementById('toast-box');
      const el = document.createElement('div');
      el.className = `px-4 py-3 rounded-2xl border text-xs font-bold shadow-2xl ${err ? 'bg-rose-950/95 border-rose-500 text-rose-200' : 'bg-emerald-950/95 border-emerald-500 text-emerald-200'}`;
      el.innerText = msg;
      box.appendChild(el);
      setTimeout(() => el.remove(), 4000);
    }

    function escapeHtml(s) {
      return String(s).replace(/[&<>"']/g, m => ({ '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;' }[m]));
    }

    function copyText(id) {
      const txt = document.getElementById(id).innerText;
      navigator.clipboard.writeText(txt);
      toast('Disalin: ' + txt);
    }

    function openAuthModal(mode = 'login') {
      document.getElementById('modal-auth').classList.remove('hidden');
      switchAuthMode(mode);
    }

    function switchAuthMode(mode) {
      document.getElementById('form-modal-login').classList.toggle('hidden', mode !== 'login');
      document.getElementById('form-modal-register').classList.toggle('hidden', mode !== 'register');
      document.getElementById('m-tab-login').className = mode === 'login' ? 'py-2 rounded-xl text-xs font-bold bg-indigo-600 text-white' : 'py-2 rounded-xl text-xs font-bold text-gray-400';
      document.getElementById('m-tab-register').className = mode === 'register' ? 'py-2 rounded-xl text-xs font-bold bg-emerald-600 text-white' : 'py-2 rounded-xl text-xs font-bold text-gray-400';
    }

    // Countdown menuju 00:00 WIB
    function startMidnightCountdown() {
      setInterval(() => {
        const now = new Date();
        const wibString = now.toLocaleString('en-US', { timeZone: 'Asia/Jakarta' });
        const wibNow = new Date(wibString);
        const midnight = new Date(wibNow);
        midnight.setHours(24, 0, 0, 0);
        const diff = midnight - wibNow;

        const h = String(Math.floor(diff / 3600000)).padStart(2, '0');
        const m = String(Math.floor((diff % 3600000) / 60000)).padStart(2, '0');
        const s = String(Math.floor((diff % 60000) / 1000)).padStart(2, '0');
        document.getElementById('reset-countdown').innerText = `${h}:${m}:${s}`;
      }, 1000);
    }

    async function loadStorefront() {
      const res = await fetch('/api/status');
      const data = await res.json();
      appConfig = data;

      document.title = `${data.siteName} — Free Pterodactyl Hosting Rp 0`;
      document.getElementById('nav-brand').innerText = data.siteName;
      document.getElementById('hero-tagline').innerText = data.tagline;
      document.getElementById('hero-title').innerText = data.welcomeTitle;
      document.getElementById('hero-msg').innerText = data.welcomeMessage;

      document.getElementById('hero-quota-text').innerText = `${data.dailyQuota.remaining} / ${data.dailyQuota.limit} Panel`;
      document.getElementById('plan-name').innerText = data.freePlan.name;
      document.getElementById('plan-price').innerText = data.freePlan.price;
      document.getElementById('plan-cpu').innerText = `${data.freePlan.cpu}%`;
      document.getElementById('plan-ram').innerText = `${data.freePlan.memory} MB`;
      document.getElementById('plan-disk').innerText = `${data.freePlan.disk} MB`;

      if (data.maintenanceMode) {
        document.getElementById('maint-banner').classList.remove('hidden');
        document.getElementById('maint-text').innerText = data.maintenanceMessage;
      } else {
        document.getElementById('maint-banner').classList.add('hidden');
      }

      // Render FAQs
      document.getElementById('faq-container').innerHTML = (data.faqs || []).map((f, i) => `
        <details class="glass rounded-2xl p-4 group">
          <summary class="font-bold text-white text-xs sm:text-sm cursor-pointer list-none flex items-center justify-between">
            <span>${escapeHtml(f.q)}</span>
            <i data-lucide="chevron-down" class="w-4 h-4 text-indigo-400 group-open:rotate-180 transition"></i>
          </summary>
          <p class="text-xs text-gray-300 mt-2.5 pt-2.5 border-t border-slate-800 leading-relaxed">${escapeHtml(f.a)}</p>
        </details>
      `).join('');

      if (data.session && data.session.role === 'user') {
        isLoggedIn = true;
        document.getElementById('nav-guest-actions').classList.add('hidden');
        document.getElementById('nav-user-actions').classList.remove('hidden');
        document.getElementById('nav-username').innerText = data.session.username;
        document.getElementById('guest-hint').classList.add('hidden');
        document.getElementById('sec-member-area').classList.remove('hidden');

        // Isi kotak kredensial di bawah form agar user selalu bisa lihat data login panelnya
        if (data.session.profile) {
          document.getElementById('panel-credentials-box').classList.remove('hidden');
          document.getElementById('cred-user').innerText = `${data.session.profile.username} / ${data.session.profile.email}`;
          document.getElementById('cred-pass').innerText = data.session.profile.panelPassword;
          document.getElementById('cred-login-link').href = data.panelDomain;

          document.getElementById('prof-init').innerText = data.session.username.charAt(0).toUpperCase();
          document.getElementById('prof-name').innerText = data.session.username;
          document.getElementById('prof-mail').innerText = data.session.profile.email;
          document.getElementById('prof-bio-input').value = data.session.profile.bio || '';
        }

        loadUserServers();
        loadChat();
        if (chatTimer) clearInterval(chatTimer);
        chatTimer = setInterval(loadChat, 5000);
      } else {
        isLoggedIn = false;
        document.getElementById('nav-guest-actions').classList.remove('hidden');
        document.getElementById('nav-user-actions').classList.add('hidden');
        document.getElementById('guest-hint').classList.remove('hidden');
        document.getElementById('sec-member-area').classList.add('hidden');
        document.getElementById('panel-credentials-box').classList.add('hidden');
      }

      lucide.createIcons();
    }

    // Form Create Server Gratis
    document.getElementById('form-claim-server').addEventListener('submit', async (e) => {
      e.preventDefault();
      if (!isLoggedIn) {
        toast('Silakan Daftar atau Login terlebih dahulu untuk klaim server gratis!', true);
        return openAuthModal('register');
      }

      const btn = document.getElementById('btn-claim-submit');
      btn.disabled = true;
      document.getElementById('btn-claim-text').innerText = 'Sedang Membuat Server...';

      const res = await fetch('/api/user/create-free-server', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: document.getElementById('claim-srv-name').value })
      });
      const data = await res.json();

      btn.disabled = false;
      document.getElementById('btn-claim-text').innerText = 'Create Server Gratis (Rp 0)';

      if (data.success) {
        toast(data.message);
        document.getElementById('claim-srv-name').value = '';
        document.getElementById('hero-quota-text').innerText = `${data.dailyQuota.remaining} / ${data.dailyQuota.limit} Panel`;

        // Tampilkan Data User, Password & Link Login Panel di bawah form
        const box = document.getElementById('panel-credentials-box');
        box.classList.remove('hidden');
        document.getElementById('cred-user').innerText = `${data.credentials.username} / ${data.credentials.email}`;
        document.getElementById('cred-pass').innerText = data.credentials.password;
        document.getElementById('cred-login-link').href = data.credentials.panelUrl;
        loadUserServers();
      } else {
        toast(data.message, true);
      }
    });

    // Auth Modal Submits
    document.getElementById('form-modal-login').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: document.getElementById('in-login-user').value,
          password: document.getElementById('in-login-pass').value
        })
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('modal-auth').classList.add('hidden');
        loadStorefront();
      } else toast(data.message, true);
    });

    document.getElementById('form-modal-register').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/register', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: document.getElementById('in-reg-user').value,
          email: document.getElementById('in-reg-email').value,
          password: document.getElementById('in-reg-pass').value
        })
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('modal-auth').classList.add('hidden');
        loadStorefront();
      } else toast(data.message, true);
    });

    async function logout() {
      await fetch('/api/logout', { method: 'POST' });
      if (chatTimer) clearInterval(chatTimer);
      loadStorefront();
    }

    function switchMemberTab(tab) {
      ['servers', 'chat', 'profile'].forEach(t => document.getElementById(`mtab-${t}`).classList.add('hidden'));
      document.getElementById(`mtab-${tab}`).classList.remove('hidden');
      document.querySelectorAll('.m-tab').forEach(btn => {
        btn.className = btn.dataset.mtab === tab
          ? 'm-tab flex-1 py-2 rounded-xl text-xs font-bold bg-indigo-600 text-white'
          : 'm-tab flex-1 py-2 rounded-xl text-xs font-bold text-gray-400';
      });
      if (tab === 'chat') loadChat();
    }

    async function loadUserServers() {
      const res = await fetch('/api/user/servers');
      const data = await res.json();
      const grid = document.getElementById('my-servers-grid');
      if (!data.success) return;

      if (data.servers.length === 0) {
        grid.innerHTML = `<div class="glass rounded-2xl p-6 text-center text-xs text-gray-400 col-span-full">Belum ada server aktif. Isi nama server di atas lalu klik <strong>Create Server Gratis</strong>!</div>`;
        return;
      }

      grid.innerHTML = data.servers.map(s => {
        const a = s.attributes;
        return `
          <div class="glass rounded-2xl p-4 space-y-3">
            <div class="flex justify-between items-start">
              <div>
                <h4 class="font-bold text-white text-sm">${escapeHtml(a.name)}</h4>
                <div class="text-[11px] font-mono text-gray-500">ID: ${a.identifier}</div>
              </div>
              <span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-500/15 text-emerald-400">Active</span>
            </div>
            <div class="grid grid-cols-3 gap-2 bg-slate-950 p-2.5 rounded-xl text-center text-xs">
              <div><div class="text-[10px] text-gray-500">CPU</div><div class="font-bold text-amber-400">${a.limits.cpu}%</div></div>
              <div><div class="text-[10px] text-gray-500">RAM</div><div class="font-bold text-indigo-400">${a.limits.memory}MB</div></div>
              <div><div class="text-[10px] text-gray-500">DISK</div><div class="font-bold text-emerald-400">${a.limits.disk}MB</div></div>
            </div>
            <div class="flex items-center justify-between">
              <div class="flex gap-1.5">
                <button onclick="powerSrv('${a.identifier}', 'start')" class="px-2.5 py-1.5 rounded-lg bg-emerald-600/20 text-emerald-400 text-xs font-bold">Start</button>
                <button onclick="powerSrv('${a.identifier}', 'restart')" class="px-2.5 py-1.5 rounded-lg bg-amber-600/20 text-amber-400 text-xs font-bold">Restart</button>
                <button onclick="powerSrv('${a.identifier}', 'stop')" class="px-2.5 py-1.5 rounded-lg bg-rose-600/20 text-rose-400 text-xs font-bold">Stop</button>
              </div>
              <button onclick="delMySrv(${a.id})" class="p-2 rounded-lg bg-rose-500/15 text-rose-400"><i data-lucide="trash-2" class="w-4 h-4"></i></button>
            </div>
          </div>
        `;
      }).join('');
      lucide.createIcons();
    }

    async function powerSrv(identifier, signal) {
      const res = await fetch(`/api/client/servers/${identifier}/power`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ signal })
      });
      const data = await res.json();
      toast(data.message, !data.success);
    }

    async function delMySrv(id) {
      if (!confirm('Hapus server ini secara permanen?')) return;
      const res = await fetch(`/api/user/servers/${id}`, { method: 'DELETE' });
      const data = await res.json();
      toast(data.message, !data.success);
      loadUserServers();
    }

    async function loadChat() {
      const res = await fetch('/api/chat');
      const data = await res.json();
      const feed = document.getElementById('public-chat-feed');
      if (!feed) return;
      if (!data.enabled) {
        feed.innerHTML = '<div class="text-center text-xs text-gray-500 py-8">Public chat sedang dinonaktifkan Admin.</div>';
        return;
      }
      feed.innerHTML = (data.messages || []).map(m => `
        <div class="p-3 rounded-2xl ${m.verified ? 'bg-sky-950/35 border border-sky-500/35' : 'bg-slate-900/90 border border-slate-800'}">
          <div class="flex items-center justify-between mb-1">
            <div class="flex items-center gap-1.5">
              <span class="text-xs font-bold ${m.verified ? 'text-sky-300' : 'text-white'}">${escapeHtml(m.username)}</span>
              ${m.verified ? '<span class="inline-flex items-center gap-0.5 px-1.5 py-0.2 rounded-full bg-sky-500/20 text-sky-400 text-[10px] font-bold"><i data-lucide="badge-check" class="w-3 h-3"></i> Verified</span>' : ''}
            </div>
            <span class="text-[10px] text-gray-500">${new Date(m.timestamp).toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' })}</span>
          </div>
          <p class="text-xs text-gray-200 break-words">${escapeHtml(m.message)}</p>
        </div>
      `).join('');
      lucide.createIcons();
    }

    document.getElementById('form-public-chat').addEventListener('submit', async (e) => {
      e.preventDefault();
      const input = document.getElementById('chat-msg-input');
      const res = await fetch('/api/chat', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: input.value })
      });
      const data = await res.json();
      if (data.success) { input.value = ''; loadChat(); }
      else toast(data.message, true);
    });

    document.getElementById('form-update-profile').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/user/profile', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          bio: document.getElementById('prof-bio-input').value,
          newPassword: document.getElementById('prof-pass-input').value
        })
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('prof-pass-input').value = '';
        loadStorefront();
      } else toast(data.message, true);
    });

    startMidnightCountdown();
    loadStorefront();
  </script>
</body>
</html>
EOF

# Generate Separate Full-Control Admin Dashboard (public/admin.html)
cat << 'EOF' > "${APP_DIR}/public/admin.html"
<!DOCTYPE html>
<html lang="id" class="dark">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>RenClouds Admin Control Center</title>
  <script src="https://cdn.tailwindcss.com"></script>
  <script src="https://unpkg.com/lucide@latest"></script>
  <style>
    @import url('https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap');
    body { font-family: 'Plus Jakarta Sans', sans-serif; background-color: #050811; color: #f8fafc; }
    .glass { background: rgba(15, 23, 42, 0.85); backdrop-filter: blur(16px); border: 1px solid rgba(51, 65, 85, 0.55); }
    input, select, textarea { font-size: 16px !important; }
    @media (min-width: 768px) { input, select, textarea { font-size: 13px !important; } }
  </style>
</head>
<body class="min-h-screen antialiased pb-24">

  <div id="toast-box" class="fixed top-4 left-4 right-4 sm:left-auto sm:right-5 sm:w-80 z-50 flex flex-col gap-2"></div>

  <!-- ADMIN LOGIN SCREEN -->
  <div id="adm-login-view" class="min-h-screen flex items-center justify-center p-4">
    <div class="glass w-full max-w-sm rounded-3xl p-6 space-y-5 shadow-2xl">
      <div class="text-center">
        <div class="w-12 h-12 mx-auto rounded-2xl bg-sky-500/20 border border-sky-400/40 flex items-center justify-center text-sky-400 mb-3">
          <i data-lucide="shield-check" class="w-7 h-7"></i>
        </div>
        <h1 class="text-lg font-extrabold text-white">RenClouds Admin Panel</h1>
        <p class="text-xs text-gray-400 mt-1">Halaman kontrol khusus Administrator</p>
      </div>
      <form id="form-adm-login" class="space-y-3.5">
        <input type="text" id="adm-user" required placeholder="Username Admin" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <input type="password" id="adm-pass" required placeholder="Password Admin" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-4 py-3 text-white" />
        <button type="submit" class="w-full py-3 rounded-xl bg-sky-600 hover:bg-sky-500 font-bold text-sm text-white">Masuk Admin Control</button>
      </form>
      <div class="text-center">
        <a href="/" class="text-xs text-gray-400 hover:text-white">← Kembali ke Halaman Depan RenClouds</a>
      </div>
    </div>
  </div>

  <!-- ADMIN FULL CONTROL DASHBOARD -->
  <div id="adm-dash-view" class="hidden">
    <header class="sticky top-0 z-30 glass border-b border-slate-800 px-4 py-3.5 flex items-center justify-between">
      <div class="flex items-center gap-2.5">
        <div class="w-9 h-9 rounded-xl bg-sky-600 flex items-center justify-center text-white"><i data-lucide="shield-check" class="w-5 h-5"></i></div>
        <div>
          <div class="flex items-center gap-1.5">
            <span id="adm-name-badge" class="font-bold text-white text-sm">Admin</span>
            <span class="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded-full bg-sky-500/20 border border-sky-400/40 text-sky-400 text-[10px] font-bold">
              <i data-lucide="badge-check" class="w-3 h-3"></i> Verified
            </span>
          </div>
          <div id="adm-status-line" class="text-[11px] text-emerald-400">● Full Control Active</div>
        </div>
      </div>
      <div class="flex items-center gap-2">
        <a href="/" target="_blank" class="px-3 py-1.5 rounded-xl bg-slate-800 text-xs text-gray-200 font-semibold">Lihat Web</a>
        <button onclick="admLogout()" class="p-2 rounded-xl bg-rose-500/15 text-rose-400"><i data-lucide="log-out" class="w-4 h-4"></i></button>
      </div>
    </header>

    <main class="max-w-5xl mx-auto p-4 space-y-5">
      
      <!-- TAB 1: OVERVIEW & KUOTA HARIAN -->
      <section id="tab-overview" class="space-y-4">
        <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
          <div class="glass rounded-2xl p-4">
            <div class="text-xs text-gray-400">Kuota Gratis Hari Ini</div>
            <div id="st-quota" class="text-lg font-extrabold text-emerald-400 mt-1">-</div>
            <button onclick="resetQuotaNow()" class="mt-2 px-2.5 py-1 rounded-lg bg-emerald-600/20 text-emerald-300 text-[10px] font-bold">Reset Manual Sekarang</button>
          </div>
          <div class="glass rounded-2xl p-4">
            <div class="text-xs text-gray-400">Users (Ptero/Web)</div>
            <div id="st-users" class="text-xl font-extrabold text-white mt-1">-</div>
          </div>
          <div class="glass rounded-2xl p-4">
            <div class="text-xs text-gray-400">Total Servers</div>
            <div id="st-servers" class="text-xl font-extrabold text-indigo-400 mt-1">-</div>
          </div>
          <div class="glass rounded-2xl p-4">
            <div class="text-xs text-gray-400">CPU / RAM Terpakai</div>
            <div id="st-res" class="text-sm font-extrabold text-amber-400 mt-1">-</div>
          </div>
        </div>

        <div class="glass rounded-2xl overflow-hidden">
          <div class="p-4 border-b border-slate-800 font-bold text-white text-sm">Nodes Server Terhubung</div>
          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs">
              <thead class="bg-slate-950 text-gray-400"><tr><th class="p-3">Node</th><th class="p-3">FQDN</th><th class="p-3">RAM</th><th class="p-3">Disk</th></tr></thead>
              <tbody id="nodes-tbody" class="divide-y divide-slate-800"></tbody>
            </table>
          </div>
        </div>
      </section>

      <!-- TAB 2: SERVERS & CPU CONTROL -->
      <section id="tab-servers" class="hidden space-y-4">
        <div class="flex justify-between items-center">
          <h2 class="font-bold text-white text-base">Manajemen Semua Server & Limit CPU</h2>
          <button onclick="document.getElementById('modal-new-srv').classList.remove('hidden')" class="px-3.5 py-2 rounded-xl bg-indigo-600 text-xs font-bold text-white">+ Buat Server</button>
        </div>
        <div id="adm-srv-grid" class="grid grid-cols-1 md:grid-cols-2 gap-3"></div>
      </section>

      <!-- TAB 3: PUBLIC CHAT MODERATION -->
      <section id="tab-chat" class="hidden">
        <div class="glass rounded-3xl overflow-hidden flex flex-col h-[500px]">
          <div class="p-3.5 border-b border-slate-800 flex justify-between items-center bg-slate-900/70">
            <span class="font-bold text-white text-xs">Moderasi Public Chat (Verified Admin)</span>
            <button onclick="clearChat()" class="px-2.5 py-1 rounded-lg bg-rose-500/20 text-rose-400 text-[11px] font-bold">Hapus Semua Chat</button>
          </div>
          <div id="adm-chat-box" class="flex-1 p-4 overflow-y-auto space-y-2.5"></div>
          <form id="form-adm-send-chat" class="p-3 border-t border-slate-800 bg-slate-950 flex gap-2">
            <input type="text" id="adm-chat-txt" required placeholder="Kirim pesan Verified Admin..." class="flex-1 bg-slate-900 border border-slate-800 rounded-xl px-3.5 py-2 text-white" />
            <button type="submit" class="px-4 py-2 rounded-xl bg-sky-600 text-white font-bold text-xs">Kirim</button>
          </form>
        </div>
      </section>

      <!-- TAB 4: USERS -->
      <section id="tab-users" class="hidden space-y-3">
        <h2 class="font-bold text-white text-base">Daftar User Pterodactyl</h2>
        <div id="adm-usr-grid" class="grid grid-cols-1 md:grid-cols-2 gap-3"></div>
      </section>

      <!-- TAB 5: FULL SETTINGS (API, STOREFRONT, FAQ, MAINTENANCE, PASSWD) -->
      <section id="tab-settings" class="hidden">
        <form id="form-full-config" class="grid grid-cols-1 lg:grid-cols-2 gap-4">
          <div class="glass rounded-3xl p-5 space-y-3.5">
            <h3 class="font-bold text-white text-sm border-b border-slate-800 pb-2.5">Pengaturan Tampilan Depan & Kuota Harian</h3>
            <div><label class="text-xs text-gray-400">Nama Website</label><input type="text" id="c-sitename" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1" /></div>
            <div><label class="text-xs text-gray-400">Tagline Hero</label><input type="text" id="c-tagline" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1" /></div>
            <div><label class="text-xs text-gray-400">Judul Sambutan Utama</label><input type="text" id="c-wtitle" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1" /></div>
            <div><label class="text-xs text-gray-400">Deskripsi Sambutan</label><textarea id="c-wmsg" rows="2" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1"></textarea></div>

            <div class="grid grid-cols-2 gap-2">
              <div><label class="text-xs text-gray-400">Kuota Harian (Reset 00:00)</label><input type="number" id="c-daily-quota" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
              <div><label class="text-xs text-gray-400">Max Server / Akun</label><input type="number" id="c-max-srv" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
            </div>

            <div class="grid grid-cols-3 gap-2">
              <div><label class="text-[11px] text-gray-400">CPU (%)</label><input type="number" id="c-cpu" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
              <div><label class="text-[11px] text-gray-400">RAM (MB)</label><input type="number" id="c-ram" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
              <div><label class="text-[11px] text-gray-400">Disk (MB)</label><input type="number" id="c-disk" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
            </div>

            <label class="flex items-center justify-between p-3 rounded-xl bg-slate-950 border border-slate-800">
              <span class="text-xs font-bold text-amber-300">Maintenance Mode</span>
              <input type="checkbox" id="c-maint" class="w-5 h-5 accent-amber-500" />
            </label>
            <input type="text" id="c-maint-msg" placeholder="Pesan saat maintenance" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white" />

            <div class="grid grid-cols-2 gap-2">
              <label class="flex items-center justify-between p-2.5 rounded-xl bg-slate-950 border border-slate-800"><span class="text-xs">Registrasi</span><input type="checkbox" id="c-reg" /></label>
              <label class="flex items-center justify-between p-2.5 rounded-xl bg-slate-950 border border-slate-800"><span class="text-xs">Public Chat</span><input type="checkbox" id="c-chat" /></label>
            </div>
          </div>

          <div class="glass rounded-3xl p-5 space-y-3.5">
            <h3 class="font-bold text-white text-sm border-b border-slate-800 pb-2.5">API Pterodactyl (PLTA/PLTC) & Keamanan Admin</h3>
            <div><label class="text-xs text-gray-400">Domain Panel Pterodactyl</label><input type="url" id="c-domain" required class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1" /></div>
            <div><label class="text-xs text-gray-400">PLTA Key (Application API)</label><input type="text" id="c-plta" required class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 font-mono text-indigo-300 mt-1" /></div>
            <div><label class="text-xs text-gray-400">PLTC Key (Client API)</label><input type="text" id="c-pltc" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 font-mono text-emerald-300 mt-1" /></div>

            <div class="grid grid-cols-2 gap-2">
              <div><label class="text-xs text-gray-400">Default Egg ID</label><input type="number" id="c-egg" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
              <div><label class="text-xs text-gray-400">Default Location ID</label><input type="number" id="c-loc" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white mt-1" /></div>
            </div>

            <div><label class="text-xs text-gray-400">Username Admin</label><input type="text" id="c-auser" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1" /></div>
            <div><label class="text-xs text-gray-400">Password Admin Baru (Kosongkan jika tidak diubah)</label><input type="password" id="c-apass" placeholder="••••••••" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white mt-1" /></div>

            <button type="submit" class="w-full py-3 rounded-2xl bg-sky-600 hover:bg-sky-500 font-bold text-sm text-white shadow-lg">Simpan Semua Konfigurasi</button>
          </div>
        </form>
      </section>

    </main>

    <!-- Bottom Admin Bar -->
    <nav class="fixed bottom-0 left-0 right-0 z-40 glass border-t border-slate-800 px-2 py-2">
      <div class="max-w-xl mx-auto grid grid-cols-5 gap-1">
        <button onclick="switchTab('overview')" data-t="overview" class="t-btn flex flex-col items-center py-1 rounded-xl text-sky-400 bg-sky-500/15"><i data-lucide="layout-dashboard" class="w-4 h-4"></i><span class="text-[10px] font-bold mt-1">Overview</span></button>
        <button onclick="switchTab('servers')" data-t="servers" class="t-btn flex flex-col items-center py-1 rounded-xl text-gray-400"><i data-lucide="server" class="w-4 h-4"></i><span class="text-[10px] font-bold mt-1">Servers</span></button>
        <button onclick="switchTab('chat')" data-t="chat" class="t-btn flex flex-col items-center py-1 rounded-xl text-gray-400"><i data-lucide="message-circle" class="w-4 h-4"></i><span class="text-[10px] font-bold mt-1">Chat</span></button>
        <button onclick="switchTab('users')" data-t="users" class="t-btn flex flex-col items-center py-1 rounded-xl text-gray-400"><i data-lucide="users" class="w-4 h-4"></i><span class="text-[10px] font-bold mt-1">Users</span></button>
        <button onclick="switchTab('settings')" data-t="settings" class="t-btn flex flex-col items-center py-1 rounded-xl text-gray-400"><i data-lucide="settings" class="w-4 h-4"></i><span class="text-[10px] font-bold mt-1">Config</span></button>
      </div>
    </nav>
  </div>

  <!-- MODAL CREATE SERVER ADMIN -->
  <div id="modal-new-srv" class="hidden fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4">
    <div class="glass w-full max-w-md rounded-3xl p-6 space-y-4">
      <div class="flex justify-between items-center"><h3 class="font-bold text-white">Buat Server Custom</h3><button onclick="document.getElementById('modal-new-srv').classList.add('hidden')"><i data-lucide="x" class="w-5 h-5"></i></button></div>
      <form id="form-new-srv" class="space-y-3">
        <input type="text" name="name" required placeholder="Nama Server" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
        <select id="sel-user-id" name="user_id" required class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white"></select>
        <div class="grid grid-cols-3 gap-2">
          <input type="number" name="cpu" value="100" placeholder="CPU %" class="bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" />
          <input type="number" name="memory" value="1024" placeholder="RAM MB" class="bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" />
          <input type="number" name="disk" value="2048" placeholder="Disk MB" class="bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" />
        </div>
        <button type="submit" class="w-full py-3 rounded-xl bg-indigo-600 font-bold text-sm text-white">Deploy Server</button>
      </form>
    </div>
  </div>

  <script>
    function toast(msg, err = false) {
      const box = document.getElementById('toast-box');
      const el = document.createElement('div');
      el.className = `px-4 py-3 rounded-2xl border text-xs font-bold shadow-2xl ${err ? 'bg-rose-950/95 border-rose-500 text-rose-200' : 'bg-emerald-950/95 border-emerald-500 text-emerald-200'}`;
      el.innerText = msg;
      box.appendChild(el);
      setTimeout(() => el.remove(), 3500);
    }
    function escapeHtml(s) { return String(s).replace(/[&<>"']/g, m => ({ '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;' }[m])); }

    async function checkAdmin() {
      const res = await fetch('/api/admin/status');
      const data = await res.json();
      if (data.authenticated) {
        document.getElementById('adm-login-view').classList.add('hidden');
        document.getElementById('adm-dash-view').classList.remove('hidden');
        document.getElementById('adm-name-badge').innerText = data.username;
        loadAllAdminData();
      } else {
        document.getElementById('adm-login-view').classList.remove('hidden');
        document.getElementById('adm-dash-view').classList.add('hidden');
      }
      lucide.createIcons();
    }

    document.getElementById('form-adm-login').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/admin/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: document.getElementById('adm-user').value,
          password: document.getElementById('adm-pass').value
        })
      });
      const data = await res.json();
      if (data.success) { toast(data.message); checkAdmin(); }
      else toast(data.message, true);
    });

    async function admLogout() {
      await fetch('/api/logout', { method: 'POST' });
      checkAdmin();
    }

    function switchTab(t) {
      ['overview', 'servers', 'chat', 'users', 'settings'].forEach(x => document.getElementById(`tab-${x}`).classList.add('hidden'));
      document.getElementById(`tab-${t}`).classList.remove('hidden');
      document.querySelectorAll('.t-btn').forEach(b => {
        b.className = b.dataset.t === t ? 't-btn flex flex-col items-center py-1 rounded-xl text-sky-400 bg-sky-500/15' : 't-btn flex flex-col items-center py-1 rounded-xl text-gray-400';
      });
      if (t === 'chat') loadAdmChat();
    }

    async function loadAllAdminData() {
      const cRes = await fetch('/api/admin/config');
      const cData = await cRes.json();
      if (cData.success) {
        const c = cData.config;
        document.getElementById('c-sitename').value = c.siteName || 'RenClouds';
        document.getElementById('c-tagline').value = c.tagline || '';
        document.getElementById('c-wtitle').value = c.welcomeTitle || '';
        document.getElementById('c-wmsg').value = c.welcomeMessage || '';
        document.getElementById('c-daily-quota').value = c.dailyGlobalQuota || 5;
        document.getElementById('c-max-srv').value = c.maxServersPerUser || 1;
        document.getElementById('c-cpu').value = c.freePlan.cpu;
        document.getElementById('c-ram').value = c.freePlan.memory;
        document.getElementById('c-disk').value = c.freePlan.disk;
        document.getElementById('c-maint').checked = c.maintenanceMode;
        document.getElementById('c-maint-msg').value = c.maintenanceMessage;
        document.getElementById('c-reg').checked = c.registrationOpen;
        document.getElementById('c-chat').checked = c.chatEnabled !== false;
        document.getElementById('c-domain').value = c.panelDomain;
        document.getElementById('c-plta').value = c.pltaKey;
        document.getElementById('c-pltc').value = c.pltcKey;
        document.getElementById('c-egg').value = c.defaultEggId;
        document.getElementById('c-loc').value = c.defaultLocationId;
        document.getElementById('c-auser').value = c.adminUser;
      }

      const ovRes = await fetch('/api/admin/overview');
      const ov = await ovRes.json();
      if (!ov.success) return toast(ov.message, true);

      document.getElementById('st-quota').innerText = `${ov.dailyQuota.used} / ${ov.dailyQuota.limit} Terpakai`;
      document.getElementById('st-users').innerText = `${ov.stats.pteroUsers} / ${ov.stats.webUsers}`;
      document.getElementById('st-servers').innerText = ov.stats.totalServers;
      document.getElementById('st-res').innerText = `${ov.stats.allocatedCpuPercent}% CPU • ${(ov.stats.allocatedRamMB/1024).toFixed(1)}GB RAM`;

      document.getElementById('nodes-tbody').innerHTML = ov.nodes.map(n => `
        <tr><td class="p-3 font-bold text-white">${escapeHtml(n.attributes.name)}</td><td class="p-3 font-mono text-indigo-300">${escapeHtml(n.attributes.fqdn)}</td><td class="p-3">${n.attributes.memory}MB</td><td class="p-3">${n.attributes.disk}MB</td></tr>
      `).join('');

      document.getElementById('adm-srv-grid').innerHTML = ov.servers.map(s => {
        const a = s.attributes;
        return `
          <div class="glass rounded-2xl p-4 space-y-2.5">
            <div class="flex justify-between">
              <div><div class="font-bold text-white text-sm">${escapeHtml(a.name)}</div><div class="text-[11px] text-gray-400">ID: ${a.identifier}</div></div>
              <span class="px-2 py-0.5 rounded-full text-[10px] font-bold ${a.suspended ? 'bg-rose-500/20 text-rose-400' : 'bg-emerald-500/20 text-emerald-400'}">${a.suspended ? 'Suspended' : 'Active'}</span>
            </div>
            <div class="flex justify-between text-xs bg-slate-950 p-2.5 rounded-xl">
              <span class="text-amber-400 font-bold">CPU: ${a.limits.cpu}%</span>
              <span class="text-indigo-300">RAM: ${a.limits.memory}MB</span>
              <span class="text-emerald-300">Disk: ${a.limits.disk}MB</span>
            </div>
            <div class="flex justify-end gap-2">
              <button onclick="toggleSus(${a.id}, ${a.suspended})" class="px-3 py-1.5 rounded-lg bg-amber-500/15 text-amber-300 text-xs font-bold">${a.suspended ? 'Unsuspend' : 'Suspend'}</button>
              <button onclick="delSrv(${a.id})" class="px-3 py-1.5 rounded-lg bg-rose-500/15 text-rose-400 text-xs font-bold">Hapus</button>
            </div>
          </div>
        `;
      }).join('');

      document.getElementById('adm-usr-grid').innerHTML = ov.pteroUsersList.map(u => {
        const a = u.attributes;
        return `
          <div class="glass rounded-2xl p-4 flex justify-between items-center">
            <div><div class="font-bold text-white text-sm">${escapeHtml(a.username)}</div><div class="text-xs text-gray-400">${escapeHtml(a.email)}</div></div>
            <button onclick="delUsr(${a.id})" class="p-2 rounded-lg bg-rose-500/15 text-rose-400"><i data-lucide="trash-2" class="w-4 h-4"></i></button>
          </div>
        `;
      }).join('');

      document.getElementById('sel-user-id').innerHTML = ov.pteroUsersList.map(u => `<option value="${u.attributes.id}">${escapeHtml(u.attributes.username)}</option>`).join('');
      lucide.createIcons();
    }

    async function resetQuotaNow() {
      const res = await fetch('/api/admin/quota/reset', { method: 'POST' });
      const data = await res.json();
      toast(data.message);
      loadAllAdminData();
    }

    document.getElementById('form-full-config').addEventListener('submit', async (e) => {
      e.preventDefault();
      const payload = {
        siteName: document.getElementById('c-sitename').value,
        tagline: document.getElementById('c-tagline').value,
        welcomeTitle: document.getElementById('c-wtitle').value,
        welcomeMessage: document.getElementById('c-wmsg').value,
        dailyGlobalQuota: document.getElementById('c-daily-quota').value,
        maxServersPerUser: document.getElementById('c-max-srv').value,
        freePlan: {
          cpu: document.getElementById('c-cpu').value,
          memory: document.getElementById('c-ram').value,
          disk: document.getElementById('c-disk').value
        },
        maintenanceMode: document.getElementById('c-maint').checked,
        maintenanceMessage: document.getElementById('c-maint-msg').value,
        registrationOpen: document.getElementById('c-reg').checked,
        chatEnabled: document.getElementById('c-chat').checked,
        panelDomain: document.getElementById('c-domain').value,
        pltaKey: document.getElementById('c-plta').value,
        pltcKey: document.getElementById('c-pltc').value,
        defaultEggId: document.getElementById('c-egg').value,
        defaultLocationId: document.getElementById('c-loc').value,
        adminUser: document.getElementById('c-auser').value,
        adminPass: document.getElementById('c-apass').value
      };
      const res = await fetch('/api/admin/config', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      });
      const data = await res.json();
      toast(data.message, !data.success);
      document.getElementById('c-apass').value = '';
      loadAllAdminData();
    });

    document.getElementById('form-new-srv').addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      const res = await fetch('/api/admin/servers', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.fromEntries(fd.entries()))
      });
      const data = await res.json();
      toast(data.message, !data.success);
      if (data.success) { document.getElementById('modal-new-srv').classList.add('hidden'); loadAllAdminData(); }
    });

    async function toggleSus(id, sus) {
      const res = await fetch(`/api/admin/servers/${id}/${sus ? 'unsuspend' : 'suspend'}`, { method: 'POST' });
      const data = await res.json();
      toast(data.message);
      loadAllAdminData();
    }
    async function delSrv(id) {
      if (!confirm('Hapus permanen server ini?')) return;
      const res = await fetch(`/api/admin/servers/${id}`, { method: 'DELETE' });
      const data = await res.json();
      toast(data.message);
      loadAllAdminData();
    }
    async function delUsr(id) {
      if (!confirm('Hapus permanen user ini?')) return;
      const res = await fetch(`/api/admin/users/${id}`, { method: 'DELETE' });
      const data = await res.json();
      toast(data.message);
      loadAllAdminData();
    }

    async function loadAdmChat() {
      const res = await fetch('/api/chat');
      const data = await res.json();
      document.getElementById('adm-chat-box').innerHTML = (data.messages || []).map(m => `
        <div class="p-3 rounded-2xl ${m.verified ? 'bg-sky-950/35 border border-sky-500/35' : 'bg-slate-900 border border-slate-800'} flex justify-between items-start gap-2">
          <div>
            <div class="flex items-center gap-1.5">
              <span class="text-xs font-bold text-white">${escapeHtml(m.username)}</span>
              ${m.verified ? '<span class="px-1.5 py-0.2 rounded-full bg-sky-500/20 text-sky-400 text-[10px] font-bold">Verified</span>' : ''}
            </div>
            <p class="text-xs text-gray-300 mt-1">${escapeHtml(m.message)}</p>
          </div>
          <button onclick="delMsg(${m.id})" class="text-rose-400 text-xs">Hapus</button>
        </div>
      `).join('');
    }

    document.getElementById('form-adm-send-chat').addEventListener('submit', async (e) => {
      e.preventDefault();
      const inp = document.getElementById('adm-chat-txt');
      const res = await fetch('/api/chat', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: inp.value })
      });
      if ((await res.json()).success) { inp.value = ''; loadAdmChat(); }
    });

    async function delMsg(id) {
      await fetch(`/api/admin/chat/${id}`, { method: 'DELETE' });
      loadAdmChat();
    }
    async function clearChat() {
      if (!confirm('Bersihkan semua chat?')) return;
      await fetch('/api/admin/chat/clear', { method: 'POST' });
      loadAdmChat();
    }

    checkAdmin();
  </script>
</body>
</html>
EOF

echo -e "${YELLOW}[4/6] Menginstall dependensi NPM...${NC}"
cd "${APP_DIR}"
npm install --production

echo -e "${YELLOW}[5/6] Membuat Systemd Service agar berjalan otomatis 24/7...${NC}"
cat << EOF > /etc/systemd/system/renclouds.service
[Unit]
Description=RenClouds v4.0 Free Storefront & Admin Panel
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=${APP_DIR}
ExecStart=/usr/bin/node ${APP_DIR}/server.js
Restart=always
RestartSec=5
Environment=NODE_ENV=production

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable renclouds
systemctl restart renclouds

echo -e "${YELLOW}[6/6] Mengkonfigurasi Nginx Reverse Proxy & Auto SSL HTTPS (${APP_DOMAIN})...${NC}"
ufw allow 'Nginx Full' >/dev/null 2>&1 || true
ufw allow ${APP_PORT}/tcp >/dev/null 2>&1 || true

cat << EOF > /etc/nginx/sites-available/renclouds
server {
    listen 80;
    server_name ${APP_DOMAIN};

    location / {
        proxy_pass http://127.0.0.1:${APP_PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_cache_bypass \$http_upgrade;
    }
}
EOF

ln -sf /etc/nginx/sites-available/renclouds /etc/nginx/sites-enabled/renclouds
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx

echo -e "${CYAN}Meminta sertifikat SSL HTTPS dari Let's Encrypt...${NC}"
certbot --nginx -d "${APP_DOMAIN}" --non-interactive --agree-tos -m "${SSL_EMAIL}" --redirect || {
  echo -e "${RED}[PERINGATAN] Auto SSL gagal! Pastikan DNS A Record ${APP_DOMAIN} sudah mengarah ke IP VPS ini.${NC}"
  echo -e "${YELLOW}Jalankan manual: certbot --nginx -d ${APP_DOMAIN}${NC}"
}

echo ""
echo -e "${GREEN}================================================================${NC}"
echo -e "${GREEN}   INSTALASI RENCLOUDS v4.0 SELESAI!                            ${NC}"
echo -e "${GREEN}================================================================${NC}"
echo -e " Halaman Utama (Storefront) : ${CYAN}https://${APP_DOMAIN}${NC}"
echo -e " Dashboard Admin Terpisah   : ${CYAN}https://${APP_DOMAIN}/admin${NC}"
echo -e " Username Admin             : ${YELLOW}${INIT_ADMIN_USER}${NC}"
echo -e " Password Admin             : ${YELLOW}${INIT_ADMIN_PASS}${NC}"
echo -e "${GREEN}================================================================${NC}"
