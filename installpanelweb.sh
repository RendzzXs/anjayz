#!/bin/bash

# ==============================================================================
# PteroCloud v3.0 Auto-Installer (Mobile-First Dark UI + Welcome + Public Chat + Verified Admin + Auto SSL)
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
echo -e "${CYAN}   PteroCloud v3.0 — Mobile-First Panel + Public Chat + SSL     ${NC}"
echo -e "${CYAN}================================================================${NC}"
echo ""

if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}[ERROR] Jalankan script ini sebagai root! (sudo bash install-pterocloud-v3.sh)${NC}"
  exit 1
fi

read -p "Masukkan Domain untuk Dashboard ini (contoh: panelgratis.domainkamu.com): " APP_DOMAIN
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

APP_DIR="/opt/pterocloud-manager"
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

echo -e "${YELLOW}[3/6] Membuat struktur proyek di ${APP_DIR}...${NC}"
mkdir -p "${APP_DIR}/public"
mkdir -p "${APP_DIR}/data"

# Generate package.json
cat << 'EOF' > "${APP_DIR}/package.json"
{
  "name": "pterocloud-manager",
  "version": "3.0.0",
  "description": "Pterodactyl Free Deploy, Public Chat, Profile & Full Admin Mobile-First System",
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
  "siteName": "PteroCloud",
  "welcomeTitle": "Selamat Datang di PteroCloud!",
  "welcomeMessage": "Platform deploy server game & bot gratis 24/7 dengan performa tinggi, kontrol penuh, dan komunitas aktif.",
  "adminUser": "${INIT_ADMIN_USER}",
  "adminPass": "${INIT_ADMIN_PASS}",
  "sessionSecret": "${SESSION_SECRET}",
  "maintenanceMode": false,
  "maintenanceMessage": "Sistem sedang dalam pemeliharaan rutin. Silakan kembali beberapa saat lagi.",
  "registrationOpen": true,
  "chatEnabled": true,
  "maxServersPerUser": 1,
  "freePlan": {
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
  "defaultStartup": "npm start"
}
EOF

# Generate initial users.json & chat.json
if [ ! -f "${APP_DIR}/data/users.json" ]; then
  echo "[]" > "${APP_DIR}/data/users.json"
fi

if [ ! -f "${APP_DIR}/data/chat.json" ]; then
  cat << 'EOF' > "${APP_DIR}/data/chat.json"
[
  {
    "id": 1,
    "username": "System",
    "role": "admin",
    "verified": true,
    "message": "Selamat datang di Public Chat! Gunakan bahasa yang sopan dan saling membantu sesama member.",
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

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const initCfg = getConfig();
app.use(
  session({
    secret: initCfg.sessionSecret || 'pterocloud-secret-2026',
    resave: false,
    saveUninitialized: false,
    cookie: { maxAge: 24 * 60 * 60 * 1000 }
  })
);

app.use(express.static(path.join(__dirname, 'public')));

// Middlewares
function requireAdmin(req, res, next) {
  if (req.session && req.session.role === 'admin') return next();
  return res.status(401).json({ success: false, message: 'Akses khusus Admin!' });
}

function requireAuth(req, res, next) {
  const cfg = getConfig();
  if (cfg.maintenanceMode && req.session?.role !== 'admin') {
    return res.status(503).json({ success: false, maintenance: true, message: cfg.maintenanceMessage });
  }
  if (req.session && (req.session.role === 'user' || req.session.role === 'admin')) return next();
  return res.status(401).json({ success: false, message: 'Silakan login terlebih dahulu.' });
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

// ==================== PUBLIC & AUTH ROUTES ====================
app.get('/api/status', (req, res) => {
  const cfg = getConfig();
  let userProfile = null;
  if (req.session && req.session.role === 'user') {
    const found = getLocalUsers().find(u => u.username === req.session.username);
    if (found) {
      userProfile = {
        username: found.username,
        email: found.email,
        bio: found.bio || 'Member aktif PteroCloud',
        pteroUserId: found.pteroUserId,
        createdAt: found.createdAt
      };
    }
  } else if (req.session && req.session.role === 'admin') {
    userProfile = {
      username: cfg.adminUser,
      email: 'admin@system.local',
      bio: 'Official System Administrator',
      verified: true
    };
  }

  res.json({
    siteName: cfg.siteName || 'PteroCloud',
    welcomeTitle: cfg.welcomeTitle || 'Selamat Datang di PteroCloud!',
    welcomeMessage: cfg.welcomeMessage || 'Buat server gratis Anda sekarang dengan mudah dan cepat.',
    maintenanceMode: cfg.maintenanceMode,
    maintenanceMessage: cfg.maintenanceMessage,
    registrationOpen: cfg.registrationOpen,
    chatEnabled: cfg.chatEnabled !== false,
    freePlan: cfg.freePlan,
    maxServersPerUser: cfg.maxServersPerUser,
    panelDomain: cfg.panelDomain,
    session: req.session && req.session.role ? {
      role: req.session.role,
      username: req.session.username,
      verified: req.session.role === 'admin',
      profile: userProfile
    } : null
  });
});

// Register User
app.post('/api/register', async (req, res) => {
  const cfg = getConfig();
  if (cfg.maintenanceMode) return res.status(503).json({ success: false, message: cfg.maintenanceMessage });
  if (!cfg.registrationOpen) return res.status(403).json({ success: false, message: 'Pendaftaran user baru sedang ditutup.' });

  const { username, email, password } = req.body;
  if (!username || !email || !password || password.length < 6) {
    return res.status(400).json({ success: false, message: 'Lengkapi semua data (Password minimal 6 karakter).' });
  }

  const cleanUser = username.trim().toLowerCase().replace(/[^a-z0-9_]/g, '');
  const cleanEmail = email.trim().toLowerCase();
  if (cleanUser.length < 3) return res.status(400).json({ success: false, message: 'Username minimal 3 huruf/angka.' });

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
        last_name: 'Member',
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
      bio: 'Member baru PteroCloud',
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

    res.json({ success: true, message: 'Akun berhasil dibuat! Selamat datang.' });
  } catch (err) {
    const detail = err.response?.data?.errors?.[0]?.detail || err.message;
    res.status(400).json({ success: false, message: 'Gagal sinkronisasi ke Panel: ' + detail });
  }
});

// Login (Admin & User)
app.post('/api/login', async (req, res) => {
  const { username, password } = req.body;
  const cfg = getConfig();

  if (username === cfg.adminUser && password === cfg.adminPass) {
    req.session.role = 'admin';
    req.session.username = cfg.adminUser;
    return res.json({ success: true, role: 'admin', message: 'Login sebagai Verified Admin berhasil!' });
  }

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

  return res.json({ success: true, role: 'user', message: 'Login berhasil!' });
});

app.post('/api/logout', (req, res) => {
  req.session.destroy();
  res.json({ success: true });
});

// ==================== PUBLIC CHAT ROUTES ====================
app.get('/api/chat', requireAuth, (req, res) => {
  const cfg = getConfig();
  if (cfg.chatEnabled === false && req.session.role !== 'admin') {
    return res.json({ success: true, enabled: false, messages: [] });
  }
  res.json({ success: true, enabled: cfg.chatEnabled !== false, messages: getChats() });
});

app.post('/api/chat', requireAuth, (req, res) => {
  const cfg = getConfig();
  if (cfg.chatEnabled === false && req.session.role !== 'admin') {
    return res.status(403).json({ success: false, message: 'Public chat sedang dinonaktifkan oleh Admin.' });
  }
  const { message } = req.body;
  if (!message || !message.trim()) return res.status(400).json({ success: false, message: 'Pesan kosong.' });

  const chats = getChats();
  const isAdmin = req.session.role === 'admin';
  const entry = {
    id: Date.now(),
    username: req.session.username,
    role: req.session.role,
    verified: isAdmin, // Admin punya badge verified, user biasa false
    message: message.trim().slice(0, 300),
    timestamp: new Date().toISOString()
  };
  chats.push(entry);
  saveChats(chats);
  res.json({ success: true, entry });
});

app.delete('/api/admin/chat/:id', requireAdmin, (req, res) => {
  const chats = getChats().filter(c => String(c.id) !== String(req.params.id));
  saveChats(chats);
  res.json({ success: true, message: 'Pesan dihapus.' });
});

app.post('/api/admin/chat/clear', requireAdmin, (req, res) => {
  saveChats([]);
  res.json({ success: true, message: 'Semua riwayat chat dibersihkan!' });
});

// ==================== USER PROFILE & SERVERS ROUTES ====================
app.post('/api/user/profile', requireAuth, async (req, res) => {
  if (req.session.role !== 'user') return res.status(400).json({ success: false, message: 'Gunakan pengaturan Admin untuk akun Admin.' });
  const { bio, newPassword } = req.body;
  const users = getLocalUsers();
  const idx = users.findIndex(u => u.username === req.session.username);
  if (idx === -1) return res.status(404).json({ success: false, message: 'User tidak ditemukan.' });

  if (bio !== undefined) users[idx].bio = bio.trim().slice(0, 120);
  if (newPassword && newPassword.trim().length >= 6) {
    users[idx].passwordHash = await bcrypt.hash(newPassword.trim(), 10);
    // Sync password ke Pterodactyl jika memungkinkan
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
  res.json({ success: true, message: 'Profil berhasil diperbarui!' });
});

app.get('/api/user/servers', requireAuth, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    const response = await appApi.get('/servers?per_page=100');
    const myServers = (response.data.data || []).filter(s => s.attributes.user === req.session.pteroUserId);
    res.json({ success: true, servers: myServers });
  } catch (err) {
    res.status(500).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.post('/api/user/create-free-server', requireAuth, async (req, res) => {
  try {
    const cfg = getConfig();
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
        message: `Kuota maksimal ${cfg.maxServersPerUser} server gratis per akun sudah terpakai!`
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
    res.json({ success: true, server: created.data.attributes, message: 'Server gratis berhasil dibuat!' });
  } catch (err) {
    res.status(400).json({ success: false, message: 'Gagal membuat server: ' + (err.response?.data?.errors?.[0]?.detail || err.message) });
  }
});

app.delete('/api/user/servers/:id', requireAuth, async (req, res) => {
  try {
    const appApi = pteroAppClient();
    const srv = await appApi.get(`/servers/${req.params.id}`);
    if (srv.data.attributes.user !== req.session.pteroUserId) {
      return res.status(403).json({ success: false, message: 'Akses ditolak!' });
    }
    await appApi.delete(`/servers/${req.params.id}/force`);
    res.json({ success: true, message: 'Server dihapus. Kuota gratis Anda kembali tersedia!' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

// ==================== ADMIN MANAGEMENT ROUTES ====================
app.get('/api/admin/config', requireAdmin, (req, res) => {
  const cfg = getConfig();
  const safeCfg = { ...cfg };
  delete safeCfg.adminPass;
  delete safeCfg.sessionSecret;
  res.json({ success: true, config: safeCfg });
});

app.post('/api/admin/config', requireAdmin, (req, res) => {
  try {
    const cfg = getConfig();
    const b = req.body;

    if (b.siteName !== undefined) cfg.siteName = b.siteName.trim() || 'PteroCloud';
    if (b.welcomeTitle !== undefined) cfg.welcomeTitle = b.welcomeTitle.trim();
    if (b.welcomeMessage !== undefined) cfg.welcomeMessage = b.welcomeMessage.trim();
    if (b.adminUser && b.adminUser.trim()) cfg.adminUser = b.adminUser.trim();
    if (b.adminPass && b.adminPass.trim()) cfg.adminPass = b.adminPass.trim();
    if (typeof b.maintenanceMode === 'boolean') cfg.maintenanceMode = b.maintenanceMode;
    if (b.maintenanceMessage !== undefined) cfg.maintenanceMessage = b.maintenanceMessage;
    if (typeof b.registrationOpen === 'boolean') cfg.registrationOpen = b.registrationOpen;
    if (typeof b.chatEnabled === 'boolean') cfg.chatEnabled = b.chatEnabled;
    if (b.maxServersPerUser) cfg.maxServersPerUser = Number(b.maxServersPerUser);

    if (b.freePlan) {
      cfg.freePlan = {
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

    saveConfig(cfg);
    req.session.username = cfg.adminUser;
    res.json({ success: true, message: 'Semua pengaturan Admin & Tampilan berhasil disimpan!' });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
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
      pteroUsersList: usersRes.data.data || [],
      webUsersList: getLocalUsers().map(u => ({ id: u.id, username: u.username, email: u.email, bio: u.bio, pteroUserId: u.pteroUserId }))
    });
  } catch (err) {
    res.status(500).json({ success: false, message: 'Gagal terhubung ke Pterodactyl: ' + (err.response?.data?.errors?.[0]?.detail || err.message) });
  }
});

app.post('/api/admin/servers', requireAdmin, async (req, res) => {
  try {
    const cfg = getConfig();
    const { name, user_id, cpu, memory, disk, databases, allocations, backups, egg_id, location_id } = req.body;
    const appApi = pteroAppClient();
    await appApi.post('/servers', {
      name,
      user: Number(user_id),
      egg: Number(egg_id || cfg.defaultEggId),
      docker_image: cfg.defaultDockerImage,
      startup: cfg.defaultStartup,
      environment: { INST: 'npm', USER_UPLOAD: '0', AUTO_UPDATE: '0', CMD_RUN: 'npm start' },
      limits: { memory: Number(memory), swap: 0, disk: Number(disk), io: 500, cpu: Number(cpu) },
      feature_limits: { databases: Number(databases || 1), allocations: Number(allocations || 1), backups: Number(backups || 1) },
      deploy: { locations: [Number(location_id || cfg.defaultLocationId)], dedicated_ip: false, port_range: [] }
    });
    res.json({ success: true, message: 'Server berhasil dibuat oleh Admin!' });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.patch('/api/admin/servers/:id/build', requireAdmin, async (req, res) => {
  try {
    const { allocation, memory, disk, cpu, databases, allocations, backups } = req.body;
    const appApi = pteroAppClient();
    await appApi.patch(`/servers/${req.params.id}/build`, {
      allocation: Number(allocation),
      memory: Number(memory),
      swap: 0,
      disk: Number(disk),
      io: 500,
      cpu: Number(cpu),
      feature_limits: { databases: Number(databases || 1), allocations: Number(allocations || 1), backups: Number(backups || 1) }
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

// Power & Live Monitor
app.get('/api/client/servers/:identifier/resources', requireAuth, async (req, res) => {
  try {
    const clientApi = pteroClientApi();
    const response = await clientApi.get(`/servers/${req.params.identifier}/resources`);
    res.json({ success: true, resources: response.data.attributes });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.post('/api/client/servers/:identifier/power', requireAuth, async (req, res) => {
  try {
    const clientApi = pteroClientApi();
    await clientApi.post(`/servers/${req.params.identifier}/power`, { signal: req.body.signal });
    res.json({ success: true, message: `Sinyal ${req.body.signal.toUpperCase()} dikirim!` });
  } catch (err) {
    res.status(400).json({ success: false, message: err.response?.data?.errors?.[0]?.detail || err.message });
  }
});

app.listen(initCfg.port || 2003, '0.0.0.0', () => {
  console.log(`PteroCloud v3.0 aktif di port ${initCfg.port || 2003}`);
});
EOF

# Generate Mobile-First index.html
cat << 'EOF' > "${APP_DIR}/public/index.html"
<!DOCTYPE html>
<html lang="id" class="dark">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <title>PteroCloud — Cloud Server & Community</title>
  <script src="https://cdn.tailwindcss.com"></script>
  <script src="https://unpkg.com/lucide@latest"></script>
  <style>
    @import url('https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap');
    body { font-family: 'Plus Jakarta Sans', sans-serif; background-color: #060911; color: #f8fafc; -webkit-tap-highlight-color: transparent; }
    .glass { background: rgba(15, 23, 42, 0.85); backdrop-filter: blur(14px); border: 1px solid rgba(51, 65, 85, 0.55); }
    .glass-bright { background: linear-gradient(135deg, rgba(79, 70, 229, 0.22), rgba(15, 23, 42, 0.9)); backdrop-filter: blur(16px); border: 1px solid rgba(99, 102, 241, 0.35); }
    input, select, textarea { font-size: 16px !important; } /* Cegah auto-zoom di HP iOS/Android */
    @media (min-width: 768px) { input, select, textarea { font-size: 13px !important; } }
    .no-scrollbar::-webkit-scrollbar { display: none; }
    .no-scrollbar { -ms-overflow-style: none; scrollbar-width: none; }
  </style>
</head>
<body class="min-h-screen antialiased pb-20 lg:pb-0">

  <div id="toast-box" class="fixed top-4 left-4 right-4 sm:left-auto sm:right-5 sm:w-80 z-50 flex flex-col gap-2"></div>

  <!-- ================= 1. AUTH / WELCOME LANDING VIEW ================= -->
  <div id="view-auth" class="min-h-screen flex flex-col justify-center p-4 sm:p-6 bg-[radial-gradient(ellipse_at_top,_var(--tw-gradient-stops))] from-indigo-950/60 via-[#060911] to-[#060911]">
    <div class="w-full max-w-md mx-auto space-y-5">
      
      <!-- Welcome Hero Card -->
      <div class="glass-bright rounded-3xl p-6 text-center shadow-2xl">
        <div class="w-14 h-14 mx-auto rounded-2xl bg-indigo-600/25 border border-indigo-400/40 flex items-center justify-center text-indigo-400 mb-3 shadow-lg shadow-indigo-500/20">
          <i data-lucide="cloud-lightning" class="w-8 h-8"></i>
        </div>
        <span class="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-indigo-500/15 border border-indigo-400/30 text-[11px] font-semibold text-indigo-300 mb-2">
          <i data-lucide="sparkles" class="w-3 h-3"></i> <span id="auth-site-badge">PteroCloud</span>
        </span>
        <h1 id="auth-welcome-title" class="text-xl sm:text-2xl font-extrabold text-white tracking-tight">Selamat Datang di PteroCloud!</h1>
        <p id="auth-welcome-msg" class="text-xs sm:text-sm text-gray-300/90 mt-2 leading-relaxed">
          Platform deploy server game & bot gratis 24/7 dengan performa tinggi dan kontrol penuh.
        </p>
      </div>

      <!-- Maintenance Alert -->
      <div id="auth-maint-banner" class="hidden p-4 rounded-2xl bg-amber-500/15 border border-amber-500/40 text-amber-200 text-xs flex items-start gap-3">
        <i data-lucide="alert-triangle" class="w-5 h-5 text-amber-400 shrink-0 mt-0.5"></i>
        <div>
          <div class="font-bold text-amber-300 text-sm">Mode Maintenance Aktif</div>
          <p id="auth-maint-text" class="mt-0.5 leading-relaxed"></p>
        </div>
      </div>

      <!-- Login / Register Box -->
      <div class="glass rounded-3xl p-6 shadow-2xl">
        <div class="grid grid-cols-2 gap-1.5 p-1 bg-slate-950 rounded-2xl mb-5 border border-slate-800">
          <button id="btn-tab-login" onclick="toggleAuthTab('login')" class="py-2.5 rounded-xl text-xs font-bold bg-indigo-600 text-white transition">Masuk Akun</button>
          <button id="btn-tab-register" onclick="toggleAuthTab('register')" class="py-2.5 rounded-xl text-xs font-bold text-gray-400 hover:text-white transition">Daftar Gratis</button>
        </div>

        <form id="form-login" class="space-y-4">
          <div>
            <label class="block text-xs font-semibold text-gray-400 mb-1.5">Username atau Email</label>
            <div class="relative">
              <i data-lucide="user" class="w-4 h-4 text-gray-500 absolute left-3.5 top-3.5"></i>
              <input type="text" id="login-user" required placeholder="Masukkan username" class="w-full bg-slate-950 border border-slate-800 rounded-2xl pl-10 pr-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
            </div>
          </div>
          <div>
            <label class="block text-xs font-semibold text-gray-400 mb-1.5">Password</label>
            <div class="relative">
              <i data-lucide="lock" class="w-4 h-4 text-gray-500 absolute left-3.5 top-3.5"></i>
              <input type="password" id="login-pass" required placeholder="••••••••" class="w-full bg-slate-950 border border-slate-800 rounded-2xl pl-10 pr-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
            </div>
          </div>
          <button type="submit" class="w-full py-3 rounded-2xl bg-indigo-600 hover:bg-indigo-500 font-bold text-sm text-white shadow-lg shadow-indigo-600/25 flex items-center justify-center gap-2 transition">
            <i data-lucide="log-in" class="w-4 h-4"></i> Masuk ke Dashboard
          </button>
        </form>

        <form id="form-register" class="hidden space-y-4">
          <div>
            <label class="block text-xs font-semibold text-gray-400 mb-1.5">Username Baru</label>
            <input type="text" id="reg-user" required placeholder="contoh: rendzz01" class="w-full bg-slate-950 border border-slate-800 rounded-2xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-gray-400 mb-1.5">Email Aktif</label>
            <input type="email" id="reg-email" required placeholder="kamu@email.com" class="w-full bg-slate-950 border border-slate-800 rounded-2xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
          </div>
          <div>
            <label class="block text-xs font-semibold text-gray-400 mb-1.5">Password</label>
            <input type="password" id="reg-pass" required placeholder="Minimal 6 karakter" class="w-full bg-slate-950 border border-slate-800 rounded-2xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
          </div>
          <button type="submit" class="w-full py-3 rounded-2xl bg-emerald-600 hover:bg-emerald-500 font-bold text-sm text-white shadow-lg shadow-emerald-600/25 flex items-center justify-center gap-2 transition">
            <i data-lucide="user-plus" class="w-4 h-4"></i> Buat Akun Gratis
          </button>
        </form>
      </div>
    </div>
  </div>

  <!-- ================= 2. USER DASHBOARD VIEW (MOBILE-FIRST) ================= -->
  <div id="view-user" class="hidden min-h-screen flex flex-col">
    
    <!-- Top Header -->
    <header class="sticky top-0 z-30 glass border-b border-slate-800/80 px-4 py-3.5 flex items-center justify-between">
      <div class="flex items-center gap-2.5">
        <div class="w-9 h-9 rounded-xl bg-gradient-to-br from-indigo-500 to-purple-600 flex items-center justify-center text-white shadow-md">
          <i data-lucide="cloud" class="w-5 h-5"></i>
        </div>
        <div>
          <div id="user-header-brand" class="font-bold text-white text-sm leading-tight">PteroCloud</div>
          <div class="text-[11px] text-gray-400 flex items-center gap-1">
            <span>Halo, <strong id="user-header-name" class="text-indigo-400">User</strong></span>
          </div>
        </div>
      </div>
      <div class="flex items-center gap-2">
        <a id="user-panel-btn" href="#" target="_blank" class="px-3 py-1.5 rounded-xl bg-indigo-600/20 border border-indigo-500/30 text-indigo-300 text-xs font-semibold flex items-center gap-1">
          <i data-lucide="external-link" class="w-3.5 h-3.5"></i> Panel
        </a>
        <button onclick="logout()" class="p-2 rounded-xl bg-rose-500/15 text-rose-400 hover:bg-rose-500/25" title="Keluar">
          <i data-lucide="log-out" class="w-4 h-4"></i>
        </button>
      </div>
    </header>

    <!-- User Content Container -->
    <main class="flex-1 max-w-4xl w-full mx-auto p-4 space-y-5">
      
      <!-- Welcome Sambutan Banner di Dashboard User -->
      <div class="glass-bright rounded-3xl p-5 relative overflow-hidden">
        <div class="flex items-start justify-between gap-3">
          <div>
            <span class="px-2.5 py-0.5 rounded-full bg-emerald-500/20 text-emerald-300 text-[10px] font-bold uppercase tracking-wider">Free Hosting Active</span>
            <h2 id="dash-welcome-title" class="text-lg sm:text-xl font-extrabold text-white mt-1.5">Selamat Datang Kembali!</h2>
            <p id="dash-welcome-msg" class="text-xs text-gray-300 mt-1 leading-relaxed"></p>
          </div>
          <div class="w-11 h-11 rounded-2xl bg-indigo-500/20 border border-indigo-400/30 flex items-center justify-center text-indigo-300 shrink-0">
            <i data-lucide="rocket" class="w-5 h-5"></i>
          </div>
        </div>
        <div class="mt-4 pt-3 border-t border-indigo-400/20 flex flex-wrap items-center justify-between gap-2 text-[11px] text-indigo-200">
          <span id="dash-plan-badge" class="font-semibold">Paket: 100% CPU • 1024MB RAM • 2048MB Disk</span>
          <span id="dash-quota-badge" class="px-2 py-0.5 rounded-lg bg-slate-950/60 text-gray-300">Kuota: 0 / 1 Server</span>
        </div>
      </div>

      <!-- TAB 1: CREATE SERVER -->
      <section id="utab-create" class="space-y-4">
        <div class="glass rounded-3xl p-5 space-y-4">
          <div class="flex items-center gap-2.5">
            <div class="p-2 rounded-xl bg-indigo-500/15 text-indigo-400"><i data-lucide="plus-square" class="w-5 h-5"></i></div>
            <div>
              <h3 class="font-bold text-white text-base">Create Server Gratis</h3>
              <p class="text-xs text-gray-400">Deploy instan ke server Pterodactyl dalam hitungan detik</p>
            </div>
          </div>

          <form id="form-user-deploy" class="space-y-4">
            <div>
              <label class="block text-xs font-semibold text-gray-400 mb-1.5">Nama Server Kamu</label>
              <input type="text" id="user-srv-name" required placeholder="Contoh: Bot-WA-Rendzz" class="w-full bg-slate-950 border border-slate-800 rounded-2xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
            </div>

            <div class="grid grid-cols-3 gap-2.5 bg-slate-950/80 p-3.5 rounded-2xl border border-slate-800/80 text-center">
              <div>
                <div class="text-[10px] text-gray-500 uppercase">CPU</div>
                <div id="spec-cpu" class="text-sm font-bold text-amber-400 mt-0.5">100%</div>
              </div>
              <div>
                <div class="text-[10px] text-gray-500 uppercase">RAM</div>
                <div id="spec-ram" class="text-sm font-bold text-indigo-400 mt-0.5">1024 MB</div>
              </div>
              <div>
                <div class="text-[10px] text-gray-500 uppercase">Disk</div>
                <div id="spec-disk" class="text-sm font-bold text-emerald-400 mt-0.5">2048 MB</div>
              </div>
            </div>

            <button type="submit" class="w-full py-3.5 rounded-2xl bg-gradient-to-r from-indigo-600 to-purple-600 hover:from-indigo-500 hover:to-purple-500 font-bold text-sm text-white shadow-lg shadow-indigo-600/25 flex items-center justify-center gap-2">
              <i data-lucide="zap" class="w-4 h-4"></i> Deploy Server Sekarang
            </button>
          </form>
        </div>
      </section>

      <!-- TAB 2: MY SERVER -->
      <section id="utab-servers" class="hidden space-y-4">
        <div class="flex items-center justify-between">
          <h3 class="font-bold text-white text-base flex items-center gap-2">
            <i data-lucide="server" class="w-4 h-4 text-indigo-400"></i> My Server
          </h3>
          <button onclick="loadUserServers()" class="px-3 py-1.5 rounded-xl bg-slate-800 text-xs text-gray-300 flex items-center gap-1">
            <i data-lucide="refresh-cw" class="w-3.5 h-3.5"></i> Refresh
          </button>
        </div>
        <div id="user-servers-list" class="grid grid-cols-1 md:grid-cols-2 gap-4"></div>
      </section>

      <!-- TAB 3: PUBLIC CHAT (ADMIN VERIFIED BADGE, USER BIASA TIDAK) -->
      <section id="utab-chat" class="hidden">
        <div class="glass rounded-3xl overflow-hidden flex flex-col h-[62vh] sm:h-[520px]">
          <div class="p-4 border-b border-slate-800 flex items-center justify-between bg-slate-900/60">
            <div class="flex items-center gap-2">
              <i data-lucide="message-circle" class="w-5 h-5 text-indigo-400"></i>
              <div>
                <h3 class="font-bold text-white text-sm">Public Community Chat</h3>
                <p class="text-[11px] text-gray-400">Diskusi sesama member & pengumuman Admin</p>
              </div>
            </div>
            <span class="px-2.5 py-1 rounded-full bg-emerald-500/15 text-emerald-400 text-[10px] font-bold">● Live</span>
          </div>

          <!-- Chat Messages Feed -->
          <div id="user-chat-feed" class="flex-1 p-4 overflow-y-auto space-y-3">
            <div class="text-center text-xs text-gray-500 py-8">Memuat percakapan...</div>
          </div>

          <!-- Chat Input -->
          <form id="form-user-chat" class="p-3 border-t border-slate-800 bg-slate-950/90 flex gap-2">
            <input type="text" id="user-chat-input" required maxlength="300" placeholder="Tulis pesan ke publik..." class="flex-1 bg-slate-900 border border-slate-800 rounded-2xl px-4 py-2.5 text-white focus:border-indigo-500 focus:outline-none" />
            <button type="submit" class="px-4 py-2.5 rounded-2xl bg-indigo-600 hover:bg-indigo-500 text-white font-semibold flex items-center justify-center">
              <i data-lucide="send" class="w-4 h-4"></i>
            </button>
          </form>
        </div>
      </section>

      <!-- TAB 4: PROFILE -->
      <section id="utab-profile" class="hidden space-y-4">
        <div class="glass rounded-3xl p-5 space-y-5">
          <div class="flex items-center gap-4 border-b border-slate-800 pb-4">
            <div class="w-14 h-14 rounded-2xl bg-gradient-to-br from-indigo-500 to-purple-600 flex items-center justify-center text-white font-extrabold text-xl" id="prof-avatar">U</div>
            <div>
              <div class="flex items-center gap-1.5">
                <h3 id="prof-username" class="font-bold text-white text-lg">username</h3>
                <span class="px-2 py-0.5 rounded-md bg-slate-800 text-gray-400 text-[10px] font-semibold">Member</span>
              </div>
              <p id="prof-email" class="text-xs text-gray-400">email@domain.com</p>
            </div>
          </div>

          <form id="form-user-profile" class="space-y-4">
            <div>
              <label class="block text-xs font-semibold text-gray-400 mb-1.5">Bio / Status Profil</label>
              <input type="text" id="prof-bio" maxlength="120" placeholder="Tulis bio singkat kamu..." class="w-full bg-slate-950 border border-slate-800 rounded-2xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
            </div>
            <div>
              <label class="block text-xs font-semibold text-gray-400 mb-1.5">Ganti Password Baru (Opsional)</label>
              <input type="password" id="prof-new-pass" placeholder="Kosongkan jika tidak ganti password" class="w-full bg-slate-950 border border-slate-800 rounded-2xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none" />
            </div>
            <button type="submit" class="w-full py-3 rounded-2xl bg-indigo-600 hover:bg-indigo-500 font-bold text-sm text-white flex items-center justify-center gap-2">
              <i data-lucide="save" class="w-4 h-4"></i> Simpan Profil
            </button>
          </form>
        </div>
      </section>

    </main>

    <!-- Bottom Navigation Bar (Mobile Friendly) -->
    <nav class="fixed bottom-0 left-0 right-0 z-40 glass border-t border-slate-800/90 px-2 py-2 lg:sticky lg:bottom-0">
      <div class="max-w-md mx-auto grid grid-cols-4 gap-1">
        <button onclick="switchUserTab('create')" data-utab="create" class="u-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-indigo-400 bg-indigo-600/15">
          <i data-lucide="plus-circle" class="w-5 h-5"></i>
          <span class="text-[10px] font-bold mt-1">Create</span>
        </button>
        <button onclick="switchUserTab('servers')" data-utab="servers" class="u-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400 hover:text-white">
          <i data-lucide="server" class="w-5 h-5"></i>
          <span class="text-[10px] font-bold mt-1">My Server</span>
        </button>
        <button onclick="switchUserTab('chat')" data-utab="chat" class="u-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400 hover:text-white">
          <i data-lucide="message-square" class="w-5 h-5"></i>
          <span class="text-[10px] font-bold mt-1">Public Chat</span>
        </button>
        <button onclick="switchUserTab('profile')" data-utab="profile" class="u-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400 hover:text-white">
          <i data-lucide="user-circle" class="w-5 h-5"></i>
          <span class="text-[10px] font-bold mt-1">Profile</span>
        </button>
      </div>
    </nav>
  </div>

  <!-- ================= 3. ADMIN DASHBOARD VIEW (MOBILE-FIRST & RICH FEATURES) ================= -->
  <div id="view-admin" class="hidden min-h-screen flex flex-col">
    
    <!-- Admin Top Header -->
    <header class="sticky top-0 z-30 glass border-b border-slate-800 px-4 py-3.5 flex items-center justify-between">
      <div class="flex items-center gap-2.5">
        <div class="w-9 h-9 rounded-xl bg-gradient-to-br from-blue-500 to-indigo-600 flex items-center justify-center text-white shadow-lg">
          <i data-lucide="shield-check" class="w-5 h-5"></i>
        </div>
        <div>
          <div class="flex items-center gap-1.5">
            <span id="adm-header-name" class="font-bold text-white text-sm">Admin</span>
            <!-- Verified Badge Khusus Admin -->
            <span class="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded-full bg-sky-500/20 border border-sky-400/40 text-sky-400 text-[10px] font-bold" title="Verified Administrator">
              <i data-lucide="badge-check" class="w-3.5 h-3.5 fill-sky-500/20"></i> Verified
            </span>
          </div>
          <div id="adm-maint-status" class="text-[11px] text-emerald-400 font-medium">● Sistem Online</div>
        </div>
      </div>
      <div class="flex items-center gap-2">
        <button onclick="loadAdminAll()" class="p-2 rounded-xl bg-indigo-600/20 text-indigo-400 hover:bg-indigo-600/30" title="Sync">
          <i data-lucide="refresh-cw" class="w-4 h-4"></i>
        </button>
        <button onclick="logout()" class="p-2 rounded-xl bg-rose-500/15 text-rose-400 hover:bg-rose-500/25" title="Logout">
          <i data-lucide="log-out" class="w-4 h-4"></i>
        </button>
      </div>
    </header>

    <!-- Admin Main Content -->
    <main class="flex-1 max-w-5xl w-full mx-auto p-4 space-y-5">

      <!-- ADMIN TAB 1: OVERVIEW -->
      <section id="admtab-overview" class="space-y-4">
        <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
          <div class="glass rounded-2xl p-4">
            <div class="flex items-center justify-between text-gray-400 text-xs">
              <span>Users (Panel/Web)</span>
              <i data-lucide="users" class="w-4 h-4 text-blue-400"></i>
            </div>
            <div id="adm-stat-users" class="text-xl font-extrabold text-white mt-2">-</div>
          </div>
          <div class="glass rounded-2xl p-4">
            <div class="flex items-center justify-between text-gray-400 text-xs">
              <span>Total Servers</span>
              <i data-lucide="server" class="w-4 h-4 text-indigo-400"></i>
            </div>
            <div id="adm-stat-servers" class="text-xl font-extrabold text-white mt-2">-</div>
          </div>
          <div class="glass rounded-2xl p-4">
            <div class="flex items-center justify-between text-gray-400 text-xs">
              <span>Alokasi CPU</span>
              <i data-lucide="cpu" class="w-4 h-4 text-amber-400"></i>
            </div>
            <div id="adm-stat-cpu" class="text-xl font-extrabold text-amber-400 mt-2">-</div>
          </div>
          <div class="glass rounded-2xl p-4">
            <div class="flex items-center justify-between text-gray-400 text-xs">
              <span>RAM / Disk</span>
              <i data-lucide="hard-drive" class="w-4 h-4 text-emerald-400"></i>
            </div>
            <div id="adm-stat-ram" class="text-base font-extrabold text-emerald-400 mt-2">-</div>
          </div>
        </div>

        <!-- Nodes List -->
        <div class="glass rounded-3xl overflow-hidden">
          <div class="p-4 border-b border-slate-800 flex items-center justify-between">
            <span class="font-bold text-white text-sm flex items-center gap-2"><i data-lucide="network" class="w-4 h-4 text-indigo-400"></i> Nodes Server</span>
          </div>
          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs">
              <thead class="bg-slate-950 text-gray-400 uppercase">
                <tr><th class="p-3.5">Node</th><th class="p-3.5">FQDN</th><th class="p-3.5">RAM</th><th class="p-3.5">Disk</th></tr>
              </thead>
              <tbody id="adm-nodes-body" class="divide-y divide-slate-800"></tbody>
            </table>
          </div>
        </div>
      </section>

      <!-- ADMIN TAB 2: SERVERS & CPU -->
      <section id="admtab-servers" class="hidden space-y-4">
        <div class="flex items-center justify-between">
          <h3 class="font-bold text-white text-base">Kelola Server & CPU</h3>
          <button onclick="document.getElementById('modal-adm-srv').classList.remove('hidden')" class="px-3.5 py-2 rounded-xl bg-indigo-600 text-xs font-bold text-white flex items-center gap-1.5">
            <i data-lucide="plus" class="w-4 h-4"></i> Deploy Server
          </button>
        </div>
        <div id="adm-servers-cards" class="grid grid-cols-1 md:grid-cols-2 gap-3"></div>
      </section>

      <!-- ADMIN TAB 3: PUBLIC CHAT MODERATION (WITH VERIFIED BADGE) -->
      <section id="admtab-chat" class="hidden">
        <div class="glass rounded-3xl overflow-hidden flex flex-col h-[62vh] sm:h-[520px]">
          <div class="p-4 border-b border-slate-800 flex items-center justify-between bg-slate-900/60">
            <div class="flex items-center gap-2">
              <i data-lucide="message-circle" class="w-5 h-5 text-sky-400"></i>
              <div>
                <h3 class="font-bold text-white text-sm">Public Chat (Mode Admin Verified)</h3>
                <p class="text-[11px] text-gray-400">Pesan Anda tampil dengan centang biru Verified</p>
              </div>
            </div>
            <button onclick="clearAllChat()" class="px-2.5 py-1.5 rounded-xl bg-rose-500/15 text-rose-400 text-[11px] font-bold">Bersihkan Chat</button>
          </div>

          <div id="adm-chat-feed" class="flex-1 p-4 overflow-y-auto space-y-3"></div>

          <form id="form-adm-chat" class="p-3 border-t border-slate-800 bg-slate-950/90 flex gap-2">
            <input type="text" id="adm-chat-input" required maxlength="300" placeholder="Kirim pengumuman sebagai Admin Verified..." class="flex-1 bg-slate-900 border border-slate-800 rounded-2xl px-4 py-2.5 text-white focus:border-sky-500 focus:outline-none" />
            <button type="submit" class="px-4 py-2.5 rounded-2xl bg-sky-600 hover:bg-sky-500 text-white font-semibold flex items-center justify-center">
              <i data-lucide="send" class="w-4 h-4"></i>
            </button>
          </form>
        </div>
      </section>

      <!-- ADMIN TAB 4: USERS -->
      <section id="admtab-users" class="hidden space-y-4">
        <h3 class="font-bold text-white text-base">Daftar User Pterodactyl</h3>
        <div id="adm-users-cards" class="grid grid-cols-1 md:grid-cols-2 gap-3"></div>
      </section>

      <!-- ADMIN TAB 5: SETTINGS (MAINTENANCE, WELCOME, API, PASSWD) -->
      <section id="admtab-settings" class="hidden space-y-4">
        <form id="form-adm-settings" class="grid grid-cols-1 lg:grid-cols-2 gap-4">
          
          <!-- Welcome Text & Maintenance Mode -->
          <div class="glass rounded-3xl p-5 space-y-4">
            <h3 class="font-bold text-white text-sm flex items-center gap-2 border-b border-slate-800 pb-3">
              <i data-lucide="sparkles" class="w-4 h-4 text-amber-400"></i> Sambutan Web & Maintenance Mode
            </h3>

            <div>
              <label class="block text-xs text-gray-400 mb-1">Nama Website / Brand</label>
              <input type="text" id="set-site-name" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
            </div>
            <div>
              <label class="block text-xs text-gray-400 mb-1">Judul Pesan Sambutan User</label>
              <input type="text" id="set-welcome-title" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
            </div>
            <div>
              <label class="block text-xs text-gray-400 mb-1">Deskripsi Sambutan Dashboard</label>
              <textarea id="set-welcome-msg" rows="2" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2 text-white"></textarea>
            </div>

            <label class="flex items-center justify-between p-3.5 rounded-2xl bg-slate-950 border border-slate-800 cursor-pointer">
              <div>
                <div class="text-xs font-bold text-amber-300">Maintenance Mode</div>
                <div class="text-[11px] text-gray-400">Tutup sementara akses user biasa</div>
              </div>
              <input type="checkbox" id="set-maint-mode" class="w-5 h-5 accent-amber-500" />
            </label>

            <div>
              <label class="block text-xs text-gray-400 mb-1">Pesan Saat Maintenance</label>
              <input type="text" id="set-maint-msg" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
            </div>

            <div class="grid grid-cols-2 gap-3">
              <label class="flex items-center justify-between p-3 rounded-xl bg-slate-950 border border-slate-800 cursor-pointer">
                <span class="text-xs font-semibold text-white">Registrasi</span>
                <input type="checkbox" id="set-reg-open" class="w-4 h-4 accent-emerald-500" />
              </label>
              <label class="flex items-center justify-between p-3 rounded-xl bg-slate-950 border border-slate-800 cursor-pointer">
                <span class="text-xs font-semibold text-white">Public Chat</span>
                <input type="checkbox" id="set-chat-open" class="w-4 h-4 accent-sky-500" />
              </label>
            </div>
          </div>

          <!-- API PLTA/PLTC, Free Plan & Admin Password -->
          <div class="glass rounded-3xl p-5 space-y-4">
            <h3 class="font-bold text-white text-sm flex items-center gap-2 border-b border-slate-800 pb-3">
              <i data-lucide="key" class="w-4 h-4 text-indigo-400"></i> Konfigurasi API, Paket & Akun Admin
            </h3>

            <div>
              <label class="block text-xs text-gray-400 mb-1">Domain Panel Pterodactyl</label>
              <input type="url" id="set-panel-domain" required class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
            </div>
            <div>
              <label class="block text-xs text-gray-400 mb-1">PLTA Key (Application API)</label>
              <input type="text" id="set-plta" required class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 font-mono text-indigo-300" />
            </div>
            <div>
              <label class="block text-xs text-gray-400 mb-1">PLTC Key (Client API)</label>
              <input type="text" id="set-pltc" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 font-mono text-emerald-300" />
            </div>

            <div class="grid grid-cols-2 sm:grid-cols-4 gap-2">
              <div><label class="block text-[10px] text-gray-400 mb-1">Max Srv/User</label><input type="number" id="set-max-srv" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
              <div><label class="block text-[10px] text-gray-400 mb-1">Free CPU (%)</label><input type="number" id="set-free-cpu" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
              <div><label class="block text-[10px] text-gray-400 mb-1">Free RAM</label><input type="number" id="set-free-ram" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
              <div><label class="block text-[10px] text-gray-400 mb-1">Free Disk</label><input type="number" id="set-free-disk" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
            </div>

            <div class="grid grid-cols-3 gap-2">
              <div><label class="block text-[10px] text-gray-400 mb-1">Egg ID</label><input type="number" id="set-egg" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
              <div><label class="block text-[10px] text-gray-400 mb-1">Loc ID</label><input type="number" id="set-loc" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
              <div><label class="block text-[10px] text-gray-400 mb-1">Admin User</label><input type="text" id="set-adm-user" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
            </div>

            <div>
              <label class="block text-xs text-gray-400 mb-1">Password Admin Baru (Kosongkan jika tetap)</label>
              <input type="password" id="set-adm-pass" placeholder="••••••••" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
            </div>

            <button type="submit" class="w-full py-3 rounded-2xl bg-indigo-600 hover:bg-indigo-500 text-sm font-bold text-white flex items-center justify-center gap-2 shadow-lg shadow-indigo-600/20">
              <i data-lucide="save" class="w-4 h-4"></i> Simpan Semua Pengaturan
            </button>
          </div>
        </form>
      </section>

    </main>

    <!-- Admin Bottom Navigation Bar (Mobile Friendly) -->
    <nav class="fixed bottom-0 left-0 right-0 z-40 glass border-t border-slate-800/90 px-1 py-2 lg:sticky lg:bottom-0">
      <div class="max-w-xl mx-auto grid grid-cols-5 gap-1">
        <button onclick="switchAdminTab('overview')" data-admtab="overview" class="adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-indigo-400 bg-indigo-600/15">
          <i data-lucide="layout-dashboard" class="w-4 h-4"></i>
          <span class="text-[10px] font-bold mt-1">Overview</span>
        </button>
        <button onclick="switchAdminTab('servers')" data-admtab="servers" class="adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400">
          <i data-lucide="server" class="w-4 h-4"></i>
          <span class="text-[10px] font-bold mt-1">Servers</span>
        </button>
        <button onclick="switchAdminTab('chat')" data-admtab="chat" class="adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400">
          <i data-lucide="message-circle" class="w-4 h-4"></i>
          <span class="text-[10px] font-bold mt-1">Chat</span>
        </button>
        <button onclick="switchAdminTab('users')" data-admtab="users" class="adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400">
          <i data-lucide="users" class="w-4 h-4"></i>
          <span class="text-[10px] font-bold mt-1">Users</span>
        </button>
        <button onclick="switchAdminTab('settings')" data-admtab="settings" class="adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400">
          <i data-lucide="settings" class="w-4 h-4"></i>
          <span class="text-[10px] font-bold mt-1">Config</span>
        </button>
      </div>
    </nav>
  </div>

  <!-- MODAL ADMIN CREATE SERVER -->
  <div id="modal-adm-srv" class="hidden fixed inset-0 z-50 bg-black/80 backdrop-blur-sm flex items-center justify-center p-4">
    <div class="glass w-full max-w-md rounded-3xl p-6 space-y-4">
      <div class="flex justify-between items-center border-b border-slate-800 pb-3">
        <h3 class="font-bold text-white text-base">Deploy Server Custom</h3>
        <button onclick="document.getElementById('modal-adm-srv').classList.add('hidden')" class="text-gray-400"><i data-lucide="x" class="w-5 h-5"></i></button>
      </div>
      <form id="form-adm-create-srv" class="space-y-3">
        <input type="text" name="name" required placeholder="Nama Server" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white" />
        <select id="adm-srv-user-select" name="user_id" required class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white"></select>
        <div class="grid grid-cols-3 gap-2">
          <div><label class="text-[11px] text-gray-400">CPU (%)</label><input type="number" name="cpu" value="100" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
          <div><label class="text-[11px] text-gray-400">RAM (MB)</label><input type="number" name="memory" value="1024" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
          <div><label class="text-[11px] text-gray-400">Disk (MB)</label><input type="number" name="disk" value="2048" class="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-white" /></div>
        </div>
        <button type="submit" class="w-full py-3 rounded-2xl bg-indigo-600 font-bold text-sm text-white">Deploy Sekarang</button>
      </form>
    </div>
  </div>

  <script>
    let currentRole = null;
    let chatInterval = null;

    function toast(msg, err = false) {
      const box = document.getElementById('toast-box');
      const el = document.createElement('div');
      el.className = `px-4 py-3 rounded-2xl border text-xs font-bold shadow-2xl ${err ? 'bg-rose-950/95 border-rose-500 text-rose-200' : 'bg-emerald-950/95 border-emerald-500 text-emerald-200'}`;
      el.innerText = msg;
      box.appendChild(el);
      setTimeout(() => el.remove(), 3500);
    }

    function escapeHtml(str) {
      return String(str).replace(/[&<>"']/g, m => ({ '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;' }[m]));
    }

    function toggleAuthTab(tab) {
      document.getElementById('form-login').classList.toggle('hidden', tab !== 'login');
      document.getElementById('form-register').classList.toggle('hidden', tab !== 'register');
      document.getElementById('btn-tab-login').className = tab === 'login' ? 'py-2.5 rounded-xl text-xs font-bold bg-indigo-600 text-white' : 'py-2.5 rounded-xl text-xs font-bold text-gray-400';
      document.getElementById('btn-tab-register').className = tab === 'register' ? 'py-2.5 rounded-xl text-xs font-bold bg-emerald-600 text-white' : 'py-2.5 rounded-xl text-xs font-bold text-gray-400';
    }

    async function initApp() {
      if (chatInterval) clearInterval(chatInterval);
      const res = await fetch('/api/status');
      const data = await res.json();

      document.getElementById('auth-site-badge').innerText = data.siteName;
      document.getElementById('auth-welcome-title').innerText = data.welcomeTitle;
      document.getElementById('auth-welcome-msg').innerText = data.welcomeMessage;

      if (data.maintenanceMode) {
        document.getElementById('auth-maint-banner').classList.remove('hidden');
        document.getElementById('auth-maint-text').innerText = data.maintenanceMessage;
      } else {
        document.getElementById('auth-maint-banner').classList.add('hidden');
      }

      if (!data.session) {
        currentRole = null;
        document.getElementById('view-auth').classList.remove('hidden');
        document.getElementById('view-user').classList.add('hidden');
        document.getElementById('view-admin').classList.add('hidden');
      } else if (data.session.role === 'admin') {
        currentRole = 'admin';
        document.getElementById('view-auth').classList.add('hidden');
        document.getElementById('view-user').classList.add('hidden');
        document.getElementById('view-admin').classList.remove('hidden');
        document.getElementById('adm-header-name').innerText = data.session.username;
        loadAdminAll();
        loadChat('adm-chat-feed', true);
        chatInterval = setInterval(() => loadChat('adm-chat-feed', true), 5000);
      } else {
        currentRole = 'user';
        document.getElementById('view-auth').classList.add('hidden');
        document.getElementById('view-admin').classList.add('hidden');
        document.getElementById('view-user').classList.remove('hidden');

        document.getElementById('user-header-brand').innerText = data.siteName;
        document.getElementById('user-header-name').innerText = data.session.username;
        document.getElementById('user-panel-btn').href = data.panelDomain;

        document.getElementById('dash-welcome-title').innerText = `Halo ${data.session.username}, ${data.welcomeTitle}`;
        document.getElementById('dash-welcome-msg').innerText = data.welcomeMessage;
        document.getElementById('dash-plan-badge').innerText = `Free Plan: ${data.freePlan.cpu}% CPU • ${data.freePlan.memory}MB RAM • ${data.freePlan.disk}MB Disk`;
        document.getElementById('spec-cpu').innerText = `${data.freePlan.cpu}%`;
        document.getElementById('spec-ram').innerText = `${data.freePlan.memory} MB`;
        document.getElementById('spec-disk').innerText = `${data.freePlan.disk} MB`;

        if (data.session.profile) {
          document.getElementById('prof-avatar').innerText = data.session.username.charAt(0).toUpperCase();
          document.getElementById('prof-username').innerText = data.session.username;
          document.getElementById('prof-email').innerText = data.session.profile.email;
          document.getElementById('prof-bio').value = data.session.profile.bio || '';
        }

        loadUserServers(data.maxServersPerUser);
        loadChat('user-chat-feed', false);
        chatInterval = setInterval(() => loadChat('user-chat-feed', false), 5000);
      }
      lucide.createIcons();
    }

    document.getElementById('form-login').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: document.getElementById('login-user').value,
          password: document.getElementById('login-pass').value
        })
      });
      const data = await res.json();
      if (data.success) { toast(data.message); initApp(); }
      else toast(data.message, true);
    });

    document.getElementById('form-register').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/register', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: document.getElementById('reg-user').value,
          email: document.getElementById('reg-email').value,
          password: document.getElementById('reg-pass').value
        })
      });
      const data = await res.json();
      if (data.success) { toast(data.message); initApp(); }
      else toast(data.message, true);
    });

    async function logout() {
      await fetch('/api/logout', { method: 'POST' });
      initApp();
    }

    // ==================== PUBLIC CHAT RENDERER ====================
    async function loadChat(containerId, isAdminView) {
      const res = await fetch('/api/chat');
      const data = await res.json();
      const box = document.getElementById(containerId);
      if (!box) return;
      if (!data.enabled && !isAdminView) {
        box.innerHTML = '<div class="text-center text-xs text-gray-500 py-10">Public chat sedang dinonaktifkan oleh Admin.</div>';
        return;
      }
      if (!data.messages || data.messages.length === 0) {
        box.innerHTML = '<div class="text-center text-xs text-gray-500 py-10">Belum ada pesan. Mulai obrolan sekarang!</div>';
        return;
      }

      box.innerHTML = data.messages.map(m => {
        const time = new Date(m.timestamp).toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' });
        const verifiedBadge = m.verified
          ? `<span class="inline-flex items-center gap-0.5 px-1.5 py-0.2 rounded-full bg-sky-500/20 border border-sky-400/40 text-sky-400 text-[10px] font-bold"><i data-lucide="badge-check" class="w-3 h-3"></i> Admin</span>`
          : '';
        const delBtn = isAdminView
          ? `<button onclick="delChatMsg(${m.id})" class="text-rose-400 hover:text-rose-300 ml-2" title="Hapus pesan"><i data-lucide="trash-2" class="w-3 h-3"></i></button>`
          : '';

        return `
          <div class="p-3 rounded-2xl ${m.verified ? 'bg-sky-950/30 border border-sky-500/30' : 'bg-slate-900/90 border border-slate-800/80'}">
            <div class="flex items-center justify-between gap-2 mb-1">
              <div class="flex items-center gap-1.5">
                <span class="text-xs font-bold ${m.verified ? 'text-sky-300' : 'text-white'}">${escapeHtml(m.username)}</span>
                ${verifiedBadge}
              </div>
              <div class="flex items-center text-[10px] text-gray-500">
                <span>${time}</span>
                ${delBtn}
              </div>
            </div>
            <p class="text-xs text-gray-200 leading-relaxed break-words">${escapeHtml(m.message)}</p>
          </div>
        `;
      }).join('');
      lucide.createIcons();
    }

    document.getElementById('form-user-chat').addEventListener('submit', async (e) => {
      e.preventDefault();
      const input = document.getElementById('user-chat-input');
      const res = await fetch('/api/chat', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: input.value })
      });
      const data = await res.json();
      if (data.success) {
        input.value = '';
        loadChat('user-chat-feed', false);
      } else toast(data.message, true);
    });

    document.getElementById('form-adm-chat').addEventListener('submit', async (e) => {
      e.preventDefault();
      const input = document.getElementById('adm-chat-input');
      const res = await fetch('/api/chat', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ message: input.value })
      });
      const data = await res.json();
      if (data.success) {
        input.value = '';
        loadChat('adm-chat-feed', true);
      } else toast(data.message, true);
    });

    async function delChatMsg(id) {
      await fetch(`/api/admin/chat/${id}`, { method: 'DELETE' });
      loadChat('adm-chat-feed', true);
    }

    async function clearAllChat() {
      if (!confirm('Hapus semua pesan di Public Chat?')) return;
      const res = await fetch('/api/admin/chat/clear', { method: 'POST' });
      const data = await res.json();
      toast(data.message);
      loadChat('adm-chat-feed', true);
    }

    // ==================== USER NAVIGATION & ACTIONS ====================
    function switchUserTab(tab) {
      ['create', 'servers', 'chat', 'profile'].forEach(t => {
        document.getElementById(`utab-${t}`).classList.add('hidden');
      });
      document.getElementById(`utab-${tab}`).classList.remove('hidden');
      document.querySelectorAll('.u-nav').forEach(btn => {
        btn.className = btn.dataset.utab === tab
          ? 'u-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-indigo-400 bg-indigo-600/15'
          : 'u-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400 hover:text-white';
      });
      if (tab === 'servers') loadUserServers();
      if (tab === 'chat') loadChat('user-chat-feed', false);
    }

    async function loadUserServers(maxQuota = 1) {
      const res = await fetch('/api/user/servers');
      const data = await res.json();
      const list = document.getElementById('user-servers-list');
      if (!data.success) {
        if (data.maintenance) return initApp();
        list.innerHTML = `<div class="glass rounded-2xl p-5 text-rose-400 text-xs col-span-full">${data.message}</div>`;
        return;
      }
      document.getElementById('dash-quota-badge').innerText = `Kuota: ${data.servers.length} / ${maxQuota} Server`;

      if (data.servers.length === 0) {
        list.innerHTML = `<div class="glass rounded-3xl p-8 text-center text-gray-400 text-xs col-span-full">Kamu belum punya server. Klik tab <strong>Create</strong> untuk membuat server gratis!</div>`;
        return;
      }

      list.innerHTML = data.servers.map(s => {
        const a = s.attributes;
        return `
          <div class="glass rounded-3xl p-5 space-y-4">
            <div class="flex justify-between items-start">
              <div>
                <h4 class="font-bold text-white text-base">${escapeHtml(a.name)}</h4>
                <div class="text-[11px] font-mono text-gray-500">ID: ${a.identifier}</div>
              </div>
              <span class="px-2.5 py-1 rounded-full text-[10px] font-bold ${a.suspended ? 'bg-rose-500/15 text-rose-400' : 'bg-emerald-500/15 text-emerald-400'}">
                ${a.suspended ? 'Suspended' : 'Active'}
              </span>
            </div>
            <div class="grid grid-cols-3 gap-2 bg-slate-950 p-3 rounded-2xl text-center text-xs">
              <div><div class="text-gray-500 text-[10px]">CPU</div><div class="font-bold text-amber-400">${a.limits.cpu}%</div></div>
              <div><div class="text-gray-500 text-[10px]">RAM</div><div class="font-bold text-indigo-400">${a.limits.memory} MB</div></div>
              <div><div class="text-gray-500 text-[10px]">DISK</div><div class="font-bold text-emerald-400">${a.limits.disk} MB</div></div>
            </div>
            <div class="flex items-center justify-between gap-2">
              <div class="flex gap-1.5">
                <button onclick="powerAction('${a.identifier}', 'start')" class="px-3 py-2 rounded-xl bg-emerald-600/20 text-emerald-400 text-xs font-bold">Start</button>
                <button onclick="powerAction('${a.identifier}', 'restart')" class="px-3 py-2 rounded-xl bg-amber-600/20 text-amber-400 text-xs font-bold">Restart</button>
                <button onclick="powerAction('${a.identifier}', 'stop')" class="px-3 py-2 rounded-xl bg-rose-600/20 text-rose-400 text-xs font-bold">Stop</button>
              </div>
              <button onclick="deleteMyServer(${a.id})" class="p-2.5 rounded-xl bg-rose-500/15 text-rose-400 hover:bg-rose-500/25">
                <i data-lucide="trash-2" class="w-4 h-4"></i>
              </button>
            </div>
          </div>
        `;
      }).join('');
      lucide.createIcons();
    }

    document.getElementById('form-user-deploy').addEventListener('submit', async (e) => {
      e.preventDefault();
      toast('Sedang membuat server gratis...');
      const res = await fetch('/api/user/create-free-server', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: document.getElementById('user-srv-name').value })
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('user-srv-name').value = '';
        switchUserTab('servers');
      } else toast(data.message, true);
    });

    async function deleteMyServer(id) {
      if (!confirm('Hapus server ini secara permanen?')) return;
      const res = await fetch(`/api/user/servers/${id}`, { method: 'DELETE' });
      const data = await res.json();
      if (data.success) { toast(data.message); loadUserServers(); }
      else toast(data.message, true);
    }

    async function powerAction(identifier, signal) {
      const res = await fetch(`/api/client/servers/${identifier}/power`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ signal })
      });
      const data = await res.json();
      toast(data.message, !data.success);
    }

    document.getElementById('form-user-profile').addEventListener('submit', async (e) => {
      e.preventDefault();
      const res = await fetch('/api/user/profile', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          bio: document.getElementById('prof-bio').value,
          newPassword: document.getElementById('prof-new-pass').value
        })
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('prof-new-pass').value = '';
      } else toast(data.message, true);
    });

    // ==================== ADMIN NAVIGATION & ACTIONS ====================
    function switchAdminTab(tab) {
      ['overview', 'servers', 'chat', 'users', 'settings'].forEach(t => {
        document.getElementById(`admtab-${t}`).classList.add('hidden');
      });
      document.getElementById(`admtab-${tab}`).classList.remove('hidden');
      document.querySelectorAll('.adm-nav').forEach(btn => {
        btn.className = btn.dataset.admtab === tab
          ? 'adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-indigo-400 bg-indigo-600/15'
          : 'adm-nav flex flex-col items-center justify-center py-1.5 rounded-2xl text-gray-400';
      });
      if (tab === 'chat') loadChat('adm-chat-feed', true);
    }

    async function loadAdminAll() {
      const cfgRes = await fetch('/api/admin/config');
      const cfgData = await cfgRes.json();
      if (cfgData.success) {
        const c = cfgData.config;
        document.getElementById('set-site-name').value = c.siteName || 'PteroCloud';
        document.getElementById('set-welcome-title').value = c.welcomeTitle || '';
        document.getElementById('set-welcome-msg').value = c.welcomeMessage || '';
        document.getElementById('set-maint-mode').checked = c.maintenanceMode;
        document.getElementById('set-maint-msg').value = c.maintenanceMessage;
        document.getElementById('set-reg-open').checked = c.registrationOpen;
        document.getElementById('set-chat-open').checked = c.chatEnabled !== false;
        document.getElementById('set-max-srv').value = c.maxServersPerUser;
        document.getElementById('set-free-cpu').value = c.freePlan.cpu;
        document.getElementById('set-free-ram').value = c.freePlan.memory;
        document.getElementById('set-free-disk').value = c.freePlan.disk;
        document.getElementById('set-panel-domain').value = c.panelDomain;
        document.getElementById('set-plta').value = c.pltaKey;
        document.getElementById('set-pltc').value = c.pltcKey;
        document.getElementById('set-egg').value = c.defaultEggId;
        document.getElementById('set-loc').value = c.defaultLocationId;
        document.getElementById('set-adm-user').value = c.adminUser;

        const st = document.getElementById('adm-maint-status');
        st.innerText = c.maintenanceMode ? '● Maintenance ON' : '● Sistem Online';
        st.className = c.maintenanceMode ? 'text-[11px] text-amber-400 font-medium' : 'text-[11px] text-emerald-400 font-medium';
      }

      const ovRes = await fetch('/api/admin/overview');
      const ov = await ovRes.json();
      if (!ov.success) return toast(ov.message, true);

      document.getElementById('adm-stat-users').innerText = `${ov.stats.pteroUsers} / ${ov.stats.webUsers}`;
      document.getElementById('adm-stat-servers').innerText = ov.stats.totalServers;
      document.getElementById('adm-stat-cpu').innerText = `${ov.stats.allocatedCpuPercent}%`;
      document.getElementById('adm-stat-ram').innerText = `${(ov.stats.allocatedRamMB/1024).toFixed(1)}GB / ${(ov.stats.allocatedDiskMB/1024).toFixed(1)}GB`;

      document.getElementById('adm-nodes-body').innerHTML = ov.nodes.map(n => `
        <tr>
          <td class="p-3.5 font-bold text-white">${escapeHtml(n.attributes.name)}</td>
          <td class="p-3.5 font-mono text-indigo-300">${escapeHtml(n.attributes.fqdn)}</td>
          <td class="p-3.5">${n.attributes.memory}MB</td>
          <td class="p-3.5">${n.attributes.disk}MB</td>
        </tr>
      `).join('');

      document.getElementById('adm-servers-cards').innerHTML = ov.servers.map(s => {
        const a = s.attributes;
        const owner = a.relationships?.user?.attributes?.username || `#${a.user}`;
        return `
          <div class="glass rounded-2xl p-4 space-y-3">
            <div class="flex justify-between items-start">
              <div>
                <div class="font-bold text-white text-sm">${escapeHtml(a.name)}</div>
                <div class="text-[11px] text-gray-400">Owner: <span class="text-indigo-300">${escapeHtml(owner)}</span> • ${a.identifier}</div>
              </div>
              <span class="px-2 py-0.5 rounded-full text-[10px] font-bold ${a.suspended ? 'bg-rose-500/15 text-rose-400' : 'bg-emerald-500/15 text-emerald-400'}">
                ${a.suspended ? 'Suspended' : 'Active'}
              </span>
            </div>
            <div class="flex items-center justify-between text-xs bg-slate-950 p-2.5 rounded-xl">
              <span class="text-amber-400 font-bold">CPU: ${a.limits.cpu}%</span>
              <span class="text-indigo-300">RAM: ${a.limits.memory}MB</span>
              <span class="text-emerald-300">Disk: ${a.limits.disk}MB</span>
            </div>
            <div class="flex justify-end gap-2">
              <button onclick="admSuspend(${a.id}, ${a.suspended})" class="px-3 py-1.5 rounded-xl bg-amber-500/15 text-amber-300 text-xs font-semibold">
                ${a.suspended ? 'Unsuspend' : 'Suspend'}
              </button>
              <button onclick="admDelSrv(${a.id})" class="px-3 py-1.5 rounded-xl bg-rose-500/15 text-rose-400 text-xs font-semibold">Hapus</button>
            </div>
          </div>
        `;
      }).join('');

      document.getElementById('adm-users-cards').innerHTML = ov.pteroUsersList.map(u => {
        const a = u.attributes;
        return `
          <div class="glass rounded-2xl p-4 flex items-center justify-between">
            <div>
              <div class="font-bold text-white text-sm flex items-center gap-1.5">
                <span>${escapeHtml(a.username)}</span>
                ${a.root_admin ? '<span class="px-1.5 py-0.5 rounded bg-sky-500/20 text-sky-400 text-[10px]">Admin</span>' : ''}
              </div>
              <div class="text-xs text-gray-400">${escapeHtml(a.email)}</div>
            </div>
            <button onclick="admDelUser(${a.id})" class="p-2 rounded-xl bg-rose-500/15 text-rose-400 hover:bg-rose-500/25">
              <i data-lucide="trash-2" class="w-4 h-4"></i>
            </button>
          </div>
        `;
      }).join('');

      document.getElementById('adm-srv-user-select').innerHTML = ov.pteroUsersList.map(u => `<option value="${u.attributes.id}">${escapeHtml(u.attributes.username)}</option>`).join('');
      lucide.createIcons();
    }

    document.getElementById('form-adm-settings').addEventListener('submit', async (e) => {
      e.preventDefault();
      const payload = {
        siteName: document.getElementById('set-site-name').value,
        welcomeTitle: document.getElementById('set-welcome-title').value,
        welcomeMessage: document.getElementById('set-welcome-msg').value,
        maintenanceMode: document.getElementById('set-maint-mode').checked,
        maintenanceMessage: document.getElementById('set-maint-msg').value,
        registrationOpen: document.getElementById('set-reg-open').checked,
        chatEnabled: document.getElementById('set-chat-open').checked,
        maxServersPerUser: document.getElementById('set-max-srv').value,
        freePlan: {
          cpu: document.getElementById('set-free-cpu').value,
          memory: document.getElementById('set-free-ram').value,
          disk: document.getElementById('set-free-disk').value
        },
        panelDomain: document.getElementById('set-panel-domain').value,
        pltaKey: document.getElementById('set-plta').value,
        pltcKey: document.getElementById('set-pltc').value,
        defaultEggId: document.getElementById('set-egg').value,
        defaultLocationId: document.getElementById('set-loc').value,
        adminUser: document.getElementById('set-adm-user').value,
        adminPass: document.getElementById('set-adm-pass').value
      };
      const res = await fetch('/api/admin/config', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('set-adm-pass').value = '';
        loadAdminAll();
      } else toast(data.message, true);
    });

    document.getElementById('form-adm-create-srv').addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      const res = await fetch('/api/admin/servers', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.fromEntries(fd.entries()))
      });
      const data = await res.json();
      if (data.success) {
        toast(data.message);
        document.getElementById('modal-adm-srv').classList.add('hidden');
        loadAdminAll();
      } else toast(data.message, true);
    });

    async function admSuspend(id, sus) {
      const res = await fetch(`/api/admin/servers/${id}/${sus ? 'unsuspend' : 'suspend'}`, { method: 'POST' });
      const data = await res.json();
      toast(data.message, !data.success);
      loadAdminAll();
    }

    async function admDelSrv(id) {
      if (!confirm('Hapus permanen server ini?')) return;
      const res = await fetch(`/api/admin/servers/${id}`, { method: 'DELETE' });
      const data = await res.json();
      toast(data.message, !data.success);
      loadAdminAll();
    }

    async function admDelUser(id) {
      if (!confirm('Hapus permanen user ini?')) return;
      const res = await fetch(`/api/admin/users/${id}`, { method: 'DELETE' });
      const data = await res.json();
      toast(data.message, !data.success);
      loadAdminAll();
    }

    initApp();
  </script>
