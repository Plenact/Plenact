<?php
declare(strict_types=1);
if (PHP_SAPI !== 'cli') exit(1);
use function Plenact\PrivateAuth\{connect,provision,uuid};
use Plenact\PrivateData\{Workspace12,ValidationProcess};
require_once __DIR__.'/../private/preview12.php';

// Run once in a private release directory. Redirect stdout to an owner-only local file.
umask(0077);
$root=dirname(__DIR__,3);
if (is_file($root.'/preview.json') || !is_file($root.'/../config/database.json')) exit(2);
$raw=file_get_contents($root.'/Doc/Strategy/Architecture/User-Data-Model/Contracts/1.2/Fixtures/complete-workspace.json');
if (hash('sha256',$raw)!=='0e0a0d591739da57f80b23b83f39ec9ca508310358a29b08aba498381b1737eb') exit(3);
$db=connect($root.'/../config/database.json');
$identity=provision($db,uuid().'@example.invalid',bin2hex(random_bytes(32)));
$workspace=$identity['workspace_id'];
$account=$identity['account_id'];
$raw=str_replace(['20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001'],
    [$workspace,$account],$raw);
$tokens=[];
foreach (['iPhone','Windows','diagnostic'] as $name) {
    $tokens[$name]=bin2hex(random_bytes(32));
    $db->prepare('INSERT INTO m1_private_sessions VALUES (UNHEX(?),?,?,UTC_TIMESTAMP(6),
        UTC_TIMESTAMP(6)+INTERVAL 24 HOUR,NULL)')->execute([hash('sha256',$tokens[$name]),$account,1]);
}
putenv('PYTHONPATH='.$root.'/../validation-20261121-v1/dependencies');
$service=new Workspace12($db,new ValidationProcess('/usr/bin/python3',$root.'/Tools/UserDataModel/workspace_12.py'));
$actor=$tokens['diagnostic'];
$state=$service->read($actor,$workspace);
$service->save($actor,$workspace,$state['epoch'],0,uuid(),$raw);
if ($service->read($actor,$workspace)['document']!==$raw) exit(4);
$config=['workspace'=>$workspace,'account'=>$account,'expires'=>time()+86300,
    'allowed'=>array_map(fn($token)=>hash('sha256',$token),$tokens)];
$file=fopen($root.'/preview.json','x');
if (!$file || !fwrite($file,json_encode($config,JSON_THROW_ON_ERROR))) exit(5);
fclose($file);
echo json_encode(['expires'=>gmdate('c',$config['expires'])]+$tokens,JSON_THROW_ON_ERROR);
