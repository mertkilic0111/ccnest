<?php
require_once __DIR__ . '/../lib/func.php';

requireLogin();

$payload = cleanInput($_POST);

$stmt = db()->prepare('INSERT INTO audit_log (action, payload) VALUES (?, ?)');
$stmt->execute(['products_delete', json_encode($payload)]);

echo json_encode([
    'ok'     => true,
    'action' => 'products_delete',
    'echo'   => $payload,
]);
