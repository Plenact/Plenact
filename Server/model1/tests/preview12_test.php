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
$window=$rich;
$window['plan']['start']='2026-12-25T16:00:00.000-06:00';
$window['plan']['due']='2026-12-25T18:00:00.000-06:00';
$window['plan']['extra']=['zone'=>'America/Chicago','expected'=>true];
$window['plan']['checklists'][0]['items'][0]['url']='https://example.com/packing';
$timed=previewChange($next,$id,'Delivery',false,$window,true);
$validator->workspace12($timed);
if (previewCards($timed,true,true,true)[0]['plan']!=$window['plan'] ||
    previewCards($timed,true,true)[0]['plan']!==null) throw new RuntimeException('Rich projection lost');
try { previewChange($timed,$id,'Stale client',false,$rich); throw new RuntimeException('Downgrade accepted'); }
catch (ApiFailure $failure) {}
$flex=$rich;
$flex['plan']['start']=$flex['plan']['due']='';
$flex['plan']['outcome']='missed';
$flex['plan']['extra']=['missed'=>'Travel','startIntent'=>['version'=>'1.0','when'=>['kind'=>'open','expression'=>'soon']]];
$flexible=previewChange($timed,$id,'Later',false,$flex,true);
$validator->workspace12($flexible);
if (previewCards($flexible,true,true,true)[0]['plan']['extra']['missed']!=='Travel') throw new RuntimeException('Missing reason');
$fail=static function(){ throw new ApiFailure(422,'invalid'); };
foreach (['-05:00'=>'first','-06:00'=>'second'] as $offset=>$fold) {
    if (Plenact\PrivateData\previewEndpoint('2026-11-01T01:30:00.000'.$offset,'America/Chicago',$fail)->occurrence!==$fold)
        throw new RuntimeException('Wrong occurrence');
}
try { Plenact\PrivateData\previewEndpoint('2026-03-08T02:30:00.000-06:00','America/Chicago',$fail); throw new RuntimeException('Gap accepted'); }
catch (ApiFailure $failure) {}
$clock=$rich;
$clock['plan']['start']='09:30:00.000';
$clock['plan']['due']='10:30:00.000';
$clocked=previewChange($timed,$id,'Clock',false,$clock,true);
$validator->workspace12($clocked);
if (previewCards($clocked,true,true,true)[0]['plan']!=$clock['plan']) throw new RuntimeException('Clock loss');
$unsafe=$window;
$unsafe['plan']['checklists'][0]['items'][0]['url']='file:///local';
try { previewChange($timed,$id,'Invalid',false,$unsafe,true); throw new RuntimeException('Invalid link accepted'); }
catch (ApiFailure $failure) {}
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
