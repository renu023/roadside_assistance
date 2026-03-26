<?php
require_once 'database.php';

$db = DB::connect();

$lat = $_GET['lat'] ?? null;
$lng = $_GET['lng'] ?? null;
$service = $_GET['service'] ?? null;

if ($lat && $lng) {
    // Get providers near location
    $stmt = $db->prepare("
        SELECT 
            sp.*,
            u.name as provider_name,
            u.phone as contact_phone,
            (6371 * acos(
                cos(radians(?)) * 
                cos(radians(sp.service_lat)) * 
                cos(radians(sp.service_lng) - radians(?)) + 
                sin(radians(?)) * 
                sin(radians(sp.service_lat))
            )) as distance_km
        FROM service_providers sp 
        JOIN users u ON sp.user_id = u.id 
        WHERE sp.is_verified = 1 
        AND sp.is_active = 1
        " . ($service ? "AND sp.service_types LIKE ?" : "") . "
        HAVING distance_km <= sp.service_radius
        ORDER BY distance_km ASC
        LIMIT 20
    ");
    
    $params = [$lat, $lng, $lat];
    if ($service) {
        $params[] = '%' . $service . '%';
    }
    
    $stmt->execute($params);
} else {
    // Get all providers
    $stmt = $db->prepare("
        SELECT sp.*, u.name as provider_name, u.phone as contact_phone 
        FROM service_providers sp 
        JOIN users u ON sp.user_id = u.id 
        WHERE sp.is_verified = 1 
        AND sp.is_active = 1
        ORDER BY sp.rating DESC
        LIMIT 20
    ");
    $stmt->execute();
}

$providers = $stmt->fetchAll();

echo json_encode([
    'success' => true,
    'providers' => $providers,
    'count' => count($providers)
]);
?>