<?php
declare(strict_types=1);
namespace Plenact\PrivateData;
require_once __DIR__.'/workspace12.php';

// The first fixture Card is the only template. Newly created Cards have no inherited user content.
function previewChange(string $raw, string $id, string $title, bool $create, ?array $fields=null, bool $rich=false): string
{
    if (!uuidValid($id) || trim($title)==='' || strlen($title)>240 || preg_match('/[[:cntrl:]]/', $title)) {
        throw new ApiFailure(422,'invalid_title_or_id');
    }
    $doc = json_decode($raw, false, 128, JSON_THROW_ON_ERROR);
    $content = $doc->base_workspace->base_workspace->planning->content;
    $template = $content->cards[0];
    $list = $template->payload->list_id;
    $target = null;
    foreach ($content->cards as $item) {
        if ($item->id === $id) $target = $item;
    }
    if ($create) {
        if ($target) throw new ApiFailure(409,'duplicate_card');
        $target = clone $template;
        $target->id = $id;
        $p = $target->payload = clone $template->payload;
        foreach (['checklists','members','label_ids','comments','reactions','attachments','dismissed_activity_ids','edit_history'] as $key) {
            $p->$key = [];
        }
        $p->location = '';
        $p->completed = false;
        $p->presentation = 'card';
        $p->description_override = '';
        $p->start = $p->due = $p->cover_attachment_id = null;
        $p->shows_due_date_in_list = false;
        $content->cards[] = $target;
        foreach ($content->lists as $row) {
            if ($row->id === $list) $row->payload->card_ids[] = $id;
        }
    }
    if (!$target || $target->payload->list_id !== $list || $target->payload->archived ||
        $target->payload->editing_locked || $target->payload->is_divider) throw new ApiFailure(404,'not_found');
    if ($fields !== null) {
        if (!in_array($fields['presentation'] ?? null, ['card','note'], true) ||
            !array_key_exists('description', $fields) ||
            ($fields['description'] !== null && (!is_string($fields['description']) ||
             strlen($fields['description']) > 16384 || str_contains($fields['description'], "\0")))) {
            throw new ApiFailure(422,'invalid_native_fields');
        }
        if (array_key_exists('plan',$fields)) applyPreviewPlan($doc,$target,$fields['plan'],$rich);
        $target->payload->presentation = $fields['presentation'];
        $target->payload->description_override = $fields['description'];
    }
    $target->payload->title = trim($title);
    return json_encode($doc, JSON_THROW_ON_ERROR | JSON_PRESERVE_ZERO_FRACTION);
}


function previewCards(string $raw, bool $native=false, bool $planning=false, bool $rich=false): array
{
    $doc=json_decode($raw, false, 128, JSON_THROW_ON_ERROR);
    $content = $doc->base_workspace->base_workspace->planning->content;
    $list = $content->cards[0]->payload->list_id;
    $cards = [];
    foreach ($content->cards as $item) {
        $p = $item->payload;
        if ($p->list_id === $list && !$p->archived && !$p->editing_locked && !$p->is_divider) {
            $cards[] = ['id'=>$item->id,'title'=>$p->title] + ($native ? [
                'presentation'=>$p->presentation,'description'=>$p->description_override
            ] : []) + ($planning ? ['plan'=>previewPlan($doc,$item,$rich)] : []);
        }
    }
    return array_reverse($cards);
}

// Restrict replacement to development rows initialized by this projection.
// Explicit offsets select the intended occurrence of a repeated local hour.
// The workspace validator independently checks every instant against pinned tzdata.
function previewEndpoint(string $text, $zone, $fail): ?object
{
    if ($text==='') return null;
    if (preg_match('/^(\d{4})-(\d\d)-(\d\d)$/D',$text,$m) && checkdate((int)$m[2],(int)$m[3],(int)$m[1]))
        return (object)['kind'=>'date','date'=>$text];
    if (preg_match('/^(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}$/D',$text))
        return (object)['kind'=>'time','time'=>$text];
    if (!is_string($zone) || !in_array($zone, \DateTimeZone::listIdentifiers(\DateTimeZone::ALL_WITH_BC),true)) $fail();
    $format='Y-m-d\TH:i:s.vP';
    $instant=\DateTimeImmutable::createFromFormat('!'.$format,$text);
    $tz=new \DateTimeZone($zone);
    if (!$instant || $instant->setTimezone($tz)->format($format)!==$text) $fail();
    $stamp=$instant->getTimestamp();
    $occurrence='unique';
    foreach ($tz->getTransitions($stamp-86400,$stamp+86400) ?: [] as $transition) {
        $alt=$stamp+$instant->getOffset()-$transition['offset'];
        if ($alt!==$stamp && $tz->getOffset(new \DateTimeImmutable('@'.$alt))===$transition['offset'])
            $occurrence=$alt>$stamp ? 'first' : 'second';
    }
    return (object)['kind'=>'date_and_time','local_date_time'=>substr($text,0,23),'time_zone'=>$zone,
        'tzdb_version'=>'2025b','utc_offset'=>substr($text,23),'occurrence'=>$occurrence,
        'utc_instant'=>$instant->setTimezone(new \DateTimeZone('UTC'))->format('Y-m-d\TH:i:s.v\Z')];
}


