<?php
ob_start();
if (getenv('VERCEL')) {
    session_save_path('/tmp');
}
session_start();

// Persist login & cart across Vercel stateless serverless containers via signed cookies
define('APP_SESSION_SECRET', hash('sha256', (getenv('DB_PASS') ?: 'local_dev') . 'inv_sess_v1'));

function read_signed_cookie($name) {
    if (empty($_COOKIE[$name])) return null;
    $parts = explode('.', $_COOKIE[$name], 2);
    if (count($parts) !== 2) return null;
    if (!hash_equals(hash_hmac('sha256', $parts[0], APP_SESSION_SECRET), $parts[1])) return null;
    $data = json_decode(base64_decode($parts[0]), true);
    return is_array($data) ? $data : null;
}

function write_signed_cookie($name, $data) {
    if (headers_sent()) return;
    if (!empty($data)) {
        $payload = base64_encode(json_encode($data));
        $sig = hash_hmac('sha256', $payload, APP_SESSION_SECRET);
        setcookie($name, $payload . '.' . $sig, [
            'expires' => time() + 86400,
            'path' => '/',
            'secure' => (bool)getenv('VERCEL'),
            'httponly' => true,
            'samesite' => 'Lax',
        ]);
    } elseif (isset($_COOKIE[$name])) {
        setcookie($name, '', time() - 3600, '/');
    }
}

if (empty($_SESSION['user']) && ($u = read_signed_cookie('inv_auth'))) {
    $_SESSION['user'] = $u;
}
if (empty($_SESSION['cart']) && ($c = read_signed_cookie('inv_cart'))) {
    $_SESSION['cart'] = $c;
}

register_shutdown_function(function () {
    write_signed_cookie('inv_auth', $_SESSION['user'] ?? null);
    write_signed_cookie('inv_cart', $_SESSION['cart'] ?? null);
    if (ob_get_level() > 0) {
        ob_end_flush();
    }
});

const STORE_NAME = 'Inventory Sales System';
const STORE_TAGLINE = 'Groceries, drinks, and school supplies';

// Supabase PostgreSQL Connection (reads from Vercel Environment Variables)
$host     = getenv('DB_HOST') ?: 'aws-1-ap-southeast-1.pooler.supabase.com';
$port     = getenv('DB_PORT') ?: '5432';
$dbname   = getenv('DB_NAME') ?: 'postgres';
$user     = getenv('DB_USER') ?: 'postgres.azkpdfavwepaurmnwxxh';
$password = getenv('DB_PASS') ?: '';

$dsn = "pgsql:host=$host;port=$port;dbname=$dbname;sslmode=require";

try {
    $pdo = new PDO($dsn, $user, $password, [
        PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    ]);
} catch (PDOException $e) {
    die('Database connection failed: ' . $e->getMessage());
}

function e($s) { return htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8'); }

function require_role($role) {
    if (empty($_SESSION['user']) || $_SESSION['user']['role'] !== $role) {
        header('Location: login.php');
        exit;
    }
}

function page_top($title) {
    $u = $_SESSION['user'] ?? null;
    echo '<!doctype html><html lang="en"><head><meta charset="utf-8">';
    echo '<meta name="viewport" content="width=device-width, initial-scale=1">';
    echo '<title>' . e($title) . ' | ' . e(STORE_NAME) . '</title>';
    echo '<link rel="stylesheet" href="style.css"></head><body>';
    echo '<header class="bar"><strong>' . e($title) . '</strong>';
    if ($u) {
        echo '<div class="userbox"><span class="who">' . e($u['name']) . ' <em>' . e($u['role']) . '</em></span>' . logout_link('logout') . '</div>';
    }
    echo '</header><main>';
}

function page_bottom() { echo '</main><script src="cursor-trail.js"></script></body></html>'; }

date_default_timezone_set('Asia/Manila');

function logout_link($class) {
    return '<a class="' . $class . '" href="logout.php">'
         . '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5"/><path d="M21 12H9"/></svg>'
         . '<span>Log out</span></a>';
}

function peso($n) { return '₱' . number_format((float)$n, 2); }

function audit($pdo, $action, $detail = null) {
    $uid = $_SESSION['user']['id'] ?? null;
    $pdo->prepare('INSERT INTO audit_log (user_id, action, detail) VALUES (?, ?, ?)')
        ->execute([$uid, $action, $detail]);
}

function admin_top($title, $active) {
    $u = $_SESSION['user'];
    $nav = ['dashboard' => ['Dashboard', 'dashboard.php'], 'categories' => ['Categories', 'categories.php'],
            'suppliers' => ['Suppliers', 'suppliers.php'], 'products' => ['Products', 'inventory.php'],
            'stockin' => ['Stock-in', 'stockin.php'], 'adjustments' => ['Adjustments', 'adjustments.php'],
            'sales' => ['Sales', 'sales.php']];
    $icons = [
        'dashboard' => '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',
        'categories' => '<path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/>',
        'suppliers' => '<path d="M2 6h11v10H2z"/><path d="M13 9h5l3 3v4h-8z"/><circle cx="6" cy="18" r="2"/><circle cx="17" cy="18" r="2"/>',
        'products' => '<path d="M21 8l-9-5-9 5 9 5z"/><path d="M3 8v8l9 5 9-5V8"/><path d="M12 13v8"/>',
        'stockin' => '<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 4h6v3H9z"/><path d="M9 12h6M9 16h6"/>',
        'adjustments' => '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>',
        'sales' => '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6"/>',
    ];
    echo '<!doctype html><html lang="en"><head><meta charset="utf-8">';
    echo '<meta name="viewport" content="width=device-width, initial-scale=1">';
    echo '<title>' . e($title) . ' | ' . e(STORE_NAME) . '</title><link rel="stylesheet" href="admin.css?v=' . @filemtime(__DIR__ . '/admin.css') . '"></head><body>';
    echo '<div class="shell"><aside class="side"><div class="brand"><span class="logo">' . e(mb_substr(STORE_NAME, 0, 1)) . '</span>';
    echo '<div><strong>' . e(STORE_NAME) . '</strong><small>' . e(STORE_TAGLINE) . '</small></div></div><nav><p class="wk">Workspace</p>';
    foreach ($nav as $k => $n) {
        echo '<a href="' . $n[1] . '"' . ($k === $active ? ' class="on"' : '') . '>';
        echo '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' . $icons[$k] . '</svg>';
        echo '<span>' . $n[0] . '</span>' . ($k === $active ? '<i class="chev">&rsaquo;</i>' : '') . '</a>';
    }
    echo '</nav><div class="me"><span class="av">' . e(mb_strtoupper(mb_substr($u['name'], 0, 1))) . '</span>';
    echo '<div><strong>' . e($u['name']) . '</strong><small>Admin</small></div></div>' . logout_link('logout') . '</aside>';
    echo '<div class="content"><div class="top">' . e(STORE_NAME) . '</div><main>';
}

function admin_bottom() { echo '</main></div></div><script src="cursor-trail.js"></script></body></html>'; }