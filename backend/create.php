<?php
require_once 'database.php';

$data = json_decode(file_get_contents('php://input'), true);

// Validate
$required = ['user_id', 'issue_type', 'latitude', 'longitude', 'address', 'vehicle_type'];
foreach ($required as $field) {
    if (empty($data[$field])) {
        http_response_code(400);
        echo json_encode(['error' => "$field is required"]);
        exit;
    }
}

$db = DB::connect();

// Generate request code
$requestCode = 'RA-' . date('Ymd') . '-' . rand(1000, 9999);

// Insert help request
$stmt = $db->prepare("
    INSERT INTO help_requests 
    (request_code, user_id, issue_type, description, latitude, longitude, address, vehicle_type) 
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
");

$stmt->execute([
    $requestCode,
    $data['user_id'],
    $data['issue_type'],
    $data['description'] ?? '',
    $data['latitude'],
    $data['longitude'],
    $data['address'],
    $data['vehicle_type']
]);

$requestId = $db->lastInsertId();

// Find nearby providers
$stmt = $db->prepare("
    SELECT sp.*, u.name as provider_name, u.phone 
    FROM service_providers sp 
    JOIN users u ON sp.user_id = u.id 
    WHERE sp.is_verified = 1 
    AND sp.availability = 'available'
    AND sp.service_types LIKE ?
    AND (6371 * acos(
        cos(radians(?)) * 
        cos(radians(sp.service_lat)) * 
        cos(radians(sp.service_lng) - radians(?)) + 
        sin(radians(?)) * 
        sin(radians(sp.service_lat))
    )) <= sp.service_radius
    LIMIT 10
");

$serviceType = '%' . $data['issue_type'] . '%';
$stmt->execute([$serviceType, $data['latitude'], $data['longitude'], $data['latitude']]);
$providers = $stmt->fetchAll();

echo json_encode([
    'success' => true,
    'request_id' => $requestId,
    'request_code' => $requestCode,
    'nearby_providers' => $providers
]);
?>