function previewIntent($input,$fail): ?object
{
    if ($input===null) return null;
    $empty=['when'=>null,'period'=>null,'importance'=>null,'commitment'=>null,'flexibility'=>null,'context'=>null];
    if (!is_array($input) || ($input['version']??null)!=='1.0' ||
        array_diff_key($input,$empty+['version'=>null])) $fail();
    return (object)($input+$empty);
}


function previewPlan($doc, $item, bool $rich=false): ?array
{
    $p=$item->payload;
    $ext=null;
    foreach ($doc->extensions->cards as $row) if ($row->card_id===$item->id) $ext=$row;
    if (!$ext || $ext->metadata || $ext->reminder || $ext->routine_origin || $ext->checklists || $ext->completion_events ||
        $ext->inactive) return null;
    $extra=[];
    foreach (['start','due'] as $key) {
        $value=$p->$key;
        if (($value->kind??'date')==='date_and_time') {
            if (isset($extra['zone']) && $extra['zone']!==$value->time_zone) return null;
            $extra['zone']=$value->time_zone;
            $times[$key]=$value->local_date_time.$value->utc_offset;
        } else $times[$key]=$value->date??$value->time??'';
    }
    if ($ext->start_intent) $extra['startIntent']=$ext->start_intent;
    if ($ext->finish_intent) $extra['finishIntent']=$ext->finish_intent;
    if ($ext->expected_window) $extra['expected']=true;
    if ($ext->outcome_note!==null) $extra['missed']=$ext->outcome_note;
    if (!$rich && ($extra || $p->start_kind!=='date' || $p->due_kind!=='date')) return null;
    $names=[];
    foreach ($doc->base_workspace->base_workspace->labels as $label) $names[$label->id]=$label->payload->name;
    $groups=[];
    foreach ($p->checklists as $group) {
        $items=[];
        foreach ($group->items as $action) {
            if (!in_array($action->content->kind,$rich ? ['standard','web_link'] : ['standard'],true) || $action->retained_detail || $action->retained_card_id ||
                $action->retained_url || $action->linked_collection_id) return null;
            $items[]=['id'=>$action->id,'title'=>$action->title,'completed'=>$action->completed] +
                ($action->content->kind==='web_link' ? ['url'=>$action->content->url] : []);
        }
        $groups[]=['id'=>$group->id,'title'=>$group->title,'items'=>$items];
    }
    return $times + ($extra ? ['extra'=>$extra] : []) + ['outcome'=>$ext->outcome,
            'labels'=>array_map(fn($id)=>$names[$id],$p->label_ids),'checklists'=>$groups];
}


