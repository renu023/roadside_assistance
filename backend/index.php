<?php
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

require_once 'database.php';

// Handle preflight requests
if ($_SERVER['REQUEST_METHOD'] == 'OPTIONS') {
    exit(0);
}

$method = $_SERVER['REQUEST_METHOD'];
$path = $_SERVER['PATH_INFO'] ?? '/';

// Simple routing
switch ($path) {
    case '/register':
        if ($method == 'POST') include 'register.php';
        break;
    case '/login':
        if ($method == 'POST') include 'login.php';
        break;
    case '/help-request':
        if ($method == 'POST') include 'create.php';
        break;
    case '/providers':
        if ($method == 'GET') include 'providers.php';
        break;
    default:
        http_response_code(404);
        echo json_encode(['error' => 'Endpoint not found']);
}
?>