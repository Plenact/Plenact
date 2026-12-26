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
$plan=['start'=>'2026-12-25','due'=>'2026-12-26','outcome'=>'missed','labels'=>['Health','Family'],
    'checklists'=>[['id'=>Plenact\PrivateAuth\uuid(),'title'=>'Packing','items'=>[
        ['id'=>Plenact\PrivateAuth\uuid(),'title'=>'Lunch','completed'=>true]]]]];
$rich=['presentation'=>'card','description'=>'test','plan'=>$plan];
$next=previewChange($edited,$id,'Plan',false,$rich);
$validator->workspace12($next);
if (previewCards($next,true,true)[0]['plan']!==$plan || $next!==previewChange($edited,$id,'Plan',false,$rich))
    throw new RuntimeException('Planning or replay mismatch');
$rich['plan']['outcome']='completed';
$validator->workspace12(previewChange($next,$id,'Done',false,$rich));
foreach (['start'=>'2026-02-29','due'=>'2025-12-25','labels'=>['Test','Test'],'outcome'=>'lost'] as $key=>$bad) {
    $invalid=$rich;
    $invalid['plan'][$key]=$bad;
    try { previewChange($next,$id,'Invalid',false,$invalid); throw new RuntimeException('Accepted bad plan'); }
    catch (ApiFailure $failure) {}
}
$fields = ['presentation'=>'note','description'=>"First line\nCafé 🌿"];
$note = previewChange($raw,$id,'Native note',true,$fields);
$validator->workspace12($note);
$renamed = previewChange($note,$id,'Legacy rename',false);
if (previewCards($renamed,true)[0] !== ['id'=>$id,'title'=>'Legacy rename'] + $fields) {
    throw new RuntimeException('Lost native fields');
}
$before = json_decode($raw,true);
$after = json_decode(previewChange($raw,previewCards($raw)[0]['id'],'New title',false,$fields),true);
$expected = &$before['base_workspace']['base_workspace']['planning']['content']['cards'][0]['payload'];
$expected['title']='New title';
$expected['description_override']=$fields['description'];
$expected['presentation']='note';
if ($after !== $before) throw new RuntimeException('Changed unrelated fields');
foreach ([[], ['presentation'=>'task'] + $fields, ['description'=>str_repeat('x',16385)] + $fields, ['description'=>null,'presentation'=>'bad']] as $invalid) {
    try { previewChange($raw,$id,'Invalid',true,$invalid); throw new RuntimeException('Bad fields accepted'); }
    catch (ApiFailure $expectedError) {}
}
echo "PASS: synthetic create, rename and invalid requests.\n";
