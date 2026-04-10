<?php
require_once __DIR__ . '/../lib/func.php';

requireLogin();

$payload = cleanInput($_POST);

$stmt = db()->prepare('INSERT INTO audit_log (action, payload) VALUES (?, ?)');
$stmt->execute(['orders_show', json_encode($payload)]);

echo json_encode([
    'ok'     => true,
    'action' => 'orders_show',
    'echo'   => $payload,
]);
