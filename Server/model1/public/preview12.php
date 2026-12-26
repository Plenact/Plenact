<?php
declare(strict_types=1);
use Plenact\PrivateData\{Workspace12,ValidationProcess,ApiFailure};
use function Plenact\PrivateData\{previewChange,previewCards};
use function Plenact\PrivateAuth\{connect,authenticate};
ini_set('display_errors','0');
header('Content-Type: application/json');
header('Cache-Control: private, no-store');
header('X-Content-Type-Options: nosniff');
function result12(int $status,array $value): never {
    http_response_code($status);
    echo json_encode($value,JSON_THROW_ON_ERROR);
    exit;
}
try {
    $root='/home2/justirl2/plenact-private/model1-staging/workspace12-v1';
    if (($_SERVER['HTTPS']??'')!=='on' || isset($_SERVER['HTTP_COOKIE']) || isset($_SERVER['HTTP_ORIGIN'])
        || !is_file($root.'/preview.json')) result12(403,['error'=>'disabled']);
    $config=json_decode(file_get_contents($root.'/preview.json'),true,16,JSON_THROW_ON_ERROR);
    $header=$_SERVER['HTTP_AUTHORIZATION']??$_SERVER['REDIRECT_HTTP_AUTHORIZATION']??'';
    if (time()>=$config['expires'] || !preg_match('/^Bearer ([a-f0-9]{64})$/D',$header,$matches)
        || !in_array(hash('sha256',$matches[1]),$config['allowed'],true)) result12(401,['error'=>'unauthorized']);
    require_once $root.'/Server/model1/private/preview12.php';
    $db=connect($root.'/../config/database.json');
    $token=$matches[1];
    $w=$config['workspace'];
    $owner=authenticate($db,$token);
    if (!$owner || $owner['workspace_id']!==$w || $owner['account_id']!==$config['account']) {
        result12(401,['error'=>'unauthorized']);
    }
    putenv('PYTHONPATH='.$root.'/../validation-20261121-v1/dependencies');
    $service=new Workspace12($db,new ValidationProcess('/usr/bin/python3',$root.'/Tools/UserDataModel/workspace_12.py'));
    $state=$service->read($token,$w);
    $method=$_SERVER['REQUEST_METHOD'];
    $rich=($_GET['view']??'')==='rich';
    $planning=$rich || ($_GET['view']??'')==='planning';
    $native=$planning || ($_GET['view']??'')==='native';
    $receipt=null;
    if ($method==='POST') {
        if (strtolower(trim(explode(';',$_SERVER['CONTENT_TYPE']??'')[0]))!=='application/json') result12(415,[]);
        $limit=$native ? 110000 : 4096;
        $body=file_get_contents('php://input',false,null,0,$limit+1);
        if (strlen($body)>$limit) result12(413,[]);
        $change=json_decode($body,true,8);
        if (!is_array($change) || count($change)!==($native ? 8 : 6)+($planning && array_key_exists('plan',$change) ? 1 : 0) || !is_int($change['revision']??null)
            || !is_bool($change['create']??null)) result12(422,['error'=>'invalid_change']);
        foreach (['epoch','operation','id','title'] as $field) {
            if (!is_string($change[$field]??null)) result12(422,['error'=>'invalid_change']);
        }
        $base=$change['revision'];
        if ($base<1 || $base>100 || $base>$state['revision'] || $change['epoch']!==$state['epoch']) {
            result12(409,['error'=>'refresh_required']);
        }
        // Reconstruct the exact candidate from its original base for a lost acknowledgement.
        $query=$db->prepare('SELECT document,digest FROM m12_workspace_versions WHERE workspace_id=? AND epoch=? AND revision=?');
        $query->execute([$w,$state['epoch'],$base]);
        $row=$query->fetch(PDO::FETCH_ASSOC);
        if (!$row || !hash_equals(hash('sha256',$row['document']),$row['digest'])) result12(503,[]);
        $document=previewChange($row['document'],$change['id'],$change['title'],$change['create'],$native ? $change : null,$rich);
        $receipt=$service->save($token,$w,$state['epoch'],$base,$change['operation'],$document);
        $state=$service->read($token,$w);
    } elseif ($method!=='GET') result12(405,[]);
    result12(200,['epoch'=>$state['epoch'],'revision'=>$state['revision'],
        'cards'=>previewCards($state['document'],$native,$planning,$rich),'receipt'=>$receipt]);
} catch (ApiFailure $error) {
    result12($error->status,['error'=>$error->errorCode]);
} catch (Throwable $error) {
    result12(503,['error'=>'unavailable']);
}
