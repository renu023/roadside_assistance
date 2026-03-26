<?php
require_once 'database.php';

// Simulate POST data
$data = [
    'name' => 'Test User',
    'email' => 'test@example.com',
    'phone' => '1234567890',
    'password' => 'password123'
];

// Validate
if (empty($data['name']) || empty($data['email']) || empty($data['phone']) || empty($data['password'])) {
    echo json_encode(['error' => 'All fields required']);
    exit;
}

$db = DB::connect();

// Check if email exists
$stmt = $db->prepare("SELECT id FROM users WHERE email = ?");
$stmt->execute([$data['email']]);
if ($stmt->rowCount() > 0) {
    echo json_encode(['error' => 'Email already exists']);
    exit;
}

// Insert user
$hashed = password_hash($data['password'], PASSWORD_DEFAULT);
$stmt = $db->prepare("INSERT INTO users (name, email, phone, password, role) VALUES (?, ?, ?, ?, 'user')");
$stmt->execute([$data['name'], $data['email'], $data['phone'], $hashed]);

$userId = $db->lastInsertId();
echo json_encode([
    'success' => true,
    'user_id' => $userId,
    'message' => 'Registration successful'
]);
?>