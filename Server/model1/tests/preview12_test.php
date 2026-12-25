<?php
declare(strict_types=1);
require_once __DIR__.'/../private/preview12.php';
use function Plenact\PrivateData\{previewChange,previewCards};
use Plenact\PrivateData\{ValidationProcess,ApiFailure};
$root=dirname(__DIR__,3);
$validator=new ValidationProcess($argv[1],$root.'/Tools/UserDataModel/workspace_12.py');
$raw=file_get_contents($root.'/Doc/Strategy/Architecture/User-Data-Model/Contracts/1.2/Fixtures/complete-workspace.json');
$id=Plenact\PrivateAuth\uuid();
$created=previewChange($raw,$id,'Sample',true);
$validator->workspace12($created);
$edited=previewChange($created,$id,'Edited • café',false);
$validator->workspace12($edited);
$cards=previewCards($edited);
if (array_shift($cards)!==['id'=>$id,'title'=>'Edited • café'] || $cards!==previewCards($raw)) {
    throw new RuntimeException('Unexpected preview projection');
}
foreach ([[$id,'Duplicate',true],[$id,' ',false],[Plenact\PrivateAuth\uuid(),'Missing',false]] as $args) {
    try { previewChange($edited,...$args); throw new RuntimeException('Invalid preview accepted'); }
    catch (ApiFailure $expected) {}
}
echo "PASS: synthetic create, rename and invalid requests.\n";
