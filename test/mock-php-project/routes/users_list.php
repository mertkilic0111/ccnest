<?php
require_once __DIR__ . '/../lib/func.php';

requireLogin();

$payload = cleanInput($_POST);

$stmt = db()->prepare('INSERT INTO audit_log (action, payload) VALUES (?, ?)');
$stmt->execute(['users_list', json_encode($payload)]);

echo json_encode([
    'ok'     => true,
    'action' => 'users_list',
    'echo'   => $payload,
]);