function applyPreviewPlan($doc, $item, $plan, bool $rich): void
{
    $fail=static function() { throw new ApiFailure(422,'invalid_preview_plan'); };
    if (!is_array($plan) || count($plan)!==5+($rich && isset($plan['extra']) ? 1 : 0) ||
        !in_array($plan['outcome']??null,['open','completed','missed','skipped','canceled'],true)) $fail();
    $base=$doc->base_workspace->base_workspace;
    $p=$item->payload;
    $ext=null;
    foreach ($doc->extensions->cards as $row) if ($row->card_id===$item->id) $ext=$row;
    if ($ext && previewPlan($doc,$item,$rich)===null) $fail();
    if (!$ext) {
        if ($p->start || $p->due || $p->checklists || $p->label_ids || $p->completed) $fail();
        $ext=(object)['card_id'=>$item->id,'outcome_note'=>null,'inactive'=>false,'completion_events'=>[],
            'metadata'=>null,'today_focus_title'=>null,'location_options'=>[],'start_intent'=>null,
            'finish_intent'=>null,'expected_window'=>false,'reminder'=>null,'routine_origin'=>null,
            'hides_cover'=>null,'checklists'=>[],'history_contexts'=>[]];
        $doc->extensions->cards[]=$ext;
    }
    $ext->outcome=$plan['outcome'];
    $p->completed=$ext->outcome==='completed';
    $extra=$plan['extra']??[];
    if (!is_array($extra) || array_diff_key($extra,array_flip(['startIntent','finishIntent','expected','missed','zone']))) $fail();
    $ext->expected_window=$extra['expected']??false;
    $ext->outcome_note=$extra['missed']??null;
    if (!is_bool($ext->expected_window) || ($ext->outcome_note!==null &&
        ($ext->outcome!=='missed' || !is_string($ext->outcome_note) || strlen($ext->outcome_note)>2048))) $fail();
    $ext->start_intent=previewIntent($extra['startIntent']??null,$fail);
    $ext->finish_intent=previewIntent($extra['finishIntent']??null,$fail);
    foreach (['start','due'] as $key) {
        $date=$plan[$key]??null;
        if (!is_string($date) || (!$rich && strlen($date)>10)) $fail();
        $p->$key=previewEndpoint($date,$extra['zone']??null,$fail);
        $p->{$key.'_kind'}=$p->$key->kind??'date';
    }
    if ($p->start && $p->due && $p->start_kind===$p->due_kind &&
        ($p->due->utc_instant??$plan['due'])<($p->start->utc_instant??$plan['start'])) $fail();
    foreach (['labels','checklists'] as $key) {
        if (!is_array($plan[$key]??null) || !array_is_list($plan[$key]) || count($plan[$key])>32) $fail();
    }
    $p->label_ids=[];
    foreach ($plan['labels'] as $name) {
        if (!is_string($name) || !trim($name) || strlen($name)>128) $fail();
        $matches=array_values(array_filter($base->labels,fn($l)=>$l->payload->name===$name));
        if (count($matches)>1) $fail();
        if (!$matches) {
            $label=clone $base->labels[0];
            // Stable across retries reconstructed from the same base revision.
            $hex=hash('sha256',$doc->workspace_id."\0".$name);
            $label->id=substr($hex,0,8).'-'.substr($hex,8,4).'-4'.substr($hex,13,3).'-8'.substr($hex,17,3).'-'.substr($hex,20,12);
            $label->payload=clone $label->payload;
            $label->payload->name=$name;
            $base->labels[]=$label;
            $base->planning->content->external_references[]=(object)[
                'record_type'=>'label','id'=>$label->id,'status'=>'external'];
        } else $label=$matches[0];
        if (in_array($label->id,$p->label_ids,true)) $fail();
        $p->label_ids[]=$label->id;
    }
    $seen=[];
    $record=static function($value) use (&$seen,$fail) {
        if (!is_array($value) || count($value)!==3 || !is_string($value['id']??null) ||
            !uuidValid($value['id']) || isset($seen[$value['id']]) || !is_string($value['title']??null) ||
            !trim($value['title']) || strlen($value['title'])>512) $fail();
        $seen[$value['id']]=true;
        return (object)$value;
    };
    $p->checklists=[];
    foreach ($plan['checklists'] as $input) {
        $group=$record($input);
        if (!is_array($input['items']??null) || !array_is_list($input['items']) || count($input['items'])>128) $fail();
        $group->items=[];
        foreach ($input['items'] as $entry) {
            $url=$entry['url']??null;
            if (isset($entry['url'])) unset($entry['url']);
            if ($url!==null && (!$rich || !is_string($url) || !filter_var($url,FILTER_VALIDATE_URL) ||
                !preg_match('~^https://~i',$url) || parse_url($url,PHP_URL_USER)!==null)) $fail();
            $action=$record($entry);
            if (!is_bool($entry['completed']??null)) $fail();
            $action->content=$url===null ? (object)['kind'=>'standard'] : (object)['kind'=>'web_link','url'=>$url];
            $action->retained_detail=$action->retained_card_id=$action->retained_url=$action->linked_collection_id=null;
            $group->items[]=$action;
        }
        $p->checklists[]=$group;
    }
}
