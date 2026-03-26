<?php
require_once 'database.php';

$data = json_decode(file_get_contents('php://input'), true);

if (empty($data['request_id']) || empty($data['status'])) {
    http_response_code(400);
    echo json_encode(['error' => 'Request ID and status required']);
    exit;
}

$db = DB::connect();

$validStatuses = ['pending', 'accepted', 'in_progress', 'completed', 'cancelled'];
if (!in_array($data['status'], $validStatuses)) {
    http_response_code(400);
    echo json_encode(['error' => 'Invalid status']);
    exit;
}

$stmt = $db->prepare("UPDATE help_requests SET status = ? WHERE id = ?");
$success = $stmt->execute([$data['status'], $data['request_id']]);

if ($success) {
    echo json_encode(['success' => true, 'message' => 'Status updated']);
} else {
    http_response_code(404);
    echo json_encode(['error' => 'Request not found']);
}
?>