</body>
</html>
EOF

echo -e "${YELLOW}[4/6] Menginstall dependensi NPM...${NC}"
cd "${APP_DIR}"
npm install --production

echo -e "${YELLOW}[5/6] Membuat Systemd Service agar berjalan otomatis 24/7...${NC}"
cat << EOF > /etc/systemd/system/pterocloud.service
[Unit]
Description=PteroCloud v3.0 Mobile-First Free Deploy & Admin Panel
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
systemctl enable pterocloud
systemctl restart pterocloud

echo -e "${YELLOW}[6/6] Mengkonfigurasi Nginx Reverse Proxy & Auto SSL HTTPS (${APP_DOMAIN})...${NC}"
ufw allow 'Nginx Full' >/dev/null 2>&1 || true
ufw allow ${APP_PORT}/tcp >/dev/null 2>&1 || true

cat << EOF > /etc/nginx/sites-available/pterocloud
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

ln -sf /etc/nginx/sites-available/pterocloud /etc/nginx/sites-enabled/pterocloud
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl reload nginx

echo -e "${CYAN}Meminta sertifikat SSL HTTPS dari Let's Encrypt...${NC}"
certbot --nginx -d "${APP_DOMAIN}" --non-interactive --agree-tos -m "${SSL_EMAIL}" --redirect || {
  echo -e "${RED}[PERINGATAN] Auto SSL gagal! Pastikan DNS A Record ${APP_DOMAIN} sudah mengarah ke IP VPS ini.${NC}"
  echo -e "${YELLOW}Anda bisa menjalankan ulang SSL nanti dengan: certbot --nginx -d ${APP_DOMAIN}${NC}"
}

echo ""
echo -e "${GREEN}================================================================${NC}"
echo -e "${GREEN}   INSTALASI PTEROCLOUD v3.0 SELESAI!                           ${NC}"
echo -e "${GREEN}================================================================${NC}"
echo -e " URL Dashboard  : ${CYAN}https://${APP_DOMAIN}${NC} (Port lokal: ${APP_PORT})"
echo -e " Username Admin : ${YELLOW}${INIT_ADMIN_USER}${NC}"
echo -e " Password Admin : ${YELLOW}${INIT_ADMIN_PASS}${NC}"
echo -e "${GREEN}================================================================${NC}"
