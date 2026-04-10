<?php
require_once __DIR__ . '/../lib/func.php';

requireLogin();

$payload = cleanInput($_POST);

$stmt = db()->prepare('INSERT INTO audit_log (action, payload) VALUES (?, ?)');
$stmt->execute(['products_create', json_encode($payload)]);

echo json_encode([
    'ok'     => true,
    'action' => 'products_create',
    'echo'   => $payload,
]);
