<?php
declare(strict_types=1);
namespace Plenact\PrivateData;
require_once __DIR__.'/workspace12.php';

// The first fixture Card is the only template. Newly created Cards have no inherited user content.
function previewChange(string $raw, string $id, string $title, bool $create): string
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
        $p->start = $p->due = $p->cover_attachment_id = null;
        $p->shows_due_date_in_list = false;
        $content->cards[] = $target;
        foreach ($content->lists as $row) {
            if ($row->id === $list) $row->payload->card_ids[] = $id;
        }
    }
    if (!$target || $target->payload->list_id !== $list || $target->payload->archived ||
        $target->payload->editing_locked || $target->payload->is_divider) throw new ApiFailure(404,'not_found');
    $target->payload->title = trim($title);
    return json_encode($doc, JSON_THROW_ON_ERROR | JSON_PRESERVE_ZERO_FRACTION);
}


function previewCards(string $raw): array
{
    $content = json_decode($raw, false, 128, JSON_THROW_ON_ERROR)->base_workspace->base_workspace->planning->content;
    $list = $content->cards[0]->payload->list_id;
    $cards = [];
    foreach ($content->cards as $item) {
        $p = $item->payload;
        if ($p->list_id === $list && !$p->archived && !$p->editing_locked && !$p->is_divider) {
            $cards[] = ['id'=>$item->id,'title'=>$p->title];
        }
    }
    return array_reverse($cards);
}
