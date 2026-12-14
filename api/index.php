<?php
$uri = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$page = basename($uri);

if ($page === '' || $page === '/' || $page === 'index.php') {
    $page = 'login.php';
}

// Whitelist allowed PHP entry points in the parent directory
$allowed = [
    'login.php',
    'logout.php',
    'dashboard.php',
    'cashier.php',
    'inventory.php',
    'stockin.php',
    'adjustments.php',
    'categories.php',
    'suppliers.php',
    'sales.php',
    'receipt.php',
];

if (in_array($page, $allowed, true) && file_exists(__DIR__ . '/../' . $page)) {
    chdir(__DIR__ . '/..'); // Keep relative requires (config.php, movements.php) working
    require __DIR__ . '/../' . $page;
} else {
    http_response_code(404);
    echo '404 Not Found';